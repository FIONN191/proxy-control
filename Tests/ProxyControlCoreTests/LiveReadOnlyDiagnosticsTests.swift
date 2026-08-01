import Foundation
import Testing
@testable import ProxyControlCore

@Test(.enabled(if: ProcessInfo.processInfo.environment["PROXYCONTROL_LIVE_READONLY"] == "1"))
func liveReadOnlyEnvironmentScan() async {
    let environment = await EnvironmentScanner().snapshot()
    let report = DiagnosticReport.redacted(
        snapshot: CoordinatorSnapshot(environment: environment)
    )
    print(report)

    #expect(environment.physicalInterface != nil)
}
