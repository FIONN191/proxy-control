import Foundation

public enum ProtectionMode: String, Codable, Sendable {
    case idle
    case preparing
    case protected
    case degraded
    case blocked
}

public enum BlockReason: String, Codable, Sendable, CaseIterable {
    case claudeAlreadyRunning
    case astralNotRunning
    case astralTunnelMissing
    case wrongAstralNode
    case tunnelInterfaceChanged
    case gatewayUnavailable
    case clashPathUnverified

    public var displayName: String {
        switch self {
        case .claudeAlreadyRunning:
            return "发现未受保护的 Claude 进程"
        case .astralNotRunning:
            return "星云加速器未运行"
        case .astralTunnelMissing:
            return "未检测到星云 TUN"
        case .wrongAstralNode:
            return "当前节点不是澳洲-住宅1"
        case .tunnelInterfaceChanged:
            return "星云 TUN 接口已经变化"
        case .gatewayUnavailable:
            return "Claude 安全网关不可用"
        case .clashPathUnverified:
            return "Clash 普通线路尚未验证"
        }
    }
}

public struct ClaudeActivity: Equatable, Sendable {
    public var desktopRunning: Bool
    public var codeRunning: Bool
    public var protectedChromeRunning: Bool

    public init(
        desktopRunning: Bool = false,
        codeRunning: Bool = false,
        protectedChromeRunning: Bool = false
    ) {
        self.desktopRunning = desktopRunning
        self.codeRunning = codeRunning
        self.protectedChromeRunning = protectedChromeRunning
    }

    public var isActive: Bool {
        desktopRunning || codeRunning || protectedChromeRunning
    }

    public var labels: [String] {
        var values: [String] = []
        if desktopRunning { values.append("Claude Desktop") }
        if codeRunning { values.append("Claude Code") }
        if protectedChromeRunning { values.append("Claude 浏览器") }
        return values
    }
}

public struct TunnelSnapshot: Equatable, Sendable {
    public var astralRunning: Bool
    public var astralTunnelRunning: Bool
    public var gateway: String?
    public var interfaceName: String?
    public var selectedNode: String?

    public init(
        astralRunning: Bool = false,
        astralTunnelRunning: Bool = false,
        gateway: String? = nil,
        interfaceName: String? = nil,
        selectedNode: String? = nil
    ) {
        self.astralRunning = astralRunning
        self.astralTunnelRunning = astralTunnelRunning
        self.gateway = gateway
        self.interfaceName = interfaceName
        self.selectedNode = selectedNode
    }

    public var isAstralTunnelActive: Bool {
        astralTunnelRunning
            && gateway == "172.18.0.1"
            && interfaceName?.hasPrefix("utun") == true
    }

    public var isAustraliaResidentialNode: Bool {
        selectedNode == "澳洲-住宅1"
    }
}

public struct SystemProxySnapshot: Equatable, Sendable {
    public var httpEnabled: Bool
    public var httpHost: String?
    public var httpPort: Int?
    public var httpsEnabled: Bool
    public var httpsHost: String?
    public var httpsPort: Int?
    public var socksEnabled: Bool
    public var socksHost: String?
    public var socksPort: Int?

    public init(
        httpEnabled: Bool = false,
        httpHost: String? = nil,
        httpPort: Int? = nil,
        httpsEnabled: Bool = false,
        httpsHost: String? = nil,
        httpsPort: Int? = nil,
        socksEnabled: Bool = false,
        socksHost: String? = nil,
        socksPort: Int? = nil
    ) {
        self.httpEnabled = httpEnabled
        self.httpHost = httpHost
        self.httpPort = httpPort
        self.httpsEnabled = httpsEnabled
        self.httpsHost = httpsHost
        self.httpsPort = httpsPort
        self.socksEnabled = socksEnabled
        self.socksHost = socksHost
        self.socksPort = socksPort
    }

    public var pointsToKnownClashPort: Bool {
        let clashPorts = Set([7890, 7897])
        return (httpEnabled && httpHost == "127.0.0.1" && httpPort.map(clashPorts.contains) == true)
            || (httpsEnabled && httpsHost == "127.0.0.1" && httpsPort.map(clashPorts.contains) == true)
    }
}

public struct ClashSnapshot: Equatable, Sendable {
    public var processRunning: Bool
    public var listeningPorts: [Int]
    public var controllerAvailable: Bool
    public var coreVersion: String?
    public var activeGroup: String?
    public var activeNode: String?
    public var activeNodeDelayMilliseconds: Int?
    public var lowestLatencyNode: String?
    public var lowestLatencyMilliseconds: Int?
    public var configuredOutboundInterface: String?
    public var physicalInterfaceBound: Bool

    public init(
        processRunning: Bool = false,
        listeningPorts: [Int] = [],
        controllerAvailable: Bool = false,
        coreVersion: String? = nil,
        activeGroup: String? = nil,
        activeNode: String? = nil,
        activeNodeDelayMilliseconds: Int? = nil,
        lowestLatencyNode: String? = nil,
        lowestLatencyMilliseconds: Int? = nil,
        configuredOutboundInterface: String? = nil,
        physicalInterfaceBound: Bool = false
    ) {
        self.processRunning = processRunning
        self.listeningPorts = listeningPorts
        self.controllerAvailable = controllerAvailable
        self.coreVersion = coreVersion
        self.activeGroup = activeGroup
        self.activeNode = activeNode
        self.activeNodeDelayMilliseconds = activeNodeDelayMilliseconds
        self.lowestLatencyNode = lowestLatencyNode
        self.lowestLatencyMilliseconds = lowestLatencyMilliseconds
        self.configuredOutboundInterface = configuredOutboundInterface
        self.physicalInterfaceBound = physicalInterfaceBound
    }

    public var localProxyAvailable: Bool {
        processRunning && !listeningPorts.isEmpty
    }
}

public struct ConflictSnapshot: Equatable, Sendable {
    public var v2rayNRunning: Bool
    public var auroraRunning: Bool

    public init(v2rayNRunning: Bool = false, auroraRunning: Bool = false) {
        self.v2rayNRunning = v2rayNRunning
        self.auroraRunning = auroraRunning
    }
}

public struct EnvironmentSnapshot: Equatable, Sendable {
    public var claude: ClaudeActivity
    public var tunnel: TunnelSnapshot
    public var clash: ClashSnapshot
    public var systemProxy: SystemProxySnapshot
    public var conflicts: ConflictSnapshot
    public var physicalInterface: String?

    public init(
        claude: ClaudeActivity = ClaudeActivity(),
        tunnel: TunnelSnapshot = TunnelSnapshot(),
        clash: ClashSnapshot = ClashSnapshot(),
        systemProxy: SystemProxySnapshot = SystemProxySnapshot(),
        conflicts: ConflictSnapshot = ConflictSnapshot(),
        physicalInterface: String? = nil
    ) {
        self.claude = claude
        self.tunnel = tunnel
        self.clash = clash
        self.systemProxy = systemProxy
        self.conflicts = conflicts
        self.physicalInterface = physicalInterface
    }
}

public struct ProtectionStatus: Equatable, Sendable {
    public var mode: ProtectionMode
    public var reasons: [BlockReason]
    public var lockedTunnelInterface: String?
    public var gatewayRunning: Bool

    public init(
        mode: ProtectionMode,
        reasons: [BlockReason] = [],
        lockedTunnelInterface: String? = nil,
        gatewayRunning: Bool = false
    ) {
        self.mode = mode
        self.reasons = reasons
        self.lockedTunnelInterface = lockedTunnelInterface
        self.gatewayRunning = gatewayRunning
    }
}

public struct CoordinatorSnapshot: Equatable, Sendable {
    public var environment: EnvironmentSnapshot
    public var protection: ProtectionStatus
    public var lastError: String?

    public init(
        environment: EnvironmentSnapshot = EnvironmentSnapshot(),
        protection: ProtectionStatus = ProtectionStatus(mode: .idle),
        lastError: String? = nil
    ) {
        self.environment = environment
        self.protection = protection
        self.lastError = lastError
    }

    public var canLaunchClaude: Bool {
        protection.gatewayRunning
            && (protection.mode == .protected || protection.mode == .degraded)
    }
}
