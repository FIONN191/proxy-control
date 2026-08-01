import Foundation

public protocol EnvironmentScanning: Sendable {
    func snapshot(clashPhysicalInterfaceVerified: Bool) async -> EnvironmentSnapshot
}

public actor EnvironmentScanner: EnvironmentScanning {
    private let runner: any CommandRunning
    private let processInspector: ProcessInspector
    private let networkInspector: NetworkInspector
    private let tunnelGuardian: TunnelGuardian
    private let clashInspector: ClashInspector

    public init(runner: any CommandRunning = ShellCommandRunner()) {
        self.runner = runner
        self.processInspector = ProcessInspector(runner: runner)
        self.networkInspector = NetworkInspector(runner: runner)
        self.tunnelGuardian = TunnelGuardian(runner: runner)
        self.clashInspector = ClashInspector(runner: runner)
    }

    public func snapshot(clashPhysicalInterfaceVerified: Bool = false) async -> EnvironmentSnapshot {
        async let claude = processInspector.claudeActivity()
        async let tunnel = tunnelGuardian.snapshot()
        async let systemProxy = networkInspector.systemProxy()
        async let conflicts = processInspector.conflictSnapshot()
        async let physicalInterface = networkInspector.defaultPhysicalInterface()
        let currentPhysicalInterface = await physicalInterface
        async let clash = clashInspector.snapshot(
            physicalInterface: currentPhysicalInterface,
            independentPathVerified: clashPhysicalInterfaceVerified
        )

        return await EnvironmentSnapshot(
            claude: claude,
            tunnel: tunnel,
            clash: clash,
            systemProxy: systemProxy,
            conflicts: conflicts,
            physicalInterface: currentPhysicalInterface
        )
    }
}
