import Foundation

public struct NetworkProxySetting: Equatable, Sendable {
    public var enabled: Bool
    public var server: String?
    public var port: Int?
    public var authenticated: Bool

    public init(
        enabled: Bool = false,
        server: String? = nil,
        port: Int? = nil,
        authenticated: Bool = false
    ) {
        self.enabled = enabled
        self.server = server
        self.port = port
        self.authenticated = authenticated
    }
}

public struct NetworkServiceProxyState: Equatable, Sendable {
    public var web: NetworkProxySetting
    public var secureWeb: NetworkProxySetting
    public var socks: NetworkProxySetting

    public init(
        web: NetworkProxySetting = NetworkProxySetting(),
        secureWeb: NetworkProxySetting = NetworkProxySetting(),
        socks: NetworkProxySetting = NetworkProxySetting()
    ) {
        self.web = web
        self.secureWeb = secureWeb
        self.socks = socks
    }

    public func pointsToClash(port: Int) -> Bool {
        [web, secureWeb, socks].allSatisfy {
            $0.enabled && $0.server == "127.0.0.1" && $0.port == port
        }
    }

    public var containsAuthenticatedProxy: Bool {
        web.authenticated || secureWeb.authenticated || socks.authenticated
    }
}

public struct SystemProxyReceipt: Equatable, Sendable {
    public var serviceName: String
    public var original: NetworkServiceProxyState
    public var applied: NetworkServiceProxyState
    public var modifiedByApp: Bool

    public init(
        serviceName: String,
        original: NetworkServiceProxyState,
        applied: NetworkServiceProxyState,
        modifiedByApp: Bool
    ) {
        self.serviceName = serviceName
        self.original = original
        self.applied = applied
        self.modifiedByApp = modifiedByApp
    }
}

public protocol SystemProxyManaging: Sendable {
    func prepareForClash(port: Int, physicalInterface: String) async throws -> SystemProxyReceipt
    func restore(_ receipt: SystemProxyReceipt) async throws
}

public enum SystemProxyCoordinatorError: Error, LocalizedError, Sendable {
    case networkServiceNotFound(String)
    case readFailed(String)
    case authenticatedProxyPresent
    case updateFailed(String)
    case verificationFailed

    public var errorDescription: String? {
        switch self {
        case .networkServiceNotFound(let interfaceName):
            return "找不到物理接口 \(interfaceName) 对应的网络服务"
        case .readFailed(let service):
            return "无法读取 \(service) 的系统代理设置"
        case .authenticatedProxyPresent:
            return "检测到带认证的现有代理，已拒绝覆盖"
        case .updateFailed(let message):
            return "系统代理更新失败：\(message)"
        case .verificationFailed:
            return "系统代理写入后验证失败"
        }
    }
}

public actor SystemProxyCoordinator: SystemProxyManaging {
    private enum ProxyKind: CaseIterable {
        case web
        case secureWeb
        case socks

        var getArgument: String {
            switch self {
            case .web: return "-getwebproxy"
            case .secureWeb: return "-getsecurewebproxy"
            case .socks: return "-getsocksfirewallproxy"
            }
        }

        var setArgument: String {
            switch self {
            case .web: return "-setwebproxy"
            case .secureWeb: return "-setsecurewebproxy"
            case .socks: return "-setsocksfirewallproxy"
            }
        }

        var stateArgument: String {
            switch self {
            case .web: return "-setwebproxystate"
            case .secureWeb: return "-setsecurewebproxystate"
            case .socks: return "-setsocksfirewallproxystate"
            }
        }
    }

    private let runner: any CommandRunning

    public init(runner: any CommandRunning = ShellCommandRunner()) {
        self.runner = runner
    }

    public func prepareForClash(
        port: Int,
        physicalInterface: String
    ) async throws -> SystemProxyReceipt {
        let serviceName = try await serviceName(for: physicalInterface)
        let original = try await readState(serviceName: serviceName)
        let applied = Self.clashState(port: port)

        if original.pointsToClash(port: port) {
            return SystemProxyReceipt(
                serviceName: serviceName,
                original: original,
                applied: applied,
                modifiedByApp: false
            )
        }
        guard !original.containsAuthenticatedProxy else {
            throw SystemProxyCoordinatorError.authenticatedProxyPresent
        }

        do {
            try await apply(applied, serviceName: serviceName)
            let verified = try await readState(serviceName: serviceName)
            guard verified.pointsToClash(port: port) else {
                throw SystemProxyCoordinatorError.verificationFailed
            }
        } catch {
            try? await apply(original, serviceName: serviceName)
            throw error
        }

        return SystemProxyReceipt(
            serviceName: serviceName,
            original: original,
            applied: applied,
            modifiedByApp: true
        )
    }

    public func restore(_ receipt: SystemProxyReceipt) async throws {
        guard receipt.modifiedByApp else { return }
        let current = try await readState(serviceName: receipt.serviceName)

        // 其他代理软件若已接管，退出时不覆盖它的新设置。
        guard current == receipt.applied else { return }
        try await apply(receipt.original, serviceName: receipt.serviceName)
    }

    public static func parseServiceOrder(_ output: String) -> [String: String] {
        let lines = output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var result: [String: String] = [:]
        var pendingService: String?

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.first == "(", let close = trimmed.firstIndex(of: ")") {
                let number = trimmed[trimmed.index(after: trimmed.startIndex)..<close]
                if Int(number) != nil {
                    let service = trimmed[trimmed.index(after: close)...]
                        .trimmingCharacters(in: .whitespaces)
                    pendingService = service.removingPrefix("*")
                    continue
                }
            }
            guard let service = pendingService,
                  let range = trimmed.range(of: "Device: ") else {
                continue
            }
            let suffix = trimmed[range.upperBound...]
            let device = suffix.prefix { $0 != ")" }.trimmingCharacters(in: .whitespaces)
            if !device.isEmpty { result[device] = service }
            pendingService = nil
        }
        return result
    }

    public static func parseProxySetting(_ output: String) -> NetworkProxySetting? {
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard parts.count == 2 else { continue }
            values[parts[0]] = parts[1]
        }
        guard let enabled = values["Enabled"] else { return nil }
        return NetworkProxySetting(
            enabled: enabled.caseInsensitiveCompare("Yes") == .orderedSame,
            server: values["Server"].flatMap { $0.isEmpty ? nil : $0 },
            port: values["Port"].flatMap(Int.init),
            authenticated: values["Authenticated Proxy Enabled"] == "1"
        )
    }

    private func serviceName(for physicalInterface: String) async throws -> String {
        guard let result = try? await runner.run(
            executable: "/usr/sbin/networksetup",
            arguments: ["-listnetworkserviceorder"]
        ), result.status == 0,
           let name = Self.parseServiceOrder(result.standardOutput)[physicalInterface] else {
            throw SystemProxyCoordinatorError.networkServiceNotFound(physicalInterface)
        }
        return name
    }

    private func readState(serviceName: String) async throws -> NetworkServiceProxyState {
        var settings: [ProxyKind: NetworkProxySetting] = [:]
        for kind in ProxyKind.allCases {
            guard let result = try? await runner.run(
                executable: "/usr/sbin/networksetup",
                arguments: [kind.getArgument, serviceName]
            ), result.status == 0,
               let setting = Self.parseProxySetting(result.standardOutput) else {
                throw SystemProxyCoordinatorError.readFailed(serviceName)
            }
            settings[kind] = setting
        }
        return NetworkServiceProxyState(
            web: settings[.web]!,
            secureWeb: settings[.secureWeb]!,
            socks: settings[.socks]!
        )
    }

    private func apply(
        _ state: NetworkServiceProxyState,
        serviceName: String
    ) async throws {
        let pairs: [(ProxyKind, NetworkProxySetting)] = [
            (.web, state.web),
            (.secureWeb, state.secureWeb),
            (.socks, state.socks),
        ]

        for (kind, setting) in pairs {
            if let server = setting.server, let port = setting.port {
                try await runUpdate([
                    kind.setArgument,
                    serviceName,
                    server,
                    String(port),
                ])
            }
            try await runUpdate([
                kind.stateArgument,
                serviceName,
                setting.enabled ? "on" : "off",
            ])
        }
    }

    private func runUpdate(_ arguments: [String]) async throws {
        guard let result = try? await runner.run(
            executable: "/usr/sbin/networksetup",
            arguments: arguments
        ), result.status == 0 else {
            throw SystemProxyCoordinatorError.updateFailed(arguments.first ?? "unknown")
        }
    }

    private static func clashState(port: Int) -> NetworkServiceProxyState {
        let setting = NetworkProxySetting(
            enabled: true,
            server: "127.0.0.1",
            port: port
        )
        return NetworkServiceProxyState(web: setting, secureWeb: setting, socks: setting)
    }
}

private extension String {
    func removingPrefix(_ prefix: String) -> String {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : self
    }
}
