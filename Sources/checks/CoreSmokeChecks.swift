import Foundation
import DriftlineCore

@MainActor
func coreSmokeChecks(_ t: CheckRunner) {
    t.run("smoke") {
        t.check("version is semver", DriftlineCore.version.split(separator: ".").count == 3, DriftlineCore.version)
        if ProcessInfo.processInfo.environment["DRIFTLINE_SELFTEST_FAIL"] == "1" {
            t.check("runner reports failure", false)
        }
    }
}
