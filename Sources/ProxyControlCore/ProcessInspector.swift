import Foundation

public struct ProcessInspector: Sendable {
    private let runner: any CommandRunning
    private let protectedChromeMarker: String

    public init(
        runner: any CommandRunning,
        protectedChromeMarker: String = "ProxyControl/ClaudeChrome"
    ) {
        self.runner = runner
        self.protectedChromeMarker = protectedChromeMarker
    }

    public func claudeActivity() async -> ClaudeActivity {
        async let desktop = processMatches(["-x", "Claude"])
        async let code = processMatches(["-f", "(^|/)(claude|claude-code)([[:space:]]|$)"])
        async let chrome = processMatches(["-f", protectedChromeMarker])

        return await ClaudeActivity(
            desktopRunning: desktop,
            codeRunning: code,
            protectedChromeRunning: chrome
        )
    }

    public func conflictSnapshot() async -> ConflictSnapshot {
        async let v2ray = processMatches(["-f", "v2rayN|xray"])
        async let aurora = processMatches(["-f", "极光加速|mihomo.*3421"])
        return await ConflictSnapshot(v2rayNRunning: v2ray, auroraRunning: aurora)
    }

    public func astralApplicationRunning() async -> Bool {
        await processMatches(["-f", "/Applications/星云加速器\\.app/Contents/MacOS/星云加速器"])
    }

    public func astralTunnelRunning() async -> Bool {
        await processMatches(["-f", "(^|/)astral-tun([[:space:]]|$)"])
    }

    public func clashRunning() async -> Bool {
        await processMatches(["-f", "clash-verge|verge-mihomo"])
    }

    private func processMatches(_ arguments: [String]) async -> Bool {
        guard let result = try? await runner.run(executable: "/usr/bin/pgrep", arguments: arguments) else {
            return false
        }
        return result.status == 0
    }
}
