import Foundation
import Testing
@testable import ProxyControlCore

@Test func parsesConnectRequestAndRemainingTLSBytes() {
    var data = Data("CONNECT api.anthropic.com:443 HTTP/1.1\r\nHost: api.anthropic.com:443\r\n\r\n".utf8)
    data.append(contentsOf: [0x16, 0x03, 0x01])

    let result = ProxyRequestParser.parse(data)

    #expect(result == .connect(ProxyConnectRequest(
        host: "api.anthropic.com",
        port: 443,
        remainingData: Data([0x16, 0x03, 0x01])
    )))
}

@Test func parsesIPv6Authority() {
    let data = Data("CONNECT [2001:db8::1]:443 HTTP/1.1\r\n\r\n".utf8)

    let result = ProxyRequestParser.parse(data)

    #expect(result == .connect(ProxyConnectRequest(host: "2001:db8::1", port: 443)))
}

@Test func waitsForCompleteHeader() {
    let data = Data("CONNECT api.anthropic.com:443 HTTP/1.1\r\n".utf8)
    #expect(ProxyRequestParser.parse(data) == .incomplete)
}

@Test func rejectsPlainHTTPInAlpha() {
    let data = Data("GET http://example.com/ HTTP/1.1\r\nHost: example.com\r\n\r\n".utf8)
    #expect(ProxyRequestParser.parse(data) == .unsupported)
}
