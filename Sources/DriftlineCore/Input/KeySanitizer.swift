public struct KeyEventSpec: Equatable, Sendable {
    public let keyCode: UInt16
    public let down: Bool
    public let flags: UInt64
    public init(keyCode: UInt16, down: Bool, flags: UInt64) { self.keyCode = keyCode; self.down = down; self.flags = flags }
}

/// The single choke point for synthetic keys: nothing with a modifier, and never Q, can pass.
public enum KeySanitizer {
    /// ⌘ 55, right ⌘ 54, ⌥ 58/61, ⌃ 59/62, fn 63.
    static let modifierKeyCodes: Set<UInt16> = [55, 54, 58, 61, 59, 62, 63]
    static let qKeyCode: UInt16 = 12

    public static func event(_ key: GameKey, down: Bool) -> KeyEventSpec {
        KeyEventSpec(keyCode: key.keyCode, down: down, flags: 0)
    }

    public static func validate(_ spec: KeyEventSpec) -> Bool {
        spec.flags == 0 && !modifierKeyCodes.contains(spec.keyCode) && spec.keyCode != qKeyCode
    }
}
