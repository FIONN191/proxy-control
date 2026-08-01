import Testing
@testable import ProxyControlCore

@Test func preparationBlocksUnprotectedClaude() {
    let snapshot = EnvironmentSnapshot(
        claude: ClaudeActivity(desktopRunning: true),
        tunnel: TunnelSnapshot(
            astralRunning: true,
            astralTunnelRunning: true,
            gateway: "172.18.0.1",
            interfaceName: "utun6",
            selectedNode: "澳洲-住宅1"
        ),
        clash: ClashSnapshot(
            processRunning: true,
            listeningPorts: [7897],
            physicalInterfaceBound: true
        )
    )

    let status = ProtectionStateMachine.preparationDecision(for: snapshot)

    #expect(status.mode == .blocked)
    #expect(status.reasons.contains(.claudeAlreadyRunning))
}

@Test func preparationRequiresAustraliaResidentialNode() {
    let snapshot = EnvironmentSnapshot(
        tunnel: TunnelSnapshot(
            astralRunning: true,
            astralTunnelRunning: true,
            gateway: "172.18.0.1",
            interfaceName: "utun6",
            selectedNode: "美国-住宅1"
        ),
        clash: ClashSnapshot(
            processRunning: true,
            listeningPorts: [7897],
            physicalInterfaceBound: true
        )
    )

    let status = ProtectionStateMachine.preparationDecision(for: snapshot)

    #expect(status.mode == .blocked)
    #expect(status.reasons.contains(.wrongAstralNode))
}

@Test func preparationSucceedsWithAllInvariants() {
    let snapshot = EnvironmentSnapshot(
        tunnel: TunnelSnapshot(
            astralRunning: true,
            astralTunnelRunning: true,
            gateway: "172.18.0.1",
            interfaceName: "utun6",
            selectedNode: "澳洲-住宅1"
        ),
        clash: ClashSnapshot(
            processRunning: true,
            listeningPorts: [7897],
            physicalInterfaceBound: true
        )
    )

    let status = ProtectionStateMachine.preparationDecision(for: snapshot)

    #expect(status.mode == .preparing)
    #expect(status.lockedTunnelInterface == "utun6")
}

@Test func runtimeBlocksWhenTunnelInterfaceChanges() {
    let snapshot = EnvironmentSnapshot(
        tunnel: TunnelSnapshot(
            astralRunning: true,
            astralTunnelRunning: true,
            gateway: "172.18.0.1",
            interfaceName: "utun7",
            selectedNode: "澳洲-住宅1"
        )
    )

    let status = ProtectionStateMachine.runtimeDecision(
        for: snapshot,
        lockedTunnelInterface: "utun6",
        gatewayRunning: true
    )

    #expect(status.mode == .blocked)
    #expect(status.reasons.contains(.tunnelInterfaceChanged))
}

@Test func runtimeDegradesWithoutVerifiedOrdinaryPath() {
    let snapshot = EnvironmentSnapshot(
        tunnel: TunnelSnapshot(
            astralRunning: true,
            astralTunnelRunning: true,
            gateway: "172.18.0.1",
            interfaceName: "utun6",
            selectedNode: "澳洲-住宅1"
        ),
        clash: ClashSnapshot(processRunning: true, listeningPorts: [7897]),
        systemProxy: SystemProxySnapshot(
            httpEnabled: true,
            httpHost: "127.0.0.1",
            httpPort: 7897
        )
    )

    let status = ProtectionStateMachine.runtimeDecision(
        for: snapshot,
        lockedTunnelInterface: "utun6",
        gatewayRunning: true
    )

    #expect(status.mode == .degraded)
    #expect(status.reasons == [.clashPathUnverified])
}

@Test func runtimeProtectsWhenBothPathsAreVerified() {
    let snapshot = EnvironmentSnapshot(
        tunnel: TunnelSnapshot(
            astralRunning: true,
            astralTunnelRunning: true,
            gateway: "172.18.0.1",
            interfaceName: "utun6",
            selectedNode: "澳洲-住宅1"
        ),
        clash: ClashSnapshot(
            processRunning: true,
            listeningPorts: [7897],
            physicalInterfaceBound: true
        ),
        systemProxy: SystemProxySnapshot(
            httpEnabled: true,
            httpHost: "127.0.0.1",
            httpPort: 7897
        )
    )

    let status = ProtectionStateMachine.runtimeDecision(
        for: snapshot,
        lockedTunnelInterface: "utun6",
        gatewayRunning: true
    )

    #expect(status.mode == .protected)
    #expect(status.reasons.isEmpty)
}

@Test func runtimeBlocksWhenVisibleAstralNodeChanges() {
    let snapshot = EnvironmentSnapshot(
        tunnel: TunnelSnapshot(
            astralRunning: true,
            astralTunnelRunning: true,
            gateway: "172.18.0.1",
            interfaceName: "utun6",
            selectedNode: "美国-住宅1"
        )
    )

    let status = ProtectionStateMachine.runtimeDecision(
        for: snapshot,
        lockedTunnelInterface: "utun6",
        gatewayRunning: true
    )

    #expect(status.mode == .blocked)
    #expect(status.reasons.contains(.wrongAstralNode))
}
