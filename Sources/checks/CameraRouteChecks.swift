import Foundation
import DriftlineCore

@MainActor
func cameraRouteChecks(_ t: CheckRunner) {
    t.run("camera routes") {
        let r = Route(name: "fishing-spot", steps: [
            .key(.w, down: true, atMs: 0),
            .rightButton(down: true, atMs: 100),
            .mouseMove(dx: 35, dy: -4, atMs: 120),
            .rightButton(down: false, atMs: 400),
            .key(.w, down: false, atMs: 1200),
        ], durationMs: 1300)
        t.check("route with camera turns is valid", r.isValid)
        let back = try JSONDecoder().decode(Route.self, from: try JSONEncoder().encode(r))
        t.check("route with camera turns round-trips", back == r, "\(back)")

        let stuck = Route(name: "x", steps: [.rightButton(down: true, atMs: 0), .mouseMove(dx: 10, dy: 0, atMs: 10)], durationMs: 50)
        t.check("right button left down is invalid", !stuck.isValid)

        let huge = Route(name: "x", steps: [.mouseMove(dx: 5000, dy: 0, atMs: 0)], durationMs: 50)
        t.check("absurd mouse jump is invalid", !huge.isValid)

        let old = #"{"name":"fishing-spot","durationMs":900,"steps":[{"key":"w","down":true,"atMs":0},{"key":"w","down":false,"atMs":800}]}"#
        let decoded = try? JSONDecoder().decode(Route.self, from: Data(old.utf8))
        t.check("routes saved before camera support still load", decoded?.steps == [.key(.w, down: true, atMs: 0), .key(.w, down: false, atMs: 800)], "\(String(describing: decoded))")
    }
}
