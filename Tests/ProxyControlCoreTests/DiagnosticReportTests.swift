import Foundation
import Testing
@testable import ProxyControlCore

@Test func redactedDiagnosticContainsStateButNoCredentialFields() {
    let snapshot = CoordinatorSnapshot(
        environment: EnvironmentSnapshot(
            tunnel: TunnelSnapshot(
                astralRunning: true,
                astralTunnelRunning: true,
                gateway: "172.18.0.1",
                interfaceName: "utun6",
                selectedNode: "澳洲-住宅1"
            ),
            clash: ClashSnapshot(
                processRunning: true,
                listeningPorts: [7897],
                controllerAvailable: true,
                coreVersion: "v1.19.29",
                activeNode: "日本高速3",
                activeNodeDelayMilliseconds: 147
            ),
            physicalInterface: "en0"
        ),
        protection: ProtectionStatus(mode: .degraded)
    )

    let report = DiagnosticReport.redacted(
        snapshot: snapshot,
        generatedAt: Date(timeIntervalSince1970: 0)
    )

    #expect(report.contains("astralInterface=utun6"))
    #expect(report.contains("clashActiveDelayMs=147"))
    #expect(!report.lowercased().contains("secret="))
    #expect(!report.lowercased().contains("token="))
    #expect(!report.lowercased().contains("password="))
}
