import Foundation

public struct ProxyConnectRequest: Equatable, Sendable {
    public var host: String
    public var port: UInt16
    public var remainingData: Data

    public init(host: String, port: UInt16, remainingData: Data = Data()) {
        self.host = host
        self.port = port
        self.remainingData = remainingData
    }
}

public enum ProxyRequestParseResult: Equatable, Sendable {
    case incomplete
    case connect(ProxyConnectRequest)
    case unsupported
    case malformed
}

public enum ProxyRequestParser {
    private static let headerTerminator = Data("\r\n\r\n".utf8)

    public static func parse(_ data: Data) -> ProxyRequestParseResult {
        guard let headerRange = data.range(of: headerTerminator) else {
            return data.count > 65_536 ? .malformed : .incomplete
        }

        let headerData = data[..<headerRange.upperBound]
        guard let header = String(data: headerData, encoding: .utf8) else {
            return .malformed
        }
        guard let firstLine = header.components(separatedBy: "\r\n").first else {
            return .malformed
        }

        let parts = firstLine.split(separator: " ")
        guard parts.count == 3 else { return .malformed }
        guard parts[0].uppercased() == "CONNECT" else { return .unsupported }

        guard let address = parseAuthority(String(parts[1])) else {
            return .malformed
        }

        let remaining = data[headerRange.upperBound...]
        return .connect(
            ProxyConnectRequest(
                host: address.host,
                port: address.port,
                remainingData: Data(remaining)
            )
        )
    }

    private static func parseAuthority(_ authority: String) -> (host: String, port: UInt16)? {
        if authority.hasPrefix("[") {
            guard let closingBracket = authority.firstIndex(of: "]") else { return nil }
            let host = String(authority[authority.index(after: authority.startIndex)..<closingBracket])
            let remainder = authority[authority.index(after: closingBracket)...]
            guard remainder.first == ":", let port = UInt16(remainder.dropFirst()) else { return nil }
            return (host, port)
        }

        guard let colon = authority.lastIndex(of: ":") else { return nil }
        let host = String(authority[..<colon])
        guard !host.isEmpty, let port = UInt16(authority[authority.index(after: colon)...]) else {
            return nil
        }
        return (host, port)
    }
}
