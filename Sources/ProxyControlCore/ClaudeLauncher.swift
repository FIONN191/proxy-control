import Foundation

public enum ClaudeLaunchTarget: String, Sendable {
    case code
    case desktop
    case browser
}

public struct ClaudeLaunchCommand: Equatable, Sendable {
    public var executable: String
    public var arguments: [String]

    public init(executable: String, arguments: [String]) {
        self.executable = executable
        self.arguments = arguments
    }
}

public enum ClaudeLauncherError: Error, LocalizedError, Sendable {
    case gatewayNotProtected
    case applicationNotFound(String)
    case launchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .gatewayNotProtected:
            return "请先进入 Claude 保护模式"
        case .applicationNotFound(let name):
            return "没有找到 \(name)"
        case .launchFailed(let message):
            return "启动失败：\(message)"
        }
    }
}

public struct ClaudeLaunchCommandBuilder: Sendable {
    public let gatewayPort: UInt16
    public let homeDirectory: String

    public init(
        gatewayPort: UInt16 = 17_891,
        homeDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) {
        self.gatewayPort = gatewayPort
        self.homeDirectory = homeDirectory
    }

    public var proxyURL: String {
        "http://127.0.0.1:\(gatewayPort)"
    }

    public func codeCommand(workingDirectory: String?) -> ClaudeLaunchCommand {
        var shellParts = [
            "export HTTP_PROXY=\(Self.shellQuote(proxyURL))",
            "export HTTPS_PROXY=\(Self.shellQuote(proxyURL))",
            "export ALL_PROXY=\(Self.shellQuote(proxyURL))",
        ]
        if let workingDirectory, !workingDirectory.isEmpty {
            shellParts.append("cd -- \(Self.shellQuote(workingDirectory))")
        }
        shellParts.append("exec claude")

        let command = shellParts.joined(separator: "; ")
        let script = "tell application \"Terminal\" to do script \(Self.appleScriptQuote(command))"
        return ClaudeLaunchCommand(
            executable: "/usr/bin/osascript",
            arguments: ["-e", script]
        )
    }

    public func desktopCommand(applicationPath: String) -> ClaudeLaunchCommand {
        ClaudeLaunchCommand(
            executable: "/usr/bin/open",
            arguments: [
                "-na", applicationPath,
                "--args",
                "--proxy-server=\(proxyURL)",
            ]
        )
    }

    public func browserCommand(applicationPath: String) -> ClaudeLaunchCommand {
        let profile = URL(fileURLWithPath: homeDirectory)
            .appendingPathComponent("Library/Application Support/ProxyControl/ClaudeChrome")
            .path
        return ClaudeLaunchCommand(
            executable: "/usr/bin/open",
            arguments: [
                "-na", applicationPath,
                "--args",
                "--user-data-dir=\(profile)",
                "--proxy-server=\(proxyURL)",
                "https://claude.ai/",
            ]
        )
    }

    public static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func appleScriptQuote(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
        return "\"\(escaped)\""
    }
}

public actor ClaudeLauncher {
    private let runner: any CommandRunning
    private let builder: ClaudeLaunchCommandBuilder
    private let fileManager: FileManager

    public init(
        runner: any CommandRunning = ShellCommandRunner(),
        gatewayPort: UInt16 = 17_891,
        homeDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path,
        fileManager: FileManager = .default
    ) {
        self.runner = runner
        self.builder = ClaudeLaunchCommandBuilder(
            gatewayPort: gatewayPort,
            homeDirectory: homeDirectory
        )
        self.fileManager = fileManager
    }

    public func launch(
        _ target: ClaudeLaunchTarget,
        allowed: Bool,
        workingDirectory: String? = nil
    ) async throws {
        guard allowed else { throw ClaudeLauncherError.gatewayNotProtected }

        let command: ClaudeLaunchCommand
        switch target {
        case .code:
            command = builder.codeCommand(workingDirectory: workingDirectory)
        case .desktop:
            guard let path = firstExistingPath([
                "/Applications/Claude.app",
                "\(builder.homeDirectory)/Applications/Claude.app",
            ]) else {
                throw ClaudeLauncherError.applicationNotFound("Claude.app")
            }
            command = builder.desktopCommand(applicationPath: path)
        case .browser:
            guard let path = firstExistingPath([
                "/Applications/Google Chrome.app",
                "/Applications/Google Chrome Beta.app",
                "\(builder.homeDirectory)/Applications/Google Chrome.app",
            ]) else {
                throw ClaudeLauncherError.applicationNotFound("Google Chrome")
            }
            command = builder.browserCommand(applicationPath: path)
        }

        do {
            let result = try await runner.run(
                executable: command.executable,
                arguments: command.arguments
            )
            guard result.status == 0 else {
                let message = result.standardError.trimmingCharacters(in: .whitespacesAndNewlines)
                throw ClaudeLauncherError.launchFailed(
                    message.isEmpty ? "命令退出码 \(result.status)" : message
                )
            }
        } catch let error as ClaudeLauncherError {
            throw error
        } catch {
            throw ClaudeLauncherError.launchFailed(error.localizedDescription)
        }
    }

    private func firstExistingPath(_ candidates: [String]) -> String? {
        candidates.first(where: fileManager.fileExists(atPath:))
    }
}
