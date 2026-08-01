import Foundation

public struct ClashBindingReceipt: Equatable, Sendable {
    public var previousInterfaceName: String?
    public var appliedInterfaceName: String
    public var modifiedByApp: Bool

    public init(
        previousInterfaceName: String?,
        appliedInterfaceName: String,
        modifiedByApp: Bool
    ) {
        self.previousInterfaceName = previousInterfaceName
        self.appliedInterfaceName = appliedInterfaceName
        self.modifiedByApp = modifiedByApp
    }
}

public protocol ClashRouteManaging: Sendable {
    func applyPhysicalInterface(_ interfaceName: String) async throws -> ClashBindingReceipt
    func restore(_ receipt: ClashBindingReceipt) async throws
}

public actor ClashRouteManager: ClashRouteManaging {
    private let client: ClashControllerClient

    public init(runner: any CommandRunning = ShellCommandRunner()) {
        self.client = ClashControllerClient(runner: runner)
    }

    public func applyPhysicalInterface(_ interfaceName: String) async throws -> ClashBindingReceipt {
        let before = await client.readStatus()
        guard before.available else {
            throw ClashControllerError.controllerUnavailable
        }

        if before.interfaceName == interfaceName {
            return ClashBindingReceipt(
                previousInterfaceName: interfaceName,
                appliedInterfaceName: interfaceName,
                modifiedByApp: false
            )
        }

        try await client.setInterfaceName(interfaceName)
        let after = await client.readStatus()
        guard after.available, after.interfaceName == interfaceName else {
            try? await client.setInterfaceName(before.interfaceName)
            throw ClashControllerError.verificationFailed(interfaceName)
        }

        return ClashBindingReceipt(
            previousInterfaceName: before.interfaceName,
            appliedInterfaceName: interfaceName,
            modifiedByApp: true
        )
    }

    public func restore(_ receipt: ClashBindingReceipt) async throws {
        guard receipt.modifiedByApp else { return }
        let current = await client.readStatus()
        guard current.available else {
            throw ClashControllerError.controllerUnavailable
        }

        // 只恢复仍由本 App 持有的值，避免覆盖用户后来手动做出的选择。
        guard current.interfaceName == receipt.appliedInterfaceName else { return }
        try await client.setInterfaceName(receipt.previousInterfaceName)
    }
}
