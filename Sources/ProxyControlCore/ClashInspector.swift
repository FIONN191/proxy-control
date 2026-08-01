import Foundation

public struct ClashInspector: Sendable {
    private let processInspector: ProcessInspector
    private let networkInspector: NetworkInspector
    private let controllerClient: ClashControllerClient

    public init(runner: any CommandRunning) {
        self.processInspector = ProcessInspector(runner: runner)
        self.networkInspector = NetworkInspector(runner: runner)
        self.controllerClient = ClashControllerClient(runner: runner)
    }

    public func snapshot(
        physicalInterface: String?,
        independentPathVerified: Bool = false
    ) async -> ClashSnapshot {
        async let running = processInspector.clashRunning()
        async let ports = networkInspector.listeningTCPPorts([7897, 7890])
        async let controller = controllerClient.readStatus()
        let values = await (running, ports, controller)
        let configuredForPhysicalInterface = values.2.interfaceName != nil
            && values.2.interfaceName == physicalInterface

        return ClashSnapshot(
            processRunning: values.0,
            listeningPorts: values.1,
            controllerAvailable: values.2.available,
            coreVersion: values.2.version,
            activeGroup: values.2.activeGroup,
            activeNode: values.2.activeNode,
            activeNodeDelayMilliseconds: values.2.activeNodeDelayMilliseconds,
            lowestLatencyNode: values.2.lowestLatencyNode,
            lowestLatencyMilliseconds: values.2.lowestLatencyMilliseconds,
            configuredOutboundInterface: values.2.interfaceName,
            physicalInterfaceBound: configuredForPhysicalInterface && independentPathVerified
        )
    }
}
