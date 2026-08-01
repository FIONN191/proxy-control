import Foundation
import Testing
@testable import ProxyControlCore

@Test func parsesClashControllerConfigWithoutSecret() {
    let data = Data(#"{"mixed-port":7897,"interface-name":"en0","secret":"do-not-read"}"#.utf8)
    let config = ClashControllerClient.parseConfig(data)

    #expect(config?.mixedPort == 7897)
    #expect(config?.interfaceName == "en0")
}

@Test func parsesCurrentClashNodeAndExistingDelayHistory() {
    let data = Data(#"{"proxies":{"GLOBAL":{"type":"Selector","now":"日本高速3"},"日本高速3":{"type":"Mieru","history":[{"delay":135},{"delay":147}]}}}"#.utf8)
    let active = ClashControllerClient.parseActiveProxy(data)

    #expect(active?.name == "日本高速3")
    #expect(active?.delay == 147)
}

@Test func choosesLowestExistingDelayWithoutRunningAHealthCheck() {
    let data = Data(#"{"proxies":{"GLOBAL":{"type":"Selector","now":"自动选择","all":["日本1","新加坡1","自动选择"]},"自动选择":{"type":"URLTest","now":"日本1"},"日本1":{"type":"Mieru","alive":true,"history":[{"delay":147}]},"新加坡1":{"type":"Shadowsocks","alive":true,"history":[{"delay":92}]}}}"#.utf8)
    let summary = ClashControllerClient.parseProxySummary(data)

    #expect(summary?.activeGroup == "GLOBAL")
    #expect(summary?.activeNode == "日本1")
    #expect(summary?.activeDelay == 147)
    #expect(summary?.lowestNode == "新加坡1")
    #expect(summary?.lowestDelay == 92)
}

@Test func emptyClashInterfaceNameIsNotTreatedAsBound() {
    let data = Data(#"{"mixed-port":7897,"interface-name":""}"#.utf8)
    let config = ClashControllerClient.parseConfig(data)

    #expect(config?.interfaceName == nil)
}
