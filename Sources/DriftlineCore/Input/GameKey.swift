/// The only keys Driftline can ever press. Q and every modifier are deliberately absent.
public enum GameKey: String, CaseIterable, Codable, Sendable {
    case w, a, s, d, space, e, r, escape, enter, slash, f, m, left, right, delete,
         d0, d1, d2, d3, d4, d5, d6, d7, d8, d9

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
        case .delete: 51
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
        }
    }

    /// The digit keys to type a number, most significant first.
    public static func digits(_ n: Int) -> [GameKey] {
        let all: [GameKey] = [.d0, .d1, .d2, .d3, .d4, .d5, .d6, .d7, .d8, .d9]
        return String(max(0, n)).compactMap { $0.wholeNumberValue.map { all[$0] } }
    }
}
