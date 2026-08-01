import Foundation

public enum ProtectionStateMachine {
    public static func preparationDecision(for snapshot: EnvironmentSnapshot) -> ProtectionStatus {
        var reasons: [BlockReason] = []

        if snapshot.claude.isActive {
            reasons.append(.claudeAlreadyRunning)
        }
        if !snapshot.tunnel.astralRunning {
            reasons.append(.astralNotRunning)
        }
        if !snapshot.tunnel.isAstralTunnelActive {
            reasons.append(.astralTunnelMissing)
        }
        if !snapshot.tunnel.isAustraliaResidentialNode {
            reasons.append(.wrongAstralNode)
        }
        if !reasons.isEmpty {
            return ProtectionStatus(mode: .blocked, reasons: reasons)
        }

        return ProtectionStatus(
            mode: .preparing,
            lockedTunnelInterface: snapshot.tunnel.interfaceName
        )
    }

    public static func runtimeDecision(
        for snapshot: EnvironmentSnapshot,
        lockedTunnelInterface: String,
        gatewayRunning: Bool
    ) -> ProtectionStatus {
        var reasons: [BlockReason] = []

        if !snapshot.tunnel.isAstralTunnelActive {
            reasons.append(.astralTunnelMissing)
        }
        if snapshot.tunnel.interfaceName != lockedTunnelInterface {
            reasons.append(.tunnelInterfaceChanged)
        }
        if snapshot.tunnel.selectedNode != nil,
           !snapshot.tunnel.isAustraliaResidentialNode {
            reasons.append(.wrongAstralNode)
        }
        if !gatewayRunning {
            reasons.append(.gatewayUnavailable)
        }

        if !reasons.isEmpty {
            return ProtectionStatus(
                mode: .blocked,
                reasons: reasons,
                lockedTunnelInterface: lockedTunnelInterface,
                gatewayRunning: gatewayRunning
            )
        }

        let ordinaryPathReady = snapshot.clash.localProxyAvailable
            && snapshot.clash.physicalInterfaceBound
            && snapshot.systemProxy.pointsToKnownClashPort

        return ProtectionStatus(
            mode: ordinaryPathReady ? .protected : .degraded,
            reasons: ordinaryPathReady ? [] : [.clashPathUnverified],
            lockedTunnelInterface: lockedTunnelInterface,
            gatewayRunning: true
        )
    }
}
