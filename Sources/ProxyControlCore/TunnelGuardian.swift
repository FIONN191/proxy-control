import Foundation

public actor TunnelGuardian {
    private let runner: any CommandRunning
    private let uiRunner: any CommandRunning
    private let processInspector: ProcessInspector
    private let networkInspector: NetworkInspector
    private var lockedInterface: String?

    public init(
        runner: any CommandRunning,
        uiRunner: any CommandRunning = ShellCommandRunner(timeout: .seconds(1))
    ) {
        self.runner = runner
        self.uiRunner = uiRunner
        self.processInspector = ProcessInspector(runner: runner)
        self.networkInspector = NetworkInspector(runner: runner)
    }

    public func snapshot() async -> TunnelSnapshot {
        async let appRunning = processInspector.astralApplicationRunning()
        async let tunnelRunning = processInspector.astralTunnelRunning()
        async let route = networkInspector.route()
        async let node = selectedNodeIfVisible()

        let values = await (appRunning, tunnelRunning, route, node)
        let validTunnelRoute = values.1
            && values.2.gateway == "172.18.0.1"
            && values.2.interfaceName?.hasPrefix("utun") == true

        return TunnelSnapshot(
            astralRunning: values.0,
            astralTunnelRunning: values.1,
            gateway: validTunnelRoute ? values.2.gateway : nil,
            interfaceName: validTunnelRoute ? values.2.interfaceName : nil,
            selectedNode: values.3
        )
    }

    public func lock(interfaceName: String) {
        lockedInterface = interfaceName
    }

    public func unlock() {
        lockedInterface = nil
    }

    public func lockedInterfaceName() -> String? {
        lockedInterface
    }

    public func isLockedTunnelStillValid() async -> Bool {
        guard let lockedInterface else { return false }
        let current = await snapshot()
        return current.isAstralTunnelActive && current.interfaceName == lockedInterface
    }

    private func selectedNodeIfVisible() async -> String? {
        let source = """
        tell application \"System Events\"
            if not (exists process \"星云加速器\") then return \"\"
            tell process \"星云加速器\"
                if (count of windows) is 0 then return \"\"
                tell window 1 to tell group 1 to tell group 1 to tell scroll area 1 to tell UI element 1
                    set labels to value of every static text
                    if labels contains \"澳洲-住宅1\" then return \"澳洲-住宅1\"
                end tell
            end tell
        end tell
        return \"\"
        """

        guard let result = try? await uiRunner.run(
            executable: "/usr/bin/osascript",
            arguments: ["-e", source]
        ) else {
            return nil
        }
        let value = result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
