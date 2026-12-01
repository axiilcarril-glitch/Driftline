import Foundation
import DriftlineCore

@MainActor
func inputChecks(_ t: CheckRunner) {
    t.run("input") {
        let allClean = GameKey.allCases.allSatisfy { k in
            let s = KeySanitizer.event(k, down: true)
            return s.flags == 0 && KeySanitizer.validate(s) && KeySanitizer.validate(KeySanitizer.event(k, down: false))
        }
        t.check("every game key produces a flag-free valid event", allClean)
        t.check("cmd+Q rejected", !KeySanitizer.validate(KeyEventSpec(keyCode: 12, down: true, flags: 0x100000)))
        t.check("plain Q rejected", !KeySanitizer.validate(KeyEventSpec(keyCode: 12, down: true, flags: 0)))
        t.check("command key rejected", !KeySanitizer.validate(KeyEventSpec(keyCode: 55, down: true, flags: 0)))
        t.check("any modifier flag rejected", !KeySanitizer.validate(KeyEventSpec(keyCode: 13, down: true, flags: 0x20000)))
        t.check("no game key is Q or a modifier",
                !GameKey.allCases.contains { [12, 55, 54, 58, 61, 59, 62, 63, 56, 60, 57].contains($0.keyCode) })
        t.check("key codes match macOS layout",
                GameKey.w.keyCode == 13 && GameKey.a.keyCode == 0 && GameKey.s.keyCode == 1 && GameKey.d.keyCode == 2
                && GameKey.space.keyCode == 49 && GameKey.escape.keyCode == 53 && GameKey.enter.keyCode == 36 && GameKey.r.keyCode == 15)

        var held = HeldKeys()
        held.pressed(.w); held.pressed(.a); held.released(.a)
        let ups = held.releaseAll()
        t.check("releaseAll lifts only held keys", ups == [KeyEventSpec(keyCode: 13, down: false, flags: 0)] && held.all.isEmpty, "\(ups)")

        t.check("reset sequence is Esc then R (Enter would open the chat)", ResetSequence.steps.map(\.key) == [.escape, .r])
    }
}

@MainActor
func merchantKeyChecks(_ t: CheckRunner) {
    t.run("merchant keys") {
        t.check("arrows", GameKey.left.keyCode == 123 && GameKey.right.keyCode == 124)
        t.check("M and delete", GameKey.m.keyCode == 46 && GameKey.delete.keyCode == 51)
        t.check("digit codes", [GameKey.d0, .d1, .d2, .d3, .d4, .d5, .d6, .d7, .d8, .d9].map(\.keyCode) == [29, 18, 19, 20, 21, 23, 22, 26, 28, 25])
        t.check("digits(205)", GameKey.digits(205) == [.d2, .d0, .d5])
        t.check("still no modifier or Q", !GameKey.allCases.contains { [12, 55, 54, 58, 61, 59, 62, 63, 56, 60, 57].contains($0.keyCode) })
    }
}
