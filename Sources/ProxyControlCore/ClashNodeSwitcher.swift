import Foundation

public protocol ClashNodeSwitching: Sendable {
    func select(groupName: String, nodeName: String) async throws
}

public actor ClashNodeSwitcher: ClashNodeSwitching {
    private let client: ClashControllerClient

    public init(runner: any CommandRunning = ShellCommandRunner()) {
        self.client = ClashControllerClient(runner: runner)
    }

    public func select(groupName: String, nodeName: String) async throws {
        try await client.selectProxy(groupName: groupName, nodeName: nodeName)
    }
}
