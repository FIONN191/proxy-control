import AppKit
import Foundation
import ProxyControlCore

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshot = CoordinatorSnapshot()
    @Published private(set) var isBusy = false
    @Published var message: String?

    private let coordinator: ProtectionCoordinator
    private let launcher: ClaudeLauncher
    private let clashNodeSwitcher: any ClashNodeSwitching
    private var monitorTask: Task<Void, Never>?

    init(
        coordinator: ProtectionCoordinator = ProtectionCoordinator(),
        launcher: ClaudeLauncher = ClaudeLauncher(),
        clashNodeSwitcher: any ClashNodeSwitching = ClashNodeSwitcher()
    ) {
        self.coordinator = coordinator
        self.launcher = launcher
        self.clashNodeSwitcher = clashNodeSwitcher
    }

    var menuBarSymbol: String {
        switch snapshot.protection.mode {
        case .protected:
            return "lock.shield.fill"
        case .degraded:
            return "exclamationmark.shield.fill"
        case .blocked:
            return "xmark.shield.fill"
        case .preparing:
            return "hourglass"
        case .idle:
            return "shield"
        }
    }

    var canLaunchClaude: Bool {
        snapshot.canLaunchClaude && !isBusy
    }

    var canEnterProtection: Bool {
        snapshot.protection.mode == .idle || snapshot.protection.mode == .blocked
    }

    var canExitProtection: Bool {
        snapshot.protection.lockedTunnelInterface != nil
            && !snapshot.environment.claude.isActive
    }

    var canQuit: Bool {
        snapshot.protection.lockedTunnelInterface == nil
    }

    func startMonitoring() {
        guard monitorTask == nil else { return }
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func refresh() async {
        snapshot = await coordinator.scan()
    }

    func enterProtection() {
        guard !isBusy else { return }
        isBusy = true
        message = nil
        Task {
            defer { isBusy = false }
            do {
                snapshot = try await coordinator.enterProtection()
                message = snapshot.protection.mode == .protected
                    ? "双路径保护已就绪"
                    : "Claude 安全网关已锁定；普通 Clash 路径仍待验证"
            } catch {
                snapshot = await coordinator.state()
                message = error.localizedDescription
                NSSound.beep()
            }
        }
    }

    func exitProtection() {
        guard !isBusy else { return }
        isBusy = true
        message = nil
        Task {
            defer { isBusy = false }
            do {
                snapshot = try await coordinator.exitProtection()
                message = "Claude 安全网关已停止；星云连接保持不变"
            } catch {
                snapshot = await coordinator.state()
                message = error.localizedDescription
                NSSound.beep()
            }
        }
    }

    func launch(_ target: ClaudeLaunchTarget) {
        guard canLaunchClaude else {
            message = "请先进入 Claude 保护模式"
            NSSound.beep()
            return
        }

        if target == .code {
            chooseCodeDirectoryAndLaunch()
            return
        }
        performLaunch(target, workingDirectory: nil)
    }

    func openApplication(named name: String) {
        let candidates: [String]
        switch name {
        case "星云加速器":
            candidates = ["/Applications/星云加速器.app"]
        case "Clash Verge":
            candidates = [
                "/Applications/Clash Verge.app",
                "/Applications/Clash Verge Rev.app",
            ]
        default:
            candidates = []
        }

        guard let path = candidates.first(where: FileManager.default.fileExists(atPath:)) else {
            message = "没有找到 \(name)"
            NSSound.beep()
            return
        }
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: path),
            configuration: NSWorkspace.OpenConfiguration()
        )
    }

    func switchToLowestClashNode() {
        guard !isBusy,
              let group = snapshot.environment.clash.activeGroup,
              let node = snapshot.environment.clash.lowestLatencyNode else {
            message = "Clash 暂无可用的延迟记录"
            NSSound.beep()
            return
        }

        isBusy = true
        message = nil
        Task {
            defer { isBusy = false }
            do {
                try await clashNodeSwitcher.select(groupName: group, nodeName: node)
                message = "普通 Clash 线路已切换到 \(node)；Claude 澳洲线路未改变"
                try? await Task.sleep(for: .milliseconds(300))
                await refresh()
            } catch {
                message = error.localizedDescription
                NSSound.beep()
            }
        }
    }

    func quit() {
        guard canQuit else {
            message = "请先关闭所有 Claude，并安全退出保护模式"
            NSSound.beep()
            return
        }
        NSApplication.shared.terminate(nil)
    }

    func copyRedactedDiagnostic() {
        let report = DiagnosticReport.redacted(snapshot: snapshot)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        message = "脱敏诊断已复制，不包含 Controller Secret 或账号令牌"
    }

    private func chooseCodeDirectoryAndLaunch() {
        let panel = NSOpenPanel()
        panel.title = "选择 Claude Code 工作目录"
        panel.prompt = "在此目录启动"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser

        if panel.runModal() == .OK, let path = panel.url?.path {
            performLaunch(.code, workingDirectory: path)
        }
    }

    private func performLaunch(_ target: ClaudeLaunchTarget, workingDirectory: String?) {
        isBusy = true
        message = nil
        Task {
            defer { isBusy = false }
            do {
                try await launcher.launch(
                    target,
                    allowed: snapshot.canLaunchClaude,
                    workingDirectory: workingDirectory
                )
                message = launchSuccessMessage(for: target)
                try? await Task.sleep(for: .milliseconds(500))
                await refresh()
            } catch {
                message = error.localizedDescription
                NSSound.beep()
            }
        }
    }

    private func launchSuccessMessage(for target: ClaudeLaunchTarget) -> String {
        switch target {
        case .code:
            return "已从受保护终端入口启动 Claude Code"
        case .desktop:
            return "已使用显式代理启动 Claude Desktop"
        case .browser:
            return "已打开 Claude 专用 Chrome；请在该独立 Profile 中登录并安装扩展"
        }
    }
}
