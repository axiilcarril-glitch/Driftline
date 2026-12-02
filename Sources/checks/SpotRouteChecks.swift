import CoreGraphics
import Foundation
import DriftlineCore

/// Owner 2026-12-02 22:55: the walk back to the fishing spot (turns and jumps) is replaced by one
/// recorded route, the same for everyone, started after turning the camera to the "MOST ROLLED"
/// leaderboard near the spawn. Found by its text, so a biome's colours don't matter; the camera
/// search has a hard cap, so it never gets stuck.
@MainActor
func spotRouteChecks(_ t: CheckRunner) {
    t.run("route to the fishing spot") {
        // The owner's screenshot: the board stands on the right.
        let img = Fixtures.cgImage("spawn-most-rolled")
        let region = LeaderboardFinder.region
        let crop = img.cropping(to: CGRect(x: region.minX * Double(img.width), y: region.minY * Double(img.height),
                                           width: region.width * Double(img.width), height: region.height * Double(img.height)))!
        let boxes = try TextReader.read(crop).map { b in
            TextBox(text: b.text, rect: CGRect(x: region.minX + b.rect.minX * region.width, y: region.minY + b.rect.minY * region.height,
                                               width: b.rect.width * region.width, height: b.rect.height * region.height))
        }
        let x = LeaderboardFinder.find(boxes)
        t.check("MOST ROLLED found on the right", x.map { $0 > 0.75 && $0 < 0.92 } ?? false, "\(String(describing: x)) in \(boxes.map(\.text))")

        let other = try TextReader.read(Fixtures.cgImage("portal-left", folder: "sale"))
        t.check("not there: nothing found", LeaderboardFinder.find(other) == nil, "\(other.map(\.text))")

        func box(_ s: String, _ x: Double, _ y: Double = 0.3) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: y, width: 0.06, height: 0.03)) }
        t.check("misread title still found", LeaderboardFinder.find([box("MOST ROLLEO", 0.5)]) != nil)
        let split = LeaderboardFinder.find([box("MOST", 0.40), box("ROLLED", 0.48)]) ?? 0
        t.check("title read in two pieces: their middle", abs(split - 0.47) < 0.005, "\(split)")
        t.check("the Rolls column of the player list doesn't count", LeaderboardFinder.find([box("Rolls", 0.9, 0.05)]) == nil)
        t.check("a chat line about rolling doesn't count", LeaderboardFinder.find([box("I rolled most of the day", 0.2)]) == nil)

        // Aiming at the board: its own spot on screen, tighter than the portal's.
        var a = CameraAimer(target: LeaderboardFinder.target, tolerance: LeaderboardFinder.tolerance)
        if case .turn(let k, _) = a.next(portalX: 0.86) { t.check("board right of its spot: turn right", k == .right) } else { t.check("board right of its spot: turn right", false) }
        var b = CameraAimer(target: LeaderboardFinder.target, tolerance: LeaderboardFinder.tolerance)
        t.check("on its spot: done", b.next(portalX: LeaderboardFinder.target + 0.01) == .done(centred: true))
        var c = CameraAimer(target: LeaderboardFinder.target, tolerance: LeaderboardFinder.tolerance)
        var steps = 0, last = CameraAimer.Step.done(centred: true)
        func turning(_ s: CameraAimer.Step) -> Bool { if case .turn = s { true } else { false } }
        repeat { last = c.next(portalX: nil); steps += 1 } while turning(last) && steps < 500
        t.check("never seen: gives up the search by itself (never stuck)", last == .done(centred: false) && steps <= 40, "\(steps) steps")
        t.check("the portal keeps its own spot", CameraAimer.target == 0.25)

        // The route: saved with the settings, the owner's own first, else the built-in one.
        let r = FlargRoute(steps: [RouteStep(key: .w, down: true, atMs: 0), RouteStep(key: .w, down: false, atMs: 3000)], durationMs: 3000)
        var m = MerchantConfig()
        t.check("no route by default", m.spotRoute == nil)
        m.spotRoute = r
        let back = try JSONDecoder().decode(MerchantConfig.self, from: try JSONEncoder().encode(m))
        t.check("route saved with the settings", back.spotRoute == r)
        let old = try JSONDecoder().decode(MerchantConfig.self, from: Data(#"{"returnResets": 7}"#.utf8))
        t.check("older settings still load", old.spotRoute == nil && old.returnResets == 7)
        let shipped = FlargRoute(steps: [RouteStep(key: .d, down: true, atMs: 0), RouteStep(key: .d, down: false, atMs: 500)], durationMs: 500)
        t.check("own route first", back.effectiveSpotRoute(builtIn: shipped) == r)
        t.check("else the built-in one", MerchantConfig().effectiveSpotRoute(builtIn: shipped) == shipped)
        t.check("none at all: the old search walk", MerchantConfig().effectiveSpotRoute(builtIn: nil) == nil)

        // Missed at the end: short steps around, movement only (the Fishing panel doesn't depend on the camera).
        t.check("side steps after a miss", !SpotSearch.sideSteps.isEmpty && SpotSearch.sideSteps.allSatisfy { [.w, .a, .s, .d].contains($0.key) && $0.ms <= 600 })
    }
}

/// Owner 2026-12-02 23:05: the owner's route to the fishing spot ships with the app; everyone follows it.
@MainActor
func shippedSpotRouteChecks(_ t: CheckRunner) {
    t.run("the owner's fishing-spot route ships with the app") {
        guard let r = SpotRoute.builtIn else { t.check("a built-in route exists", false); return }
        t.check("movement keys only", r.steps.allSatisfy { RouteRecorder.allowed.contains($0.key) })
        let held = r.steps.reduce(into: [GameKey: Int]()) { $0[$1.key, default: 0] += $1.down ? 1 : -1 }
        t.check("every key pressed is released", held.values.allSatisfy { $0 == 0 })
        t.check("in time order, within its length", zip(r.steps, r.steps.dropFirst()).allSatisfy { $0.atMs <= $1.atMs }
                && (r.steps.last?.atMs ?? 0) <= r.durationMs)
        t.check("a new user (no own route) follows it", MerchantConfig().effectiveSpotRoute() == r)
    }
}
