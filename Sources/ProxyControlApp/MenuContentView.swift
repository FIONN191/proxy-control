import AppKit
import ProxyControlCore
import SwiftUI

enum ControlPanelPresentation {
    case mainWindow
    case menuBar
}

struct MenuContentView: View {
    @ObservedObject var model: AppModel
    let presentation: ControlPanelPresentation

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                protectionCard
                tunnelCard
                ordinaryNetworkCard
                launcherCard
                conflictCard
                footer
            }
            .padding(16)
        }
        .frame(
            minWidth: 430,
            idealWidth: presentation == .mainWindow ? 520 : 430,
            maxWidth: presentation == .mainWindow ? .infinity : 430,
            minHeight: presentation == .mainWindow ? 600 : 680,
            idealHeight: presentation == .mainWindow ? 760 : 680,
            maxHeight: presentation == .mainWindow ? .infinity : 680
        )
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: model.menuBarSymbol)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(statusColor)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text("代理中控")
                        .font(.title2.bold())
                    Text("ALPHA")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.orange.opacity(0.17), in: Capsule())
                        .foregroundStyle(.orange)
                }
                Text(statusTitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.isBusy {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button {
                    Task { await model.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("只读刷新")
            }
        }
    }

    private var protectionCard: some View {
        card("Claude 保护", symbol: "lock.shield") {
            VStack(alignment: .leading, spacing: 9) {
                infoRow("安全网关", value: model.snapshot.protection.gatewayRunning ? "127.0.0.1:17891 已启动" : "未启动")
                infoRow(
                    "Claude 进程",
                    value: model.snapshot.environment.claude.labels.isEmpty
                        ? "未运行"
                        : model.snapshot.environment.claude.labels.joined(separator: "、")
                )

                if !model.snapshot.protection.reasons.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(model.snapshot.protection.reasons, id: \.self) { reason in
                            Label(reason.displayName, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(reason == .clashPathUnverified ? .orange : .red)
                        }
                    }
                }

                if let message = model.message, !message.isEmpty {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    Button("进入保护模式") { model.enterProtection() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!model.canEnterProtection || model.isBusy)
                    Button("退出保护模式") { model.exitProtection() }
                        .disabled(!model.canExitProtection || model.isBusy)
                    Spacer()
                }

                if model.snapshot.environment.claude.isActive {
                    Text("Claude 正在运行：澳洲节点锁定，不能退出、切换、重连或测速。")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private var tunnelCard: some View {
        card("澳洲住宅线路", symbol: "globe.asia.australia.fill") {
            VStack(alignment: .leading, spacing: 7) {
                infoRow("星云", value: model.snapshot.environment.tunnel.astralRunning ? "正在运行" : "未运行")
                infoRow("当前节点", value: model.snapshot.environment.tunnel.selectedNode ?? "未识别（请保持星云主窗口可见）")
                infoRow("TUN 接口", value: model.snapshot.environment.tunnel.interfaceName ?? "未检测到")
                infoRow("网关", value: model.snapshot.environment.tunnel.gateway ?? "未检测到")

                HStack {
                    Button("打开星云窗口") { model.openApplication(named: "星云加速器") }
                    Spacer()
                    Label("只读监控，不主动测速", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var ordinaryNetworkCard: some View {
        card("普通网络（Clash）", symbol: "network") {
            VStack(alignment: .leading, spacing: 7) {
                infoRow("Clash Core", value: model.snapshot.environment.clash.processRunning ? "正在运行" : "未运行")
                infoRow(
                    "Controller",
                    value: model.snapshot.environment.clash.controllerAvailable
                        ? "已连接 \(model.snapshot.environment.clash.coreVersion ?? "")"
                        : "不可用"
                )
                infoRow(
                    "本地端口",
                    value: model.snapshot.environment.clash.listeningPorts.isEmpty
                        ? "未检测到"
                        : model.snapshot.environment.clash.listeningPorts.map(String.init).joined(separator: "、")
                )
                infoRow("物理接口", value: model.snapshot.environment.physicalInterface ?? "未识别")
                infoRow(
                    "Clash 出站绑定",
                    value: model.snapshot.environment.clash.configuredOutboundInterface ?? "未配置"
                )
                infoRow(
                    "当前节点",
                    value: clashNodeDescription
                )
                infoRow(
                    "最低延迟",
                    value: lowestClashNodeDescription
                )
                infoRow(
                    "系统代理",
                    value: model.snapshot.environment.systemProxy.pointsToKnownClashPort
                        ? "指向 Clash"
                        : "未指向 Clash"
                )
                infoRow(
                    "双路径隔离",
                    value: model.snapshot.environment.clash.physicalInterfaceBound
                        ? "已验证"
                        : "Alpha 尚未验证"
                )

                HStack {
                    Button("打开 Clash Verge") { model.openApplication(named: "Clash Verge") }
                    Button("切到最低延迟") { model.switchToLowestClashNode() }
                        .disabled(
                            model.isBusy
                                || model.snapshot.environment.clash.lowestLatencyNode == nil
                                || model.snapshot.environment.clash.lowestLatencyNode == model.snapshot.environment.clash.activeNode
                        )
                    Spacer()
                    Text("只读 Clash 已有延迟，不测试澳洲节点")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private var launcherCard: some View {
        card("受保护启动 Claude", symbol: "play.circle.fill") {
            VStack(alignment: .leading, spacing: 8) {
                Text("仅以下入口会显式使用 Claude 安全网关。已经普通启动的 Claude 不会被自动接管。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Button("Claude Code") { model.launch(.code) }
                    Button("Claude Desktop") { model.launch(.desktop) }
                    Button("Claude 浏览器") { model.launch(.browser) }
                }
                .disabled(!model.canLaunchClaude)
            }
        }
    }

    private var conflictCard: some View {
        card("冲突检查", symbol: "exclamationmark.arrow.triangle.2.circlepath") {
            VStack(alignment: .leading, spacing: 7) {
                infoRow("v2rayN / Xray", value: model.snapshot.environment.conflicts.v2rayNRunning ? "正在运行" : "未运行")
                infoRow("极光 / 其他 Mihomo", value: model.snapshot.environment.conflicts.auroraRunning ? "正在运行" : "未运行")
                Text("Alpha 只提示冲突，不关闭其他代理，也不抢写系统代理。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("复制脱敏诊断") { model.copyRedactedDiagnostic() }
                .buttonStyle(.borderless)
            Spacer()
            if presentation == .menuBar {
                Button("打开主窗口") {
                    openWindow(id: "main")
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
                .buttonStyle(.borderless)
            }
            Button("退出代理中控") { model.quit() }
                .buttonStyle(.borderless)
                .disabled(!model.canQuit)
        }
    }

    @ViewBuilder
    private func card<Content: View>(
        _ title: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol)
                .font(.headline)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(.quaternary, lineWidth: 1)
        }
    }

    private func infoRow(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.subheadline)
    }

    private var statusTitle: String {
        switch model.snapshot.protection.mode {
        case .idle:
            return "未进入保护模式"
        case .preparing:
            return "正在检查保护条件"
        case .protected:
            return "Claude 与普通网络双路径已验证"
        case .degraded:
            return "Claude 已锁定，普通路径待验证"
        case .blocked:
            return "保护条件不成立"
        }
    }

    private var statusColor: Color {
        switch model.snapshot.protection.mode {
        case .protected:
            return .green
        case .degraded, .preparing:
            return .orange
        case .blocked:
            return .red
        case .idle:
            return .secondary
        }
    }

    private var clashNodeDescription: String {
        guard let node = model.snapshot.environment.clash.activeNode else {
            return "未读取"
        }
        if let delay = model.snapshot.environment.clash.activeNodeDelayMilliseconds {
            return "\(node) · \(delay) ms（已有记录）"
        }
        return node
    }

    private var lowestClashNodeDescription: String {
        guard let node = model.snapshot.environment.clash.lowestLatencyNode,
              let delay = model.snapshot.environment.clash.lowestLatencyMilliseconds else {
            return "暂无已有记录"
        }
        return "\(node) · \(delay) ms"
    }
}
