import CoreGraphics
import Foundation
import DriftlineCore

/// What one look at the Roblox window found.
struct ScreenLook: @unchecked Sendable {
    var screen: FishingScreen
    var reel: ReelReading?
    var boxes: [TextBox]
    var crop: CGImage
    var texts: [String] { boxes.map(\.text) }
}

/// Runs the macro: supervisor first, then fishing in place (plus merchants between fishing steps).
@MainActor
final class FishingRunner {
    static let shared = FishingRunner()

    /// Part of the Roblox window where the fishing panel appears (normalized to the window).
    static let panelRegion = CGRect(x: 0.2, y: 0.38, width: 0.6, height: 0.57)
    /// Where to read text: taller, because result windows ("Fish Caught", "Fishing Failed") sit higher.
    static let textRegion = CGRect(x: 0.15, y: 0.15, width: 0.7, height: 0.8)
    /// The game's reel timer is ~6 s; never keep "reeling" longer than this.
    static let maxReelSeconds = 12.0
    /// Where to click for "Ready!" and while reeling: middle of the panel area.
    static let reelClickPoint = CGPoint(x: 0.5, y: 0.6)

    /// Fishes in place. The owner walks to the fishing spot; Driftline never resets or walks, and
    /// stops with an alert if the fishing panel is lost (spawn points vary, so walking blind is unsafe).
    func run(model: AppModel) async {
        RunLog.begin()
        defer { RunLog.log("run ended: \(model.statusMessage)"); RunLog.end() }
        let policy = SupervisorPolicy(userInputPauseSeconds: model.config.userInputPauseSeconds, watchdogSeconds: 150)
        var fishing = FishingLoop(bitePoint: Self.reelClickPoint)
        var lastProgress = Date()
        var lastScreen: FishingScreen?
        var previousScreen: FishingScreen?
        let started = Date()
        let merchants = MerchantRunner()
        var potions = PotionTrigger()
        var items = BiomeItemTimer()
        var captures = IntervalTimer(), auraLock = IntervalTimer(), crafts = IntervalTimer()
        var equipPending = false, lastRareRoll = Date.distantPast
        var castWatch = CastWatch()
        var auraFeed = IntervalTimer()
        var lostPanel = 0
        var lastSweep = Date()
        var peekGate = CatchPeekGate()
        guard model.config.fishingEnabled else {
            // Fishing off: reset to the spawn, then do everything else from there (owner 2026-12-03).
            do {
                try await bringRobloxToFront()
                RunLog.log("start: fishing off, reset to the spawn")
                model.phase = "Going back to the spawn"
                try await merchants.respawn()
            } catch {
                RunLog.log("start: reset failed: \(error)")
            }
            await merchantsOnly(model: model, policy: policy, merchants: merchants)
            return
        }

        do {
            // Must start at the spot: the Fishing panel has to be on screen.
            try await Task.sleep(for: .milliseconds(600))   // let Roblox come to the front
            let first = try await observe(withText: true)
            RunLog.log("start screen: \(first.screen)  text: \(first.texts.prefix(8).joined(separator: " | "))")
            // Fish button already showing: fish right there, unless the player turned that off
            // (owner 2026-12-03). With a route, Start works from anywhere (owner 2026-12-02 22:55).
            let choice = StartChoice.decide(fishing: true, atSpot: first.screen.isAtFishingSpot,
                                            fishHereIfThere: model.config.fishHereIfThere,
                                            hasRoute: model.config.merchants.effectiveSpotRoute() != nil)
            RunLog.log("start: \(choice)")
            if choice == .needSpot {
                throw LostFishing("Not at the fishing spot, and no route to walk there")
            }
            if choice == .walkToSpot {
                try await bringRobloxToFront()
                let isAtSpot: () async throws -> Bool = { [unowned self] in try await self.observe(withText: true).screen.isFishingPanel }
                guard try await merchants.returnToFishing(model: model, isAtSpot: isAtSpot) else {
                    throw LostFishing("Couldn't reach the fishing spot with the route")
                }
                // The walk there counts as progress: a long one (owner 2026-12-03 01:13, 2.5 min of board
                // searches) ended the run the moment it arrived, "Nothing changed on screen for 2.5 minutes".
                lastProgress = Date()
            }
            try await merchants.prepareChat()

            while model.running {
                try Task.checkCancellation()

                // 1. The supervisor always decides first.
                let decision = policy.decide(SupervisorInput(
                    robloxRunning: RobloxWindow.runningApp() != nil,
                    robloxFrontmost: RobloxWindow.isFrontmost(),
                    secondsSinceUserInput: UserActivity.secondsSinceUserInput(),
                    secondsSinceProgress: Date().timeIntervalSince(lastProgress)))
                if decision != .proceed { RunLog.log("supervisor: \(decision)") }
                switch decision {
                case .stop(let reason):
                    model.stop(reason: reason); return
                case .pauseForUser:
                    InputPoster.shared.releaseAll()
                    model.phase = "Paused: you clicked or typed (resumes after \(Int(policy.userInputPauseSeconds)) s without input)"
                    try await Task.sleep(for: .seconds(1)); continue
                case .refocusRoblox:
                    model.phase = "Bringing Roblox back to the front"
                    RobloxWindow.activate()
                    try await Task.sleep(for: .milliseconds(700)); continue
                case .recover:
                    throw LostFishing("Fishing was stuck: nothing changed on screen for 2.5 minutes")
                case .proceed:
                    break
                }

                // 2. Look.
                let obs = try await observe(withText: true)
                // A rare roll's cutscene ("1 in N" at least the lock rarity): the aura got equipped (owner 2026-12-02).
                // One cutscene stays on screen a few seconds: one handling per minute at most.
                if !equipPending, Date().timeIntervalSince(lastRareRoll) > 60,
                   let n = AuraRollWatch.rareRoll(obs.texts, threshold: model.config.extras.effectiveAuraLockFrom) {
                    equipPending = true; lastRareRoll = Date()
                    RunLog.log("rare roll seen: 1 in \(n), will lock and unequip it")
                }
                if obs.screen != lastScreen {
                    lastScreen = obs.screen; lastProgress = Date()
                    RunLog.log("screen: \(obs.screen)  reel: \(obs.reel.map { String(format: "marker %.2f zone %.2f-%.2f", $0.marker, $0.zoneStart, $0.zoneEnd) } ?? "none")  text: \(obs.texts.prefix(8).joined(separator: " | "))")
                }
                model.lastScreen = describe(obs.screen)
                if case .waiting = obs.screen { castWatch.progressed() }   // the line went out
                // Once a minute, when the Fishing panel isn't showing, look for a window that shouldn't be
                // open in this step (a "Fishing Failed" left open, Collection, a dialog) and close it (owner 2026-12-03).
                if obs.screen == .unknown, Date().timeIntervalSince(lastSweep) > 60 {
                    lastSweep = Date()
                    try await merchants.clearLeftovers()
                }

                // Inventory full: casting does nothing and the game's "Cannot Fish" box shows in the
                // bottom-right corner, outside the text area read above. So when the Fish button is
                // still there after a cast, read the whole window (owner 13:49: the warning was missed).
                var full = FishingScreenClassifier.isInventoryFull(texts: obs.boxes)
                if !full, case .castPrompt = obs.screen, case .castPrompt? = previousScreen {
                    full = FishingScreenClassifier.isInventoryFull(texts: try await merchants.readText(in: CGRect(x: 0, y: 0, width: 1, height: 1)))
                }
                previousScreen = obs.screen
                if full {
                    RunLog.log("inventory full (Cannot Fish)")
                    let sale = model.config.fishSale.autoSell ? try await SaleRunner(merchants: merchants).sell(model: model) : nil
                    if let sale {
                        RunLog.log("sale: \(sale.summary)")
                        model.biomeAlerts.notify(.merchant(name: "Captain Flarg: \(sale.summary)"), model: model)
                    }
                    if case .keepGoingWithoutFishing(let why) = FullInventory.next(autoSell: model.config.fishSale.autoSell, sale: sale) {
                        // Owner 2026-12-03: don't stop the whole macro, keep doing everything else.
                        RunLog.log("\(why): fishing stops, everything else keeps going")
                        model.biomeAlerts.notify(.merchant(name: "\(why). Fishing stopped; merchants, potions and the rest keep going"), model: model)
                        try await merchants.clearLeftovers()
                        await merchantsOnly(model: model, policy: policy, merchants: merchants,
                                            reason: "\(why), so fishing stopped")
                        return
                    }
                    let back = try await merchants.returnToFishing(model: model) { [unowned self] in
                        try await self.observe(withText: true).screen.isFishingPanel
                    }
                    guard back else { throw LostFishing("Couldn't find the fishing spot again after selling") }
                    fishing = FishingLoop(bitePoint: Self.reelClickPoint)
                    lastProgress = Date()
                    continue
                }

                // Biome potions (owner, 2026-12-01): a chosen biome starts → leave fishing, pop the potions,
                // wait here until it ends, then fish again on the same spot. Before merchants.
                let calm: Bool = { switch obs.screen { case .waiting, .castPrompt: true; default: false } }()
                if calm, potions.shouldPop(biome: model.currentBiome, config: model.config.potions) {
                    guard try await biomePotions(model: model, merchants: merchants) else {
                        throw LostFishing("Couldn't fish again after the potions")
                    }
                    fishing = FishingLoop(bitePoint: Self.reelClickPoint)
                    lastProgress = Date()
                    continue
                }

                // Biome items (owner, 2026-12-01): every X minutes, only outside the chosen biomes.
                let nowS = Int(Date().timeIntervalSince(started))
                if calm, case let due = items.due(nowS: nowS, biome: model.currentBiome, config: model.config.potions), !due.isEmpty {
                    items.used(due, nowS: nowS)
                    guard try await biomeItems(due, model: model, merchants: merchants) else {
                        throw LostFishing("Couldn't fish again after using the biome items")
                    }
                    fishing = FishingLoop(bitePoint: Self.reelClickPoint)
                    lastProgress = Date()
                    continue
                }

                // Auto-rejoin, Discord captures, aura auto-lock (owner, 2026-12-02): at a calm moment.
                if calm, try await extras(model: model, merchants: merchants, nowS: nowS, fishingOn: true,
                                          captures: &captures, auraLock: &auraLock, crafts: &crafts, equipPending: &equipPending) {
                    guard model.running else { return }
                    fishing = FishingLoop(bitePoint: Self.reelClickPoint)
                    lastProgress = Date()
                    continue
                }

                // Merchants: read the chat once each time the Fish button comes back, between two minigames
                // (owner 2026-12-02 13:05: every 20 s while waiting for a bite missed some).
                let atFish: Bool = { if case .castPrompt = obs.screen { !full } else { false } }()
                // One chat opening for merchants and new auras, then the chat is closed again: open, it
                // covers Collection's [Exit] (owner 2026-12-03).
                let check = ChatCheck(merchants: peekGate.shouldPeek(atFishButton: atFish) && model.config.merchants.alerts && merchants.peekAllowed(),
                                      auras: atFish && auraFeedDue(model: model, nowS: nowS, timer: &auraFeed))
                let seen = try await merchants.chatCheck(check)
                for a in seen.auras { model.biomeAlerts.notify(.aura(a), model: model) }
                if check.auras { lastProgress = Date() }
                if let m = seen.merchant {
                    model.lastMerchant = m.rawValue
                    model.biomeAlerts.notify(.merchant(name: m.rawValue), model: model)
                    if model.config.merchants.goToMerchants, model.config.merchants.shouldVisit(m) {
                        model.phase = "Leaving fishing to visit \(m.rawValue)"
                        try await merchants.leaveFishing { [unowned self] in try await self.observe(withText: true) }
                        model.phase = "Visiting \(m.rawValue)"
                        let isAtSpot: () async throws -> Bool = { [unowned self] in try await self.observe(withText: true).screen.isFishingPanel }
                        var back = true
                        switch try await merchants.visit(m, model: model) {
                        case .done(let summary):
                            RunLog.log("visit: \(summary)")
                            model.biomeAlerts.notify(.merchant(name: "\(m.rawValue): \(summary)"), model: model)
                            try await merchants.clearLeftovers()
                            back = try await merchants.returnToFishing(model: model, isAtSpot: isAtSpot)
                            try await merchants.clearLeftovers()
                        case .noMerchant:
                            // Nobody there: we haven't moved, so just fish again (walk back only if needed).
                            RunLog.log("visit: no merchant there, back to fishing")
                            try await merchants.clearLeftovers()     // the inventory may still be open
                            if try await !isAtSpot() { back = try await merchants.returnToFishing(model: model, isAtSpot: isAtSpot) }
                        }
                        guard back else { throw LostFishing("Couldn't find the fishing spot again after the merchant") }
                        fishing = FishingLoop(bitePoint: Self.reelClickPoint)
                        lastProgress = Date()
                        continue
                    }
                }


                // 3. Act.
                let now = Int(Date().timeIntervalSince(started) * 1000)
                let cmd = fishing.next(obs.screen, nowMs: now, closeButton: FishingScreenClassifier.closeButton(texts: obs.boxes))
                if cmd != .wait(300) { RunLog.log("fishing: \(cmd)") }
                switch cmd {
                case .click(let p):
                    switch obs.screen {
                    case .result, .failed: model.phase = "Closing the result window"
                    default: model.phase = "Casting / hooking"
                    }
                    try await InputPoster.shared.click(atNormalized: p)
                    // Fish clicked three times in a row and the line never went out: a window left open
                    // (Mari's dialog, the inventory) is in the way. Close it (owner 2026-12-02 10:14).
                    if case .castPrompt = obs.screen, !full {
                        if castWatch.cast() {
                            RunLog.log("fishing: Fish clicked 3 times without casting, looking for a window in the way")
                            try await Task.sleep(for: .milliseconds(1500))
                            try await merchants.clearLeftovers()
                        }
                    } else {
                        castWatch.progressed()
                    }
                    if case .bite = obs.screen {
                        // The reel bar appears right after hooking: follow it immediately (no OCR delay).
                        model.phase = "Reeling"
                        if try await reel(model: model) { lastProgress = Date() }
                    } else {
                        try await Task.sleep(for: .milliseconds(300))
                    }
                case .startReeling:
                    model.phase = "Reeling"
                    if try await reel(model: model) { lastProgress = Date() }
                case .wait(let ms):
                    if case .waiting = obs.screen { model.phase = "Waiting for a bite" }
                    try await Task.sleep(for: .milliseconds(ms))
                case .caught(let item):
                    lostPanel = 0
                    model.catches += 1
                    model.lastCatch = item
                    model.phase = "Caught \(item)"
                    lastProgress = Date()
                    try await Task.sleep(for: .milliseconds(800))
                case .needNavigation:
                    // Walk back instead of stopping (owner 2026-12-02 11:27): at most 3 times between two catches.
                    lostPanel += 1
                    guard lostPanel <= 3 else {
                        throw LostFishing("Lost the fishing panel 3 times without a catch")
                    }
                    RunLog.log("fishing: lost the Fishing panel, walking back (\(lostPanel)/3)")
                    model.phase = "Lost the fishing spot: walking back"
                    let back = try await merchants.returnToFishing(model: model) { [unowned self] in
                        try await self.observe(withText: true).screen.isFishingPanel
                    }
                    guard back else { throw LostFishing("Lost the fishing panel and couldn't find the spot again") }
                    fishing = FishingLoop(bitePoint: Self.reelClickPoint)
                    lastProgress = Date()
                case .recover(let why):
                    throw LostFishing(why)
                }
            }
        } catch let lost as LostFishing {
            // Something fishing needs wasn't found: fishing stops, everything else keeps going (owner 2026-12-04).
            InputPoster.shared.releaseAll()
            guard model.running else { return }
            RunLog.log("\(lost.why): fishing stops, everything else keeps going")
            model.biomeAlerts.notify(.merchant(name: lost.notice), model: model)
            try? await merchants.clearLeftovers()
            await merchantsOnly(model: model, policy: policy, merchants: merchants, reason: "\(lost.why), so fishing stopped")
        } catch {
            InputPoster.shared.releaseAll()
            RunLog.log("error: \(error)")
            if model.running, !(error is CancellationError) { model.stop(reason: "Stopped: \(error)") }
        }
    }

    // MARK: Biome potions

    /// Exit fishing, pop, wait for the biome to end, then fish again here (owner: no need to change spot).
    private func biomePotions(model: AppModel, merchants: MerchantRunner) async throws -> Bool {
        let biome = model.currentBiome ?? "?"
        RunLog.log("potions: \(biome) started")
        model.phase = "\(biome): leaving fishing to pop potions"
        try await merchants.leaveFishing { [unowned self] in try await self.observe(withText: true) }
        model.phase = "\(biome): popping potions"
        let summary = try await PotionRunner(merchants: merchants).pop(model: model)
        RunLog.log("potions: \(summary)")
        model.biomeAlerts.notify(.merchant(name: "Potions (\(biome)): \(summary)"), model: model)
        let waitStart = Date()
        // Capped: if the Roblox log stops updating, don't wait forever (review 2026-12-01).
        while model.running, PotionTrigger().isActive(biome: model.currentBiome, config: model.config.potions),
              Date().timeIntervalSince(waitStart) < 30 * 60 {
            model.phase = "\(biome): \(summary). Fishing again when it ends"
            try await Task.sleep(for: .seconds(2))
        }
        guard model.running else { return true }
        RunLog.log("potions: \(biome) ended (now \(model.currentBiome ?? "?")), fishing again")
        let isAtSpot: () async throws -> Bool = { [unowned self] in try await self.observe(withText: true).screen.isFishingPanel }
        if try await isAtSpot() { return true }
        // Same spot: the panel usually comes back with the interact key.
        try await InputPoster.shared.press(.e, holdMs: 80)
        try await Task.sleep(for: .milliseconds(1200))
        if try await isAtSpot() { return true }
        return try await merchants.returnToFishing(model: model, isAtSpot: isAtSpot)
    }

    /// Exit fishing, use the due biome items once each, then fish again here.
    /// Does the extras that are due. True when something was done (fishing must restart).
    /// Stops the run if it couldn't rejoin; throws LostFishing if it couldn't get back to the spot.
    private func extras(model: AppModel, merchants: MerchantRunner, nowS: Int, fishingOn: Bool,
                        captures: inout IntervalTimer, auraLock: inout IntervalTimer, crafts: inout IntervalTimer, equipPending: inout Bool) async throws -> Bool {
        let x = model.config.extras
        let runner = ExtrasRunner(merchants: merchants)
        let isAtSpot: () async throws -> Bool = { [unowned self] in try await self.observe(withText: true).screen.isFishingPanel }
        if x.rejoinEnabled, RejoinSchedule(lastDay: x.rejoinLastDay).due(now: Date(), minuteUTC: x.rejoinMinuteUTC) {
            // Saved in the settings: an app restart within the hour doesn't rejoin twice (review 2026-12-02).
            model.config.extras.rejoinLastDay = RejoinSchedule.day(Date())
            // A link that isn't a Roblox server link: say so once, keep fishing (no nightly stop).
            guard RejoinLink.appURL(x.rejoinLink) != nil else {
                RunLog.log("rejoin: skipped, the private server link isn't a Roblox server link")
                model.biomeAlerts.notify(.merchant(name: "Rejoin skipped: the private server link isn't valid (Extras tab)"), model: model)
                return false
            }
            model.phase = "Rejoining the private server (new day)"
            guard try await runner.rejoin(model: model) else {
                model.stop(reason: "Couldn't rejoin the private server"); return true
            }
            model.biomeAlerts.notify(.merchant(name: "Rejoined the private server"), model: model)
            try await Task.sleep(for: .seconds(3))
            if fishingOn, !(try await merchants.returnToFishing(model: model, isAtSpot: isAtSpot)) {
                throw LostFishing("Couldn't find the fishing spot again after rejoining")
            }
            return true
        }
        // Crafting at Jake's (owner 2026-12-15): first check right after Start, then every hour.
        if model.config.crafting.active, crafts.due(nowS: nowS, everyMinutes: model.config.crafting.everyMinutes) {
            crafts.done(nowS: nowS)
            // Don't leave the spot for nothing; the Crafting tab says the route is missing.
            guard model.config.crafting.effectiveRoute() != nil else { RunLog.log("craft: no route to Jake yet, not checked"); return false }
            if fishingOn { try await merchants.leaveFishing { [unowned self] in try await self.observe(withText: true) } }
            model.phase = "Checking the crafts at Jake's"
            try await CraftRunner(merchants: merchants).check(model: model)
            guard model.running, fishingOn else { return true }
            if !(try await merchants.returnToFishing(model: model, isAtSpot: isAtSpot)) {
                throw LostFishing("Couldn't find the fishing spot again after Jake")
            }
            return true
        }
        let wantCapture = captures.due(nowS: nowS, everyMinutes: x.captureMinutes)
            && model.config.webhooks.contains { $0.enabled && $0.screenshots }
        let wantLock = auraLock.due(nowS: nowS, everyMinutes: x.effectiveAuraLockFrom > 0 ? AuraLocker.everyMinutes : 0)
        let wantEquip = equipPending && x.effectiveAuraLockFrom > 0
        guard wantCapture || wantLock || wantEquip else { return false }
        if fishingOn { try await merchants.leaveFishing { [unowned self] in try await self.observe(withText: true) } }
        if wantLock {
            auraLock.done(nowS: nowS)
            model.phase = "Locking rare auras"
            let s = try await runner.lockAuras(model: model)
            RunLog.log("aura lock: \(s)")
        }
        // After a cutscene, and on every lock pass (an aura kept by the game's filter may be equipped too).
        if wantEquip || wantLock {
            equipPending = false
            model.phase = "Locking and unequipping the new aura"
            let s = try await runner.handleEquippedAura(model: model)
            RunLog.log("equipped aura: \(s)")
        }
        if wantCapture {
            captures.done(nowS: nowS)
            model.phase = "Sending a capture to Discord"
            let s = try await runner.capture(model: model)
            RunLog.log("capture: \(s)")
        }
        guard model.running, fishingOn else { return true }
        try await merchants.closeInventory()
        try await Task.sleep(for: .seconds(1))
        if try await isAtSpot() { return true }
        try await InputPoster.shared.press(.e, holdMs: 80)
        try await Task.sleep(for: .milliseconds(1200))
        if try await isAtSpot() { return true }
        if !(try await merchants.returnToFishing(model: model, isAtSpot: isAtSpot)) {
            throw LostFishing("Couldn't fish again after the captures / aura lock")
        }
        return true
    }

    private func biomeItems(_ due: [String], model: AppModel, merchants: MerchantRunner) async throws -> Bool {
        RunLog.log("biome items: using \(due)")
        model.phase = "Leaving fishing to use \(due.joined(separator: ", "))"
        try await merchants.leaveFishing { [unowned self] in try await self.observe(withText: true) }
        model.phase = "Using \(due.joined(separator: ", "))"
        let summary = try await PotionRunner(merchants: merchants).pop(model: model, plan: due.map { ($0, 1) })
        RunLog.log("biome items: \(summary)")
        model.biomeAlerts.notify(.merchant(name: "Biome items: \(summary)"), model: model)
        guard model.running else { return true }
        try await merchants.closeInventory()       // never left open (owner 23:31)
        try await Task.sleep(for: .seconds(2))
        let isAtSpot: () async throws -> Bool = { [unowned self] in try await self.observe(withText: true).screen.isFishingPanel }
        if try await isAtSpot() { return true }
        try await InputPoster.shared.press(.e, holdMs: 80)
        try await Task.sleep(for: .milliseconds(1200))
        if try await isAtSpot() { return true }
        return try await merchants.returnToFishing(model: model, isAtSpot: isAtSpot)
    }

    // MARK: Fishing off

    /// Fishing turned off (owner, 2026-12-01): watch the chat for merchants and visit them; stay put after.
    /// Also used once the inventory is full and the fish couldn't be sold (owner 2026-12-03).
    /// Roblox may be on another Space: wait for it to come to the front before any key
    /// (owner 2026-12-03 01:50: "Roblox not frontmost" ended the run at once).
    private func bringRobloxToFront() async throws {
        for _ in 0..<20 where !RobloxWindow.isFrontmost() {
            RobloxWindow.activate()
            try await Task.sleep(for: .milliseconds(500))
        }
        RunLog.log("start: Roblox \(RobloxWindow.isFrontmost() ? "in front" : "still not in front")")
    }

    private func merchantsOnly(model: AppModel, policy: SupervisorPolicy, merchants: MerchantRunner,
                               reason: String = "fishing off") async {
        RunLog.log("\(reason): watching the chat for merchants only")
        var potions = PotionTrigger()
        var items = BiomeItemTimer()
        var captures = IntervalTimer(), auraLock = IntervalTimer(), crafts = IntervalTimer()
        // Fishing stopped during this run: the crafts were checked already, next time in an hour.
        if reason != "fishing off" { crafts.done(nowS: 0) }
        var equipPending = false
        let started = Date()
        var auraFeed = IntervalTimer()
        var lastSweep = Date()
        do {
            try await Task.sleep(for: .milliseconds(600))   // let Roblox come to the front
            try await merchants.prepareChat()
            while model.running {
                try Task.checkCancellation()
                let decision = policy.decide(SupervisorInput(
                    robloxRunning: RobloxWindow.runningApp() != nil,
                    robloxFrontmost: RobloxWindow.isFrontmost(),
                    secondsSinceUserInput: UserActivity.secondsSinceUserInput(),
                    secondsSinceProgress: 0))
                switch decision {
                case .stop(let reason): model.stop(reason: reason); return
                case .pauseForUser:
                    model.phase = "Paused: you clicked or typed"
                    try await Task.sleep(for: .seconds(1)); continue
                case .refocusRoblox:
                    RobloxWindow.activate()
                    try await Task.sleep(for: .milliseconds(700)); continue
                case .recover, .proceed: break
                }
                if potions.shouldPop(biome: model.currentBiome, config: model.config.potions) {
                    model.phase = "\(model.currentBiome ?? "?"): popping potions"
                    let summary = try await PotionRunner(merchants: merchants).pop(model: model)
                    RunLog.log("potions: \(summary)")
                    model.biomeAlerts.notify(.merchant(name: "Potions (\(model.currentBiome ?? "?")): \(summary)"), model: model)
                }
                let nowS = Int(Date().timeIntervalSince(started))
                if case let due = items.due(nowS: nowS, biome: model.currentBiome, config: model.config.potions), !due.isEmpty {
                    items.used(due, nowS: nowS)
                    model.phase = "Using \(due.joined(separator: ", "))"
                    let summary = try await PotionRunner(merchants: merchants).pop(model: model, plan: due.map { ($0, 1) })
                    RunLog.log("biome items: \(summary)")
                    model.biomeAlerts.notify(.merchant(name: "Biome items: \(summary)"), model: model)
                }
                _ = try await extras(model: model, merchants: merchants, nowS: nowS, fishingOn: false,
                                     captures: &captures, auraLock: &auraLock, crafts: &crafts, equipPending: &equipPending)
                guard model.running else { return }
                model.phase = "Watching the chat for merchants (\(reason))"
                let check = ChatCheck(merchants: merchants.peekDue(), auras: auraFeedDue(model: model, nowS: nowS, timer: &auraFeed))
                let seen = try await merchants.chatCheck(check)
                for a in seen.auras { model.biomeAlerts.notify(.aura(a), model: model) }
                if let m = seen.merchant {
                    model.lastMerchant = m.rawValue
                    model.biomeAlerts.notify(.merchant(name: m.rawValue), model: model)
                    if model.config.merchants.goToMerchants, model.config.merchants.shouldVisit(m) {
                        model.phase = "Visiting \(m.rawValue)"
                        if case .done(let summary) = try await merchants.visit(m, model: model) {
                            RunLog.log("visit: \(summary)")
                            model.biomeAlerts.notify(.merchant(name: "\(m.rawValue): \(summary)"), model: model)
                            try await merchants.clearLeftovers()
                        } else {
                            RunLog.log("visit: no merchant there")
                            try await merchants.clearLeftovers()     // the inventory may still be open
                        }
                    }
                }
                // Nothing walks or resets here, so a window left open (Mari's dialog, the inventory)
                // would block the chat for good: look for one every 30 s (owner 2026-12-03).
                if Date().timeIntervalSince(lastSweep) > 30 {
                    lastSweep = Date()
                    try await merchants.clearLeftovers()
                }
                try await Task.sleep(for: .seconds(1))
            }
        } catch {
            InputPoster.shared.releaseAll()
            RunLog.log("error: \(error)")
            if model.running, !(error is CancellationError) { model.stop(reason: "Stopped: \(error)") }
        }
    }

    // MARK: Aura feed

    /// True when the aura look is due (and marks it done). Only with a webhook that has Auras ticked.
    private func auraFeedDue(model: AppModel, nowS: Int, timer: inout IntervalTimer) -> Bool {
        guard timer.due(nowS: nowS, everyMinutes: model.config.extras.auraFeedMinutes),
              model.config.webhooks.contains(where: { $0.enabled && $0.auras }) else { return false }
        timer.done(nowS: nowS)
        return true
    }

    // MARK: Looking

    func observe(withText: Bool) async throws -> ScreenLook {
        let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
        let region = Self.panelRegion, textRegion = Self.textRegion
        return try await Task.detached(priority: .userInitiated) {
            func cut(_ r: CGRect) -> CGImage {
                image.cropping(to: CGRect(x: r.minX * Double(image.width), y: r.minY * Double(image.height),
                                          width: r.width * Double(image.width), height: r.height * Double(image.height))) ?? image
            }
            let crop = cut(region)
            let reel = ReelBarDetector.read(RGBAImage(cgImage: crop))
            var boxes: [TextBox] = []
            if withText {
                let tr = textRegion
                boxes = try TextReader.read(cut(tr)).map { b in
                    // Back to window coordinates so clicks land in the right place.
                    TextBox(text: b.text, rect: CGRect(x: tr.minX + b.rect.minX * tr.width,
                                                       y: tr.minY + b.rect.minY * tr.height,
                                                       width: b.rect.width * tr.width, height: b.rect.height * tr.height))
                }
            }
            return ScreenLook(screen: FishingScreenClassifier.classify(texts: boxes, reel: reel), reel: reel, boxes: boxes, crop: crop)
        }.value
    }

    private func describe(_ s: FishingScreen) -> String {
        switch s {
        case .castPrompt: "Fishing panel (Fish button)"
        case .waiting: "Waiting for a bite"
        case .bite: "Bite! (Ready)"
        case .reeling: "Reel minigame"
        case .result(let item): "Result: \(item)"
        case .failed: "Fishing failed (closing it)"
        case .unknown: "Not a fishing screen"
        }
    }

    // MARK: Diagnostics

    private var debugFramesSaved = 0
    private var lastDebugFrame = Date.distantPast

    /// When the reel bar can't be read, keep a few images of exactly what Driftline saw (in the
    /// logs folder) so detection can be tuned on the real screen. At most 8 per app launch.
    private func saveDebugFrame(_ image: CGImage) {
        guard debugFramesSaved < 8, Date().timeIntervalSince(lastDebugFrame) > 0.7 else { return }
        debugFramesSaved += 1; lastDebugFrame = Date()
        let stamp = { let f = DateFormatter(); f.dateFormat = "HH-mm-ss-SSS"; return f.string(from: Date()) }()
        let url = RunLog.directory.appendingPathComponent("reel-unreadable-\(stamp).png")
        try? CaptureSession.writePNG(image, to: url)
        RunLog.log("reel bar not found — saved \(url.lastPathComponent)")
    }

    private func saveFrozenFrame(_ image: CGImage, reading r: ReelReading) {
        let stamp = { let f = DateFormatter(); f.dateFormat = "HH-mm-ss"; return f.string(from: Date()) }()
        let name = String(format: "reel-unreadable-%@-frozen-line%.3f-box%.2f-%.2f.png", stamp, r.marker, r.zoneStart, r.zoneEnd)
        try? CaptureSession.writePNG(image, to: RunLog.directory.appendingPathComponent(name))
        RunLog.log("reel: line reading frozen without clicks — saved \(name)")
    }

    /// One readable frame per minigame (2 s in), with what was read, to check the detector live.
    private func saveReelFrame(_ image: CGImage, reading r: ReelReading) {
        let stamp = { let f = DateFormatter(); f.dateFormat = "HH-mm-ss"; return f.string(from: Date()) }()
        let name = String(format: "reel-unreadable-%@-read-line%.2f-box%.2f-%.2f.png", stamp, r.marker, r.zoneStart, r.zoneEnd)
        try? CaptureSession.writePNG(image, to: RunLog.directory.appendingPathComponent(name))
        RunLog.log("saved reading frame \(name)")
    }

    // MARK: Acting

    /// Fast loop while the reel bar is visible: a video stream of the panel area (up to 60 fps),
    /// bar reading off the main thread, one decision per frame. Writes a per-frame trace.
    /// Returns true if the bar was actually read (real progress).
    @discardableResult
    private func reel(model: AppModel) async throws -> Bool {
        var controller = ReelController(model.config.reelTuning)
        let stream = FrameStream()
        try await stream.start(region: Self.panelRegion)
        let trace = ReelTrace()
        var lastSeen = Date(), seq = 0, frames = 0, read = 0, inZone = 0, savedReadable = false
        // A real line never stands still without clicks (it falls back): a frozen reading means
        // something else was read as the line. Keep one picture of it (owner's lost fish, 12:40).
        var frozenValue = -1.0, frozenSince = 0.0, lastTapAt = -1.0, savedFrozen = false
        let t0 = Date()
        do {
            while model.running, Date().timeIntervalSince(t0) < Self.maxReelSeconds {
                try Task.checkCancellation()
                // The user always wins, even mid-minigame.
                if UserActivity.secondsSinceUserInput(ignoringLeftClicks: true) < 1 { RunLog.log("reel: user input, letting go"); break }
                guard let (img, s) = await stream.next(after: seq) else {
                    if Date().timeIntervalSince(lastSeen) > 2.0 { break }
                    continue
                }
                seq = s
                frames += 1
                let t = Date().timeIntervalSince(t0)
                let reading = await Task.detached(priority: .userInitiated) { ReelBarDetector.read(img) }.value
                guard let r = reading else {
                    trace.write(t: t, reading: nil, action: "none")
                    if frames % 20 == 1 { saveDebugFrame(img.cgImage()) }
                    if Date().timeIntervalSince(lastSeen) > 2.0 { break }
                    continue
                }
                lastSeen = Date()
                read += 1
                if !savedReadable, t > 2 { savedReadable = true; saveReelFrame(img.cgImage(), reading: r) }
                if r.markerInZone { inZone += 1 }
                if abs(r.marker - frozenValue) > 0.002 { frozenValue = r.marker; frozenSince = t }
                let atLeftEdge = r.marker - r.barLeft < 0.01
                if !savedFrozen, !atLeftEdge, t > 1.0, t - frozenSince > 0.5, t - lastTapAt > 0.5 {
                    savedFrozen = true
                    saveFrozenFrame(img.cgImage(), reading: r)
                }
                let action = controller.decide(r, at: t)
                if action == .tap || action == .press { lastTapAt = t }
                switch action {
                case .tap: try await InputPoster.shared.click(atNormalized: Self.reelClickPoint, holdMs: 15)
                case .press: try InputPoster.shared.mouseDown(atNormalized: Self.reelClickPoint)
                case .release: InputPoster.shared.mouseUp()
                case .none: break
                }
                trace.write(t: t, reading: r, action: "\(action)")
                if frames % 6 == 0 {
                    model.debugLine = String(format: "line %.2f · box %.2f–%.2f · %@ · %.0f fps",
                                             r.marker, r.zoneStart, r.zoneEnd, r.markerInZone ? "IN" : "out", Double(frames) / max(t, 0.001))
                }
            }
        } catch {
            await finishReel(stream, trace, frames: frames, inZone: inZone, t0: t0)
            throw error
        }
        await finishReel(stream, trace, frames: frames, inZone: inZone, t0: t0)
        return read > 0
    }

    /// Always runs, including on Stop/cancel or an input error: release the button, stop the capture.
    private func finishReel(_ stream: FrameStream, _ trace: ReelTrace, frames: Int, inZone: Int, t0: Date) async {
        InputPoster.shared.mouseUp()
        await stream.stop()
        trace.close()
        RunLog.log(String(format: "reel finished: %d frames, %.0f%% in zone, %.0f fps, trace %@", frames,
                          Double(inZone) * 100 / Double(max(frames, 1)), Double(frames) / max(Date().timeIntervalSince(t0), 0.001),
                          trace.fileName))
    }
}
