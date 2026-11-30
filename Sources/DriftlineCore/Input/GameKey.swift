/// The only keys Driftline can ever press. Q and every modifier are deliberately absent.
public enum GameKey: String, CaseIterable, Codable, Sendable {
    case w, a, s, d, space, e, r, escape, enter, slash, leftShift, f, one, two, three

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
        case .leftShift: 56
        case .f: 3
        case .one: 18
        case .two: 19
        case .three: 20
        }
    }
}
