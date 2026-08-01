import Foundation

public struct ClashControllerStatus: Equatable, Sendable {
    public var available: Bool
    public var socketPath: String?
    public var version: String?
    public var mixedPort: Int?
    public var interfaceName: String?
    public var activeGroup: String?
    public var activeNode: String?
    public var activeNodeDelayMilliseconds: Int?
    public var lowestLatencyNode: String?
    public var lowestLatencyMilliseconds: Int?

    public init(
        available: Bool = false,
        socketPath: String? = nil,
        version: String? = nil,
        mixedPort: Int? = nil,
        interfaceName: String? = nil,
        activeGroup: String? = nil,
        activeNode: String? = nil,
        activeNodeDelayMilliseconds: Int? = nil,
        lowestLatencyNode: String? = nil,
        lowestLatencyMilliseconds: Int? = nil
    ) {
        self.available = available
        self.socketPath = socketPath
        self.version = version
        self.mixedPort = mixedPort
        self.interfaceName = interfaceName
        self.activeGroup = activeGroup
        self.activeNode = activeNode
        self.activeNodeDelayMilliseconds = activeNodeDelayMilliseconds
        self.lowestLatencyNode = lowestLatencyNode
        self.lowestLatencyMilliseconds = lowestLatencyMilliseconds
    }
}

public struct ClashProxySummary: Equatable, Sendable {
    public var activeGroup: String?
    public var activeNode: String?
    public var activeDelay: Int?
    public var lowestNode: String?
    public var lowestDelay: Int?

    public init(
        activeGroup: String? = nil,
        activeNode: String? = nil,
        activeDelay: Int? = nil,
        lowestNode: String? = nil,
        lowestDelay: Int? = nil
    ) {
        self.activeGroup = activeGroup
        self.activeNode = activeNode
        self.activeDelay = activeDelay
        self.lowestNode = lowestNode
        self.lowestDelay = lowestDelay
    }
}

public struct ClashControllerClient: Sendable {
    private let runner: any CommandRunning

    public init(runner: any CommandRunning) {
        self.runner = runner
    }

    public func readStatus() async -> ClashControllerStatus {
        guard let socketPath = await discoverSocketPath() else {
            return ClashControllerStatus()
        }

        async let versionData = get(path: "/version", socketPath: socketPath)
        async let configData = get(path: "/configs", socketPath: socketPath)
        async let proxiesData = get(path: "/proxies", socketPath: socketPath)
        let values = await (versionData, configData, proxiesData)

        guard values.1 != nil || values.2 != nil else {
            return ClashControllerStatus(socketPath: socketPath)
        }

        let version = values.0.flatMap(Self.parseVersion)
        let config = values.1.flatMap(Self.parseConfig) ?? (nil, nil)
        let summary = values.2.flatMap(Self.parseProxySummary) ?? ClashProxySummary()

        return ClashControllerStatus(
            available: true,
            socketPath: socketPath,
            version: version,
            mixedPort: config.mixedPort,
            interfaceName: config.interfaceName,
            activeGroup: summary.activeGroup,
            activeNode: summary.activeNode,
            activeNodeDelayMilliseconds: summary.activeDelay,
            lowestLatencyNode: summary.lowestNode,
            lowestLatencyMilliseconds: summary.lowestDelay
        )
    }

    public func setInterfaceName(_ interfaceName: String?) async throws {
        guard let socketPath = await discoverSocketPath() else {
            throw ClashControllerError.controllerUnavailable
        }

        let body: [String: Any] = ["interface-name": interfaceName ?? ""]
        let data = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        guard let json = String(data: data, encoding: .utf8) else {
            throw ClashControllerError.invalidResponse
        }

        guard let result = try? await runner.run(
            executable: "/usr/bin/curl",
            arguments: [
                "-sS",
                "--max-time", "2",
                "--unix-socket", socketPath,
                "-o", "/dev/null",
                "-w", "%{http_code}",
                "-X", "PATCH",
                "-H", "Content-Type: application/json",
                "--data-binary", json,
                "http://localhost/configs",
            ]
        ), result.status == 0,
           result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines) == "204" else {
            throw ClashControllerError.updateRejected
        }
    }

    public func selectProxy(groupName: String, nodeName: String) async throws {
        guard let socketPath = await discoverSocketPath() else {
            throw ClashControllerError.controllerUnavailable
        }
        let body = try JSONSerialization.data(
            withJSONObject: ["name": nodeName],
            options: [.sortedKeys]
        )
        guard let json = String(data: body, encoding: .utf8),
              let encodedGroup = Self.encodePathComponent(groupName) else {
            throw ClashControllerError.invalidResponse
        }

        guard let result = try? await runner.run(
            executable: "/usr/bin/curl",
            arguments: [
                "-sS",
                "--max-time", "2",
                "--unix-socket", socketPath,
                "-o", "/dev/null",
                "-w", "%{http_code}",
                "-X", "PUT",
                "-H", "Content-Type: application/json",
                "--data-binary", json,
                "http://localhost/proxies/\(encodedGroup)",
            ]
        ), result.status == 0,
           result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines) == "204" else {
            throw ClashControllerError.proxySelectionRejected
        }
    }

    public static func parseVersion(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object["version"] as? String
    }

    public static func parseConfig(_ data: Data) -> (mixedPort: Int?, interfaceName: String?)? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let interfaceName = (object["interface-name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return (object["mixed-port"] as? Int, interfaceName)
    }

    public static func parseActiveProxy(_ data: Data) -> (name: String?, delay: Int?)? {
        guard let summary = parseProxySummary(data) else { return nil }
        return (summary.activeNode, summary.activeDelay)
    }

    public static func parseProxySummary(_ data: Data) -> ClashProxySummary? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let proxies = root["proxies"] as? [String: Any] else {
            return nil
        }

        let preferredGroups = ["GLOBAL", "PROXY", "Proxy", "代理", "节点选择", "极光加速"]
        var activeGroup: String?
        for groupName in preferredGroups {
            guard let group = proxies[groupName] as? [String: Any],
                  let now = group["now"] as? String,
                  !now.isEmpty else {
                continue
            }
            activeGroup = groupName
            break
        }

        if activeGroup == nil {
            for (name, value) in proxies {
                guard let group = value as? [String: Any],
                      let type = group["type"] as? String,
                      ["Selector", "URLTest", "Fallback", "LoadBalance"].contains(type),
                      let now = group["now"] as? String,
                      !now.isEmpty else {
                    continue
                }
                activeGroup = name
                break
            }
        }

        guard let activeGroup,
              let group = proxies[activeGroup] as? [String: Any],
              let initiallySelected = group["now"] as? String else {
            return ClashProxySummary()
        }

        let selectedNode = resolveLeafNode(initiallySelected, proxies: proxies)
        let activeDelay = latestDelay(for: selectedNode, proxies: proxies)

        let members = group["all"] as? [String] ?? Array(proxies.keys)
        let groupTypes = Set(["Selector", "URLTest", "Fallback", "LoadBalance", "Relay"])
        var lowest: (name: String, delay: Int)?
        for member in members {
            let leaf = resolveLeafNode(member, proxies: proxies)
            guard let proxy = proxies[leaf] as? [String: Any],
                  let type = proxy["type"] as? String,
                  !groupTypes.contains(type),
                  type != "Direct", type != "Reject", type != "Pass",
                  proxy["alive"] as? Bool != false,
                  let delay = latestDelay(for: leaf, proxies: proxies),
                  delay > 0 else {
                continue
            }
            if lowest == nil || delay < lowest!.delay {
                lowest = (leaf, delay)
            }
        }

        return ClashProxySummary(
            activeGroup: activeGroup,
            activeNode: selectedNode,
            activeDelay: activeDelay,
            lowestNode: lowest?.name,
            lowestDelay: lowest?.delay
        )
    }

    private static func resolveLeafNode(
        _ initial: String,
        proxies: [String: Any]
    ) -> String {
        var current = initial
        var visited = Set<String>()
        while !visited.contains(current),
              let entry = proxies[current] as? [String: Any],
              let now = entry["now"] as? String,
              !now.isEmpty {
            visited.insert(current)
            current = now
        }
        return current
    }

    private static func latestDelay(for name: String, proxies: [String: Any]) -> Int? {
        let selected = proxies[name] as? [String: Any]
        let history = selected?["history"] as? [[String: Any]]
        return history?.last?["delay"] as? Int
    }

    private static func encodePathComponent(_ value: String) -> String? {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed)
    }

    private func discoverSocketPath() async -> String? {
        let defaultPath = "/tmp/verge/verge-mihomo.sock"
        if FileManager.default.fileExists(atPath: defaultPath) {
            return defaultPath
        }

        guard let result = try? await runner.run(
            executable: "/usr/bin/pgrep",
            arguments: ["-lf", "verge-mihomo"]
        ) else {
            return nil
        }

        for line in result.standardOutput.split(separator: "\n") {
            let value = String(line)
            guard value.contains("verge-mihomo"),
                  let marker = value.range(of: "-ext-ctl-unix ") else {
                continue
            }
            let suffix = value[marker.upperBound...]
            let path = suffix.split(whereSeparator: \.isWhitespace).first.map(String.init)
            if let path, FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        return nil
    }

    private func get(path: String, socketPath: String) async -> Data? {
        guard let result = try? await runner.run(
            executable: "/usr/bin/curl",
            arguments: [
                "-fsS",
                "--max-time", "1",
                "--unix-socket", socketPath,
                "http://localhost\(path)",
            ]
        ), result.status == 0 else {
            return nil
        }
        return Data(result.standardOutput.utf8)
    }
}

public enum ClashControllerError: Error, LocalizedError, Sendable {
    case controllerUnavailable
    case invalidResponse
    case updateRejected
    case proxySelectionRejected
    case verificationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .controllerUnavailable:
            return "Clash Verge Controller 不可用"
        case .invalidResponse:
            return "Clash Verge 返回了无效响应"
        case .updateRejected:
            return "Clash Verge 拒绝了物理网卡绑定"
        case .proxySelectionRejected:
            return "Clash Verge 拒绝了节点切换"
        case .verificationFailed(let name):
            return "Clash 出站未能确认绑定到 \(name)"
        }
    }
}
