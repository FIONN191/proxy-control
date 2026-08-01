import Foundation

public struct RouteSnapshot: Equatable, Sendable {
    public var gateway: String?
    public var interfaceName: String?

    public init(gateway: String? = nil, interfaceName: String? = nil) {
        self.gateway = gateway
        self.interfaceName = interfaceName
    }
}

public struct NetworkInspector: Sendable {
    private let runner: any CommandRunning

    public init(runner: any CommandRunning) {
        self.runner = runner
    }

    public func route(to host: String = "1.1.1.1") async -> RouteSnapshot {
        guard let result = try? await runner.run(
            executable: "/sbin/route",
            arguments: ["-n", "get", host]
        ) else {
            return RouteSnapshot()
        }
        return Self.parseRouteOutput(result.standardOutput)
    }

    public func defaultPhysicalInterface() async -> String? {
        if let result = try? await runner.run(
            executable: "/sbin/route",
            arguments: ["-n", "get", "default"]
        ) {
            let route = Self.parseRouteOutput(result.standardOutput)
            if let name = route.interfaceName, Self.isPhysicalInterface(name) {
                return name
            }
        }

        guard let result = try? await runner.run(
            executable: "/usr/sbin/scutil",
            arguments: ["--nwi"]
        ) else {
            return nil
        }
        return Self.parsePhysicalInterfaceFromNetworkInfo(result.standardOutput)
    }

    public func systemProxy() async -> SystemProxySnapshot {
        guard let result = try? await runner.run(
            executable: "/usr/sbin/scutil",
            arguments: ["--proxy"]
        ) else {
            return SystemProxySnapshot()
        }
        return Self.parseSystemProxyOutput(result.standardOutput)
    }

    public func listeningTCPPorts(_ candidates: [Int]) async -> [Int] {
        var ports: [Int] = []
        for port in candidates {
            guard let result = try? await runner.run(
                executable: "/usr/bin/nc",
                arguments: ["-z", "-w", "1", "127.0.0.1", String(port)]
            ) else {
                continue
            }
            if result.status == 0 {
                ports.append(port)
            }
        }
        return ports
    }

    public static func parseRouteOutput(_ output: String) -> RouteSnapshot {
        var gateway: String?
        var interfaceName: String?

        for line in output.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 2 else { continue }
            if parts[0] == "gateway:" {
                gateway = String(parts[1])
            } else if parts[0] == "interface:" {
                interfaceName = String(parts[1])
            }
        }

        return RouteSnapshot(gateway: gateway, interfaceName: interfaceName)
    }

    public static func parseSystemProxyOutput(_ output: String) -> SystemProxySnapshot {
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard parts.count == 2 else { continue }
            values[parts[0]] = parts[1]
        }

        func enabled(_ key: String) -> Bool { values[key] == "1" }
        func port(_ key: String) -> Int? { values[key].flatMap(Int.init) }

        return SystemProxySnapshot(
            httpEnabled: enabled("HTTPEnable"),
            httpHost: values["HTTPProxy"],
            httpPort: port("HTTPPort"),
            httpsEnabled: enabled("HTTPSEnable"),
            httpsHost: values["HTTPSProxy"],
            httpsPort: port("HTTPSPort"),
            socksEnabled: enabled("SOCKSEnable"),
            socksHost: values["SOCKSProxy"],
            socksPort: port("SOCKSPort")
        )
    }

    public static func parsePhysicalInterfaceFromNetworkInfo(_ output: String) -> String? {
        for line in output.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let separator = trimmed.firstIndex(of: ":") else { continue }
            let candidate = String(trimmed[..<separator]).trimmingCharacters(in: .whitespaces)
            if isPhysicalInterface(candidate) {
                return candidate
            }
        }
        return nil
    }

    private static func isPhysicalInterface(_ name: String) -> Bool {
        name.hasPrefix("en") || name.hasPrefix("bridge")
    }
}
