import CoreGraphics

/// A rare roll on the main screen: the cutscene shows "1 in N" (owner 2026-12-02: the players set the
/// game's cutscene-skip rarity to the same number as the lock rarity, so every cutscene is a lock).
public enum AuraRollWatch {
    /// The rarity shown, when it is at least `threshold`. Chat lines ("[Server]: … CHANCE OF 1 IN N") don't
    /// count: only a text that starts with "1 in".
    public static func rareRoll(_ texts: [String], threshold: Int) -> Int? {
        guard threshold > 0 else { return nil }
        return texts.lazy.compactMap { AuraStorageReader.rarity(in: $0) }.first { $0 >= threshold }
    }
}

/// The equipped aura's tile strobes white about once a second (owner 2026-12-02).
public enum FlashingTile {
    /// `brightness[frame][tile]`, a few frames ~250 ms apart. The tile whose brightness swings the most,
    /// when it swings by more than `minSwing` and clearly more than any other tile.
    public static func find(_ brightness: [[Double]], minSwing: Double = 40) -> Int? {
        guard let n = brightness.first?.count, n > 0, brightness.count >= 2 else { return nil }
        let swings = (0..<n).map { i in
            let v = brightness.compactMap { $0.indices.contains(i) ? $0[i] : nil }
            return (v.max() ?? 0) - (v.min() ?? 0)
        }
        guard let best = swings.indices.max(by: { swings[$0] < swings[$1] }), swings[best] > minSwing else { return nil }
        let second = swings.enumerated().filter { $0.offset != best }.map(\.element).max() ?? 0
        return swings[best] > second * 2 ? best : nil
    }
}

public enum EquippedAuraObservation: Equatable, Sendable {
    case closed
    case storage(AuraStorageScreen, flashing: CGPoint?)
}

/// After a rare roll: find the equipped (flashing) aura, Lock it when at least `threshold` rare, then Unequip it.
/// Never Unlock, never Remove: only buttons read exactly "Lock" and "Unequip" are clicked.
public struct EquippedAuraLocker: Sendable {
    private enum Phase: Sendable { case find(page: Int, looks: Int), selected(waits: Int), locking, unequipping, closing }
    private let threshold: Int
    private var phase = Phase.find(page: 0, looks: 0)
    private var opens = 0
    private var lockSeen = false
    private var locked = false, unequipped = false, rarity: Int?
    public init(threshold: Int) { self.threshold = threshold }

    private var summary: String {
        guard case .closing = phase, rarity != nil || unequipped else { return "No equipped aura found" }
        var parts: [String] = []
        if locked { parts.append("locked") }
        if unequipped { parts.append("unequipped") }
        let r = rarity.map { " (1 in \($0))" } ?? ""
        return parts.isEmpty ? "Equipped aura\(r): nothing to do" : "Equipped aura\(r): " + parts.joined(separator: " and ")
    }

    public mutating func next(_ obs: EquippedAuraObservation) -> AuraLockCommand {
        guard case .storage(let s, let flashing) = obs, s.isOpen else {
            if case .closing = phase { return .finished(summary) }
            opens += 1
            return opens > 3 ? .finished("Couldn't open the Aura Storage") : .open
        }
        switch phase {
        case .closing:
            return .close
        case .find(let page, let looks):
            if let f = flashing { phase = .selected(waits: 0); return .click(f) }
            if looks < 1 { phase = .find(page: page, looks: looks + 1); return .wait(300) }
            if page < 2 { phase = .find(page: page + 1, looks: 0); return .scroll }
            phase = .closing; return .toTop
        case .selected(let waits):
            if s.rarity == nil && waits < 3 { phase = .selected(waits: waits + 1); return .wait(300) }
            rarity = s.rarity
            if let b = s.lock, !s.isLocked, let r = s.rarity, r >= threshold {
                if !lockSeen { lockSeen = true; return .wait(400) }
                phase = .locking; return .click(b)
            }
            return unequipOrFinish(s)
        case .locking:
            // One look after the redraw; never a second click (it may read Unlock by now).
            phase = .unequipping
            return .wait(1_500)
        case .unequipping:
            if s.isLocked { locked = true }
            if unequipped { phase = .closing; return .toTop }
            return unequipOrFinish(s)
        }
    }

    private mutating func unequipOrFinish(_ s: AuraStorageScreen) -> AuraLockCommand {
        if let u = s.unequip, !unequipped { unequipped = true; phase = .unequipping; return .click(u) }
        phase = .closing; return .toTop
    }
}
