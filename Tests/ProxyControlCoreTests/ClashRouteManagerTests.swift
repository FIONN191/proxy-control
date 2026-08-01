import Foundation
import Testing
@testable import ProxyControlCore

@Test func clashInterfaceVerificationReadsTheExpectedRuntimeField() {
    // Live controller mutation stays behind the explicit “进入保护模式” action
    // and is never run by automated tests.
    let config = ClashControllerClient.parseConfig(
        Data(#"{"interface-name":"en0","mixed-port":7897}"#.utf8)
    )
    #expect(config?.interfaceName == "en0")
}
