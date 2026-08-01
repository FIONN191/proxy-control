import Foundation
import Testing
@testable import ProxyControlCore

@Test func coordinatorEntersDegradedClaudeProtectionWithoutClaimingClashReady() async throws {
    let environment = protectedTunnelEnvironment()
    let scanner = StubScanner(snapshots: [environment, environment])
    let gateway = StubGateway()
    let coordinator = ProtectionCoordinator(
        scanner: scanner,
        gateway: gateway,
        clashRouteManager: StubClashRouteManager()
    )

    let result = try await coordinator.enterProtection()

    #expect(result.protection.mode == .degraded)
    #expect(result.protection.gatewayRunning)
    #expect(await gateway.startedInterface() == "utun6")
}

@Test func coordinatorStopsGatewayWhenLockedTunnelChanges() async throws {
    let ready = protectedTunnelEnvironment()
    var changed = ready
    changed.tunnel.interfaceName = "utun7"
    let scanner = StubScanner(snapshots: [ready, ready, changed])
    let gateway = StubGateway()
    let coordinator = ProtectionCoordinator(
        scanner: scanner,
        gateway: gateway,
        clashRouteManager: StubClashRouteManager()
    )

    _ = try await coordinator.enterProtection()
    let result = await coordinator.scan()

    #expect(result.protection.mode == .blocked)
    #expect(!result.protection.gatewayRunning)
    #expect(await gateway.stopCount() == 1)
}

@Test func coordinatorRefusesExitWhileClaudeIsActiveAndKeepsGateway() async throws {
    let ready = protectedTunnelEnvironment()
    var active = ready
    active.claude.desktopRunning = true
    let scanner = StubScanner(snapshots: [ready, ready, active])
    let gateway = StubGateway()
    let coordinator = ProtectionCoordinator(
        scanner: scanner,
        gateway: gateway,
        clashRouteManager: StubClashRouteManager()
    )

    _ = try await coordinator.enterProtection()
    await #expect(throws: ProtectionCoordinatorError.self) {
        _ = try await coordinator.exitProtection()
    }

    #expect(await gateway.running())
    #expect(await gateway.stopCount() == 0)
}

@Test func coordinatorPreparesBothPathsAndRestoresOnlyThroughManagers() async throws {
    var before = protectedTunnelEnvironment()
    before.physicalInterface = "en0"
    before.clash = ClashSnapshot(
        processRunning: true,
        listeningPorts: [7897],
        controllerAvailable: true
    )

    var after = before
    after.clash.configuredOutboundInterface = "en0"
    after.clash.physicalInterfaceBound = true
    after.systemProxy = SystemProxySnapshot(
        httpEnabled: true,
        httpHost: "127.0.0.1",
        httpPort: 7897
    )

    let scanner = StubScanner(snapshots: [before, after, after])
    let gateway = StubGateway()
    let clashManager = StubClashRouteManager()
    let proxyManager = StubSystemProxyManager()
    let coordinator = ProtectionCoordinator(
        scanner: scanner,
        gateway: gateway,
        clashRouteManager: clashManager,
        systemProxyManager: proxyManager
    )

    let entered = try await coordinator.enterProtection()
    #expect(entered.protection.mode == .protected)
    #expect(await clashManager.appliedInterface() == "en0")
    #expect(await proxyManager.preparedPort() == 7897)

    _ = try await coordinator.exitProtection()
    #expect(await clashManager.restoreCount() == 1)
    #expect(await proxyManager.restoreCount() == 1)
}

@Test func coordinatorRecoveryKeepsOriginalOwnershipReceipts() async throws {
    var before = protectedTunnelEnvironment()
    before.physicalInterface = "en0"
    before.clash = ClashSnapshot(
        processRunning: true,
        listeningPorts: [7897],
        controllerAvailable: true
    )

    var protected = before
    protected.clash.configuredOutboundInterface = "en0"
    protected.clash.physicalInterfaceBound = true
    protected.systemProxy = SystemProxySnapshot(
        httpEnabled: true,
        httpHost: "127.0.0.1",
        httpPort: 7897
    )

    var failed = protected
    failed.tunnel.astralTunnelRunning = false
    failed.tunnel.gateway = nil
    failed.tunnel.interfaceName = nil

    let scanner = StubScanner(snapshots: [before, protected, failed, before, protected])
    let clashManager = StubClashRouteManager()
    let proxyManager = StubSystemProxyManager()
    let coordinator = ProtectionCoordinator(
        scanner: scanner,
        gateway: StubGateway(),
        clashRouteManager: clashManager,
        systemProxyManager: proxyManager
    )

    _ = try await coordinator.enterProtection()
    _ = await coordinator.scan()
    _ = try await coordinator.enterProtection()

    #expect(await clashManager.applyCount() == 1)
    #expect(await proxyManager.prepareCount() == 1)
}

private func protectedTunnelEnvironment() -> EnvironmentSnapshot {
    EnvironmentSnapshot(
        tunnel: TunnelSnapshot(
            astralRunning: true,
            astralTunnelRunning: true,
            gateway: "172.18.0.1",
            interfaceName: "utun6",
            selectedNode: "澳洲-住宅1"
        )
    )
}

private actor StubScanner: EnvironmentScanning {
    private var snapshots: [EnvironmentSnapshot]
    private var index = 0

    init(snapshots: [EnvironmentSnapshot]) {
        self.snapshots = snapshots
    }

    func snapshot(clashPhysicalInterfaceVerified: Bool) -> EnvironmentSnapshot {
        let selected = snapshots[min(index, snapshots.count - 1)]
        index += 1
        return selected
    }
}

private actor StubGateway: ClaudeGatewayControlling {
    let port: UInt16 = 17_891
    private var active = false
    private var interfaceName: String?
    private var stops = 0

    func start(requiredInterfaceName: String) {
        active = true
        interfaceName = requiredInterfaceName
    }

    func stop() {
        active = false
        stops += 1
    }

    func running() -> Bool { active }
    func startedInterface() -> String? { interfaceName }
    func stopCount() -> Int { stops }
}

private actor StubClashRouteManager: ClashRouteManaging {
    private var applied: String?
    private var applies = 0
    private var restores = 0

    func applyPhysicalInterface(_ interfaceName: String) -> ClashBindingReceipt {
        applied = interfaceName
        applies += 1
        return ClashBindingReceipt(
            previousInterfaceName: nil,
            appliedInterfaceName: interfaceName,
            modifiedByApp: true
        )
    }

    func restore(_ receipt: ClashBindingReceipt) {
        restores += 1
    }

    func appliedInterface() -> String? { applied }
    func applyCount() -> Int { applies }
    func restoreCount() -> Int { restores }
}

private actor StubSystemProxyManager: SystemProxyManaging {
    private var port: Int?
    private var prepares = 0
    private var restores = 0

    func prepareForClash(port: Int, physicalInterface: String) -> SystemProxyReceipt {
        self.port = port
        prepares += 1
        let setting = NetworkProxySetting(enabled: true, server: "127.0.0.1", port: port)
        let state = NetworkServiceProxyState(web: setting, secureWeb: setting, socks: setting)
        return SystemProxyReceipt(
            serviceName: "Wi-Fi",
            original: NetworkServiceProxyState(),
            applied: state,
            modifiedByApp: true
        )
    }

    func restore(_ receipt: SystemProxyReceipt) {
        restores += 1
    }

    func preparedPort() -> Int? { port }
    func prepareCount() -> Int { prepares }
    func restoreCount() -> Int { restores }
}
