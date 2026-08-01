import Foundation
import Testing
@testable import ProxyControlCore

@Test(.enabled(if: ProcessInfo.processInfo.environment["PROXYCONTROL_LIVE_GATEWAY"] == "1"))
func liveGatewayListensOnlyAfterExplicitStartAndStopsCleanly() async throws {
    let gateway = ClaudeGateway(port: 17_891)
    try await gateway.start(requiredInterfaceName: "en0")
    #expect(await gateway.running())

    do {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:17891/")!)
        request.timeoutInterval = 2
        let (_, response) = try await URLSession.shared.data(for: request)
        #expect((response as? HTTPURLResponse)?.statusCode == 405)
    } catch {
        await gateway.stop()
        throw error
    }

    await gateway.stop()
    #expect(!(await gateway.running()))
}
