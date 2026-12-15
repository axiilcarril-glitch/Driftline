/// The only keys Driftline can ever press. Q and every modifier are deliberately absent.
public enum GameKey: String, CaseIterable, Codable, Sendable {
    case w, a, s, d, space, e, r, escape, enter, slash, f, m, left, right, up, down, delete, pageUp, pageDown,
         d0, d1, d2, d3, d4, d5, d6, d7, d8, d9,
         // Letters to type in the inventory search (Q left out on purpose: it's never sent).
         b, c, g, h, i, j, k, l, n, o, p, t, u, v, x, y, z

    /// macOS virtual key codes (ANSI layout).
    public var keyCode: UInt16 {
        switch self {
        case .w: 13
        case .a: 0
        case .s: 1
        case .d: 2
        case .space: 49
        case .e: 14
        case .r: 15
        case .escape: 53
        case .enter: 36
        case .slash: 44
        case .f: 3
        case .m: 46
        case .left: 123
        case .right: 124
        case .up: 126
        case .down: 125
        case .delete: 51
        case .pageUp: 116
        case .pageDown: 121
        case .d0: 29
        case .d1: 18
        case .d2: 19
        case .d3: 20
        case .d4: 21
        case .d5: 23
        case .d6: 22
        case .d7: 26
        case .d8: 28
        case .d9: 25
        case .b: 11
        case .c: 8
        case .g: 5
        case .h: 4
        case .i: 34
        case .j: 38
        case .k: 40
        case .l: 37
        case .n: 45
        case .o: 31
        case .p: 35
        case .t: 17
        case .u: 32
        case .v: 9
        case .x: 7
        case .y: 16
        case .z: 6
        }
    }

    /// The digit keys to type a number, most significant first.
    public static func digits(_ n: Int) -> [GameKey] {
        let all: [GameKey] = [.d0, .d1, .d2, .d3, .d4, .d5, .d6, .d7, .d8, .d9]
        return String(max(0, n)).compactMap { $0.wholeNumberValue.map { all[$0] } }
    }

    /// The keys to type a lowercase word or a number (nil if a character can't be typed, like q).
    public static func letters(_ word: String) -> [GameKey]? {
        var keys: [GameKey] = []
        for ch in word.lowercased() {
            if let n = ch.wholeNumberValue, ch.isASCII { keys.append(digits(n)[0]); continue }
            guard ch != "q", let k = GameKey(rawValue: String(ch)) else { return nil }
            keys.append(k)
        }
        return keys
    }
}
