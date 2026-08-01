import Foundation
import Network

public enum ClaudeGatewayError: Error, LocalizedError, Sendable {
    case portUnavailable(UInt16)
    case tunnelInterfaceUnavailable(String)
    case listenerFailed(String)

    public var errorDescription: String? {
        switch self {
        case .portUnavailable(let port):
            return "本机端口 \(port) 已被占用"
        case .tunnelInterfaceUnavailable(let name):
            return "找不到星云 TUN 接口 \(name)"
        case .listenerFailed(let message):
            return "Claude 安全网关启动失败：\(message)"
        }
    }
}

public protocol ClaudeGatewayControlling: Sendable {
    var port: UInt16 { get }
    func start(requiredInterfaceName: String) async throws
    func stop() async
    func running() async -> Bool
}

public actor ClaudeGateway: ClaudeGatewayControlling {
    public let port: UInt16

    private var listener: NWListener?
    private var sessions: [UUID: GatewaySession] = [:]
    private var lockedInterfaceName: String?

    public init(port: UInt16 = 17_891) {
        self.port = port
    }

    public var isRunning: Bool {
        listener != nil
    }

    public func running() -> Bool {
        listener != nil
    }

    public func start(requiredInterfaceName: String) async throws {
        if listener != nil {
            guard lockedInterfaceName == requiredInterfaceName else {
                await stop()
                throw ClaudeGatewayError.tunnelInterfaceUnavailable(requiredInterfaceName)
            }
            return
        }

        guard let requiredInterface = await resolveInterface(named: requiredInterfaceName) else {
            throw ClaudeGatewayError.tunnelInterfaceUnavailable(requiredInterfaceName)
        }

        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(
            host: NWEndpoint.Host("127.0.0.1"),
            port: NWEndpoint.Port(rawValue: port)!
        )

        let newListener: NWListener
        do {
            newListener = try NWListener(using: parameters)
        } catch {
            throw ClaudeGatewayError.portUnavailable(port)
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let gate = ContinuationGate(continuation)

            newListener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    gate.resume()
                case .failed(let error):
                    gate.resume(throwing: ClaudeGatewayError.listenerFailed(error.localizedDescription))
                    Task { [weak self] in await self?.handleListenerFailure() }
                case .cancelled:
                    gate.resume(throwing: ClaudeGatewayError.listenerFailed("监听器已取消"))
                default:
                    break
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                Task {
                    await self?.accept(connection, requiredInterface: requiredInterface)
                }
            }

            newListener.start(queue: DispatchQueue(label: "com.fionn.proxy-control.gateway.listener"))
        }

        listener = newListener
        lockedInterfaceName = requiredInterfaceName
    }

    public func stop() async {
        listener?.cancel()
        listener = nil
        lockedInterfaceName = nil

        let active = sessions.values
        sessions.removeAll()
        for session in active {
            session.cancel()
        }
    }

    private func accept(_ connection: NWConnection, requiredInterface: NWInterface) {
        let identifier = UUID()
        let session = GatewaySession(
            identifier: identifier,
            client: connection,
            requiredInterface: requiredInterface
        ) { [weak self] identifier in
            Task { await self?.removeSession(identifier) }
        }
        sessions[identifier] = session
        session.start()
    }

    private func removeSession(_ identifier: UUID) {
        sessions.removeValue(forKey: identifier)
    }

    private func handleListenerFailure() async {
        guard listener != nil else { return }
        await stop()
    }

    private func resolveInterface(named name: String) async -> NWInterface? {
        let monitor = NWPathMonitor()
        let queue = DispatchQueue(label: "com.fionn.proxy-control.gateway.interface")
        monitor.start(queue: queue)
        defer { monitor.cancel() }

        for _ in 0..<20 {
            if let interface = monitor.currentPath.availableInterfaces.first(where: { $0.name == name }) {
                return interface
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return nil
    }
}

private final class ContinuationGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?

    init(_ continuation: CheckedContinuation<Void, Error>) {
        self.continuation = continuation
    }

    func resume() {
        lock.lock()
        let current = continuation
        continuation = nil
        lock.unlock()
        current?.resume()
    }

    func resume(throwing error: Error) {
        lock.lock()
        let current = continuation
        continuation = nil
        lock.unlock()
        current?.resume(throwing: error)
    }
}

private final class GatewaySession: @unchecked Sendable {
    private let identifier: UUID
    private let client: NWConnection
    private let requiredInterface: NWInterface
    private let queue: DispatchQueue
    private let onClose: @Sendable (UUID) -> Void
    private var outbound: NWConnection?
    private var requestBuffer = Data()
    private let closeLock = NSLock()
    private var closed = false

    init(
        identifier: UUID,
        client: NWConnection,
        requiredInterface: NWInterface,
        onClose: @escaping @Sendable (UUID) -> Void
    ) {
        self.identifier = identifier
        self.client = client
        self.requiredInterface = requiredInterface
        self.queue = DispatchQueue(label: "com.fionn.proxy-control.gateway.session.\(identifier.uuidString)")
        self.onClose = onClose
    }

    func start() {
        client.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.cancel() }
            if case .cancelled = state { self?.finish() }
        }
        client.start(queue: queue)
        receiveRequest()
    }

    func cancel() {
        client.cancel()
        outbound?.cancel()
        finish()
    }

    private func receiveRequest() {
        client.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            guard let self else { return }
            if let data { self.requestBuffer.append(data) }

            switch ProxyRequestParser.parse(self.requestBuffer) {
            case .incomplete where !complete && error == nil:
                self.receiveRequest()
            case .connect(let request):
                self.connectOutbound(request)
            case .unsupported:
                self.sendAndClose("HTTP/1.1 405 Method Not Allowed\r\nConnection: close\r\n\r\n")
            case .malformed, .incomplete:
                self.sendAndClose("HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n")
            }
        }
    }

    private func connectOutbound(_ request: ProxyConnectRequest) {
        let parameters = NWParameters.tcp
        parameters.requiredInterface = requiredInterface

        let connection = NWConnection(
            host: NWEndpoint.Host(request.host),
            port: NWEndpoint.Port(rawValue: request.port)!,
            using: parameters
        )
        outbound = connection

        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.client.send(
                    content: Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8),
                    completion: .contentProcessed { [weak self] error in
                        guard let self else { return }
                        if error != nil {
                            self.cancel()
                            return
                        }
                        if !request.remainingData.isEmpty {
                            connection.send(content: request.remainingData, completion: .contentProcessed { _ in })
                        }
                        self.relay(from: self.client, to: connection)
                        self.relay(from: connection, to: self.client)
                    }
                )
            case .failed:
                self.sendAndClose("HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\n\r\n")
            case .cancelled:
                self.finish()
            default:
                break
            }
        }

        connection.start(queue: queue)
    }

    private func relay(from source: NWConnection, to destination: NWConnection) {
        source.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, complete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                destination.send(content: data, completion: .contentProcessed { [weak self] sendError in
                    guard let self else { return }
                    if sendError == nil && !complete && error == nil {
                        self.relay(from: source, to: destination)
                    } else {
                        self.cancel()
                    }
                })
            } else if complete || error != nil {
                self.cancel()
            } else {
                self.relay(from: source, to: destination)
            }
        }
    }

    private func sendAndClose(_ response: String) {
        client.send(content: Data(response.utf8), completion: .contentProcessed { [weak self] _ in
            self?.cancel()
        })
    }

    private func finish() {
        closeLock.lock()
        let shouldNotify = !closed
        closed = true
        closeLock.unlock()
        if shouldNotify { onClose(identifier) }
    }
}
