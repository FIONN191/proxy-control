import Foundation

public enum ProtectionCoordinatorError: Error, LocalizedError, Sendable {
    case entryBlocked([BlockReason])
    case claudeActivePreventsExit([String])
    case gatewayStartFailed(String)
    case cleanupFailed(String)

    public var errorDescription: String? {
        switch self {
        case .entryBlocked(let reasons):
            let message = reasons.map(\.displayName).joined(separator: "、")
            return "暂时不能进入保护模式：\(message)"
        case .claudeActivePreventsExit(let clients):
            return "\(clients.joined(separator: "、")) 正在运行，不能退出保护模式"
        case .gatewayStartFailed(let message):
            return message
        case .cleanupFailed(let message):
            return "保护模式已停止，但部分设置恢复失败：\(message)"
        }
    }
}

public actor ProtectionCoordinator {
    private let scanner: any EnvironmentScanning
    private let gateway: any ClaudeGatewayControlling
    private let clashRouteManager: any ClashRouteManaging
    private let systemProxyManager: any SystemProxyManaging
    private var clashPhysicalInterfaceVerified = false
    private var lockedTunnelInterface: String?
    private var clashBindingReceipt: ClashBindingReceipt?
    private var systemProxyReceipt: SystemProxyReceipt?
    private var current = CoordinatorSnapshot()

    public init(
        scanner: any EnvironmentScanning = EnvironmentScanner(),
        gateway: any ClaudeGatewayControlling = ClaudeGateway(),
        clashRouteManager: any ClashRouteManaging = ClashRouteManager(),
        systemProxyManager: any SystemProxyManaging = SystemProxyCoordinator()
    ) {
        self.scanner = scanner
        self.gateway = gateway
        self.clashRouteManager = clashRouteManager
        self.systemProxyManager = systemProxyManager
    }

    public func state() -> CoordinatorSnapshot {
        current
    }

    public func setClashPhysicalInterfaceVerified(_ verified: Bool) {
        clashPhysicalInterfaceVerified = verified
    }

    @discardableResult
    public func scan() async -> CoordinatorSnapshot {
        let environment = await scanner.snapshot(
            clashPhysicalInterfaceVerified: clashPhysicalInterfaceVerified
        )

        guard let lockedTunnelInterface else {
            current = CoordinatorSnapshot(
                environment: environment,
                protection: ProtectionStatus(mode: .idle),
                lastError: current.lastError
            )
            return current
        }

        let gatewayRunning = await gateway.running()
        var protection = ProtectionStateMachine.runtimeDecision(
            for: environment,
            lockedTunnelInterface: lockedTunnelInterface,
            gatewayRunning: gatewayRunning
        )

        if protection.mode == .blocked {
            await gateway.stop()
            protection.gatewayRunning = false
        }

        current = CoordinatorSnapshot(
            environment: environment,
            protection: protection,
            lastError: current.lastError
        )
        return current
    }

    @discardableResult
    public func enterProtection() async throws -> CoordinatorSnapshot {
        let environment = await scanner.snapshot(
            clashPhysicalInterfaceVerified: clashPhysicalInterfaceVerified
        )
        let preparation = ProtectionStateMachine.preparationDecision(for: environment)

        guard preparation.mode == .preparing,
              let interfaceName = preparation.lockedTunnelInterface else {
            current = CoordinatorSnapshot(
                environment: environment,
                protection: preparation,
                lastError: preparation.reasons.map(\.displayName).joined(separator: "、")
            )
            throw ProtectionCoordinatorError.entryBlocked(preparation.reasons)
        }

        current = CoordinatorSnapshot(
            environment: environment,
            protection: preparation
        )

        do {
            try await gateway.start(requiredInterfaceName: interfaceName)
        } catch {
            let message = error.localizedDescription
            current = CoordinatorSnapshot(
                environment: environment,
                protection: ProtectionStatus(
                    mode: .blocked,
                    reasons: [.gatewayUnavailable],
                    lockedTunnelInterface: interfaceName,
                    gatewayRunning: false
                ),
                lastError: message
            )
            throw ProtectionCoordinatorError.gatewayStartFailed(message)
        }

        lockedTunnelInterface = interfaceName
        if let physicalInterface = environment.physicalInterface,
           environment.clash.controllerAvailable {
            if let existingReceipt = clashBindingReceipt {
                clashPhysicalInterfaceVerified = existingReceipt.appliedInterfaceName == physicalInterface
            } else {
                do {
                    clashBindingReceipt = try await clashRouteManager.applyPhysicalInterface(physicalInterface)
                    clashPhysicalInterfaceVerified = true
                    current.lastError = nil
                } catch {
                    clashBindingReceipt = nil
                    clashPhysicalInterfaceVerified = false
                    current.lastError = error.localizedDescription
                }
            }

            if clashPhysicalInterfaceVerified,
               systemProxyReceipt == nil,
               let clashPort = environment.clash.listeningPorts.first {
                do {
                    systemProxyReceipt = try await systemProxyManager.prepareForClash(
                        port: clashPort,
                        physicalInterface: physicalInterface
                    )
                } catch {
                    systemProxyReceipt = nil
                    current.lastError = error.localizedDescription
                }
            }
        } else {
            if clashBindingReceipt == nil {
                clashPhysicalInterfaceVerified = false
            }
            current.lastError = "Clash 普通线路未配置，Claude 网关仍保持安全"
        }
        return await scan()
    }

    @discardableResult
    public func exitProtection() async throws -> CoordinatorSnapshot {
        let environment = await scanner.snapshot(
            clashPhysicalInterfaceVerified: clashPhysicalInterfaceVerified
        )
        if environment.claude.isActive {
            throw ProtectionCoordinatorError.claudeActivePreventsExit(environment.claude.labels)
        }

        await gateway.stop()
        var cleanupErrors: [String] = []
        if let systemProxyReceipt {
            do {
                try await systemProxyManager.restore(systemProxyReceipt)
            } catch {
                cleanupErrors.append(error.localizedDescription)
            }
        }
        if let clashBindingReceipt {
            do {
                try await clashRouteManager.restore(clashBindingReceipt)
            } catch {
                cleanupErrors.append(error.localizedDescription)
            }
        }
        lockedTunnelInterface = nil
        clashBindingReceipt = nil
        systemProxyReceipt = nil
        clashPhysicalInterfaceVerified = false
        current = CoordinatorSnapshot(
            environment: environment,
            protection: ProtectionStatus(mode: .idle)
        )
        if !cleanupErrors.isEmpty {
            current.lastError = cleanupErrors.joined(separator: "；")
            throw ProtectionCoordinatorError.cleanupFailed(current.lastError ?? "未知错误")
        }
        return current
    }
}
