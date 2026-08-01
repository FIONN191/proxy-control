import Testing
@testable import ProxyControlCore

@Test func parsesNetworkServiceForPhysicalInterface() {
    let output = """
    An asterisk (*) denotes that a network service is disabled.
    (1) Thunderbolt Bridge
    (Hardware Port: Thunderbolt Bridge, Device: bridge0)

    (2) Wi-Fi
    (Hardware Port: Wi-Fi, Device: en0)

    (3) *USB LAN
    (Hardware Port: USB 10/100/1000 LAN, Device: en5)
    """

    let services = SystemProxyCoordinator.parseServiceOrder(output)
    #expect(services["en0"] == "Wi-Fi")
    #expect(services["en5"] == "USB LAN")
}

@Test func parsesNetworkSetupProxySetting() {
    let output = """
    Enabled: Yes
    Server: 127.0.0.1
    Port: 7897
    Authenticated Proxy Enabled: 0
    """

    let setting = SystemProxyCoordinator.parseProxySetting(output)
    #expect(setting?.enabled == true)
    #expect(setting?.server == "127.0.0.1")
    #expect(setting?.port == 7897)
    #expect(setting?.authenticated == false)
}

@Test func clashProxyOwnershipRequiresAllThreeProxyKinds() {
    let clash = NetworkProxySetting(enabled: true, server: "127.0.0.1", port: 7897)
    let state = NetworkServiceProxyState(web: clash, secureWeb: clash, socks: clash)
    #expect(state.pointsToClash(port: 7897))

    var drifted = state
    drifted.socks.port = 10808
    #expect(!drifted.pointsToClash(port: 7897))
}
