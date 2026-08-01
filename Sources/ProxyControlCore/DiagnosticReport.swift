import Foundation

public enum DiagnosticReport {
    public static func redacted(
        snapshot: CoordinatorSnapshot,
        generatedAt: Date = Date()
    ) -> String {
        let formatter = ISO8601DateFormatter()
        let environment = snapshot.environment
        let reasons = snapshot.protection.reasons.map(\.rawValue).joined(separator: ",")
        let claude = environment.claude.labels.joined(separator: ",")

        return """
        ProxyControl Alpha Diagnostic
        generatedAt=\(formatter.string(from: generatedAt))
        mode=\(snapshot.protection.mode.rawValue)
        reasons=\(reasons.isEmpty ? "none" : reasons)
        gatewayRunning=\(snapshot.protection.gatewayRunning)
        lockedTunnelInterface=\(snapshot.protection.lockedTunnelInterface ?? "none")
        claudeProcesses=\(claude.isEmpty ? "none" : claude)
        astralRunning=\(environment.tunnel.astralRunning)
        astralTunnelRunning=\(environment.tunnel.astralTunnelRunning)
        astralInterface=\(environment.tunnel.interfaceName ?? "none")
        astralNode=\(environment.tunnel.selectedNode ?? "unavailable")
        clashRunning=\(environment.clash.processRunning)
        clashController=\(environment.clash.controllerAvailable)
        clashVersion=\(environment.clash.coreVersion ?? "unknown")
        clashPorts=\(environment.clash.listeningPorts.map(String.init).joined(separator: ","))
        clashActiveNode=\(environment.clash.activeNode ?? "unknown")
        clashActiveDelayMs=\(environment.clash.activeNodeDelayMilliseconds.map(String.init) ?? "unknown")
        clashLowestNode=\(environment.clash.lowestLatencyNode ?? "unknown")
        clashLowestDelayMs=\(environment.clash.lowestLatencyMilliseconds.map(String.init) ?? "unknown")
        physicalInterface=\(environment.physicalInterface ?? "unknown")
        clashConfiguredInterface=\(environment.clash.configuredOutboundInterface ?? "none")
        clashBindingVerified=\(environment.clash.physicalInterfaceBound)
        systemProxyPointsToClash=\(environment.systemProxy.pointsToKnownClashPort)
        v2rayNRunning=\(environment.conflicts.v2rayNRunning)
        auroraRunning=\(environment.conflicts.auroraRunning)
        """
    }
}
