import Foundation

/// Minimal test runner: Command Line Tools ship neither XCTest nor the Swift Testing macros.
@MainActor
final class CheckRunner {
    private(set) var failures = 0
    private(set) var passes = 0
    private var suite = ""

    func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        let label = suite.isEmpty ? name : "\(suite): \(name)"
        if ok {
            passes += 1
            print("PASS \(label)")
        } else {
            failures += 1
            let d = detail()
            print("FAIL \(label)" + (d.isEmpty ? "" : " — \(d)"))
        }
    }

    func run(_ suite: String, _ body: () throws -> Void) {
        self.suite = suite
        do { try body() } catch { check("threw", false, "\(error)") }
        self.suite = ""
    }

    func runAsync(_ suite: String, _ body: () async throws -> Void) async {
        self.suite = suite
        do { try await body() } catch { check("threw", false, "\(error)") }
        self.suite = ""
    }
}
