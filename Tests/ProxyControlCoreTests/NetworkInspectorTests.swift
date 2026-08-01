import Testing
@testable import ProxyControlCore

@Test func parsesAstralRoute() {
    let output = """
       route to: 1.1.1.1
    destination: 1.1.1.1
        gateway: 172.18.0.1
      interface: utun6
    """

    let route = NetworkInspector.parseRouteOutput(output)

    #expect(route.gateway == "172.18.0.1")
    #expect(route.interfaceName == "utun6")
}

@Test func parsesSystemProxy() {
    let output = """
    <dictionary> {
      HTTPEnable : 1
      HTTPPort : 7897
      HTTPProxy : 127.0.0.1
      HTTPSEnable : 1
      HTTPSPort : 7897
      HTTPSProxy : 127.0.0.1
      SOCKSEnable : 0
    }
    """

    let proxy = NetworkInspector.parseSystemProxyOutput(output)

    #expect(proxy.httpEnabled)
    #expect(proxy.httpHost == "127.0.0.1")
    #expect(proxy.httpPort == 7897)
    #expect(proxy.pointsToKnownClashPort)
}

@Test func parsesPhysicalInterfaceFromScutilNetworkInfo() {
    let output = """
    IPv4 network interface information
         utun7 : flags : 0x5 (IPv4,DNS)
               address : 172.18.0.2
         en0 : flags : 0x5 (IPv4,DNS)
               address : 192.168.1.2
    Network interfaces: utun7 en0
    """

    #expect(NetworkInspector.parsePhysicalInterfaceFromNetworkInfo(output) == "en0")
}
