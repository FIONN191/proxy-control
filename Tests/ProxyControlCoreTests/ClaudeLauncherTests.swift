import Testing
@testable import ProxyControlCore

@Test func codeLaunchCommandQuotesWorkingDirectoryAndInjectsProxy() {
    let builder = ClaudeLaunchCommandBuilder(gatewayPort: 17_891, homeDirectory: "/Users/test")
    let command = builder.codeCommand(workingDirectory: "/tmp/client's work")
    let script = command.arguments.joined(separator: " ")

    #expect(command.executable == "/usr/bin/osascript")
    #expect(script.contains("HTTP_PROXY"))
    #expect(script.contains("127.0.0.1:17891"))
    #expect(script.contains("client"))
    #expect(script.contains("exec claude"))
}

@Test func desktopLaunchAlwaysIncludesExplicitProxyArgument() {
    let builder = ClaudeLaunchCommandBuilder(gatewayPort: 17_891, homeDirectory: "/Users/test")
    let command = builder.desktopCommand(applicationPath: "/Applications/Claude.app")

    #expect(command.arguments.contains("--proxy-server=http://127.0.0.1:17891"))
    #expect(command.arguments.starts(with: ["-na", "/Applications/Claude.app", "--args"]))
}

@Test func browserLaunchUsesDedicatedProfileAndExplicitProxy() {
    let builder = ClaudeLaunchCommandBuilder(gatewayPort: 17_891, homeDirectory: "/Users/test")
    let command = builder.browserCommand(applicationPath: "/Applications/Google Chrome.app")

    #expect(command.arguments.contains("--user-data-dir=/Users/test/Library/Application Support/ProxyControl/ClaudeChrome"))
    #expect(command.arguments.contains("--proxy-server=http://127.0.0.1:17891"))
    #expect(command.arguments.contains("https://claude.ai/"))
}
