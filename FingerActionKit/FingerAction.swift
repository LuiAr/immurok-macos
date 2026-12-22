import Foundation

/// What a touch of one enrolled finger does when nothing is waiting for authentication.
public enum FingerAction: Codable, Equatable {
    case preset(FingerPreset)
    case keys(KeyCombo)
}

public enum FingerPreset: String, Codable, CaseIterable {
    case callMute
    case playPause
    case soundMute
    case screenshot
    case lockMac
    case copy
    case paste

    public var titleKey: String { "finger.action.\(rawValue)" }
}

/// A recorded key combination. `modifiers` holds NSEvent.ModifierFlags raw bits.
public struct KeyCombo: Codable, Equatable {
    public static let shift: UInt = 1 << 17
    public static let control: UInt = 1 << 18
    public static let option: UInt = 1 << 19
    public static let command: UInt = 1 << 20

    private static let functionKeys: Set<UInt16> = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111,
        105, 107, 113, 106, 64, 79, 80, 90,
    ]

    public let keyCode: UInt16
    public let modifiers: UInt
    public let label: String

    /// Returns nil for a plain key, so a touch can never type ordinary text.
    /// Function keys are allowed on their own because they type nothing.
    public init?(keyCode: UInt16, modifiers: UInt, label: String) {
        let kept = modifiers & (Self.shift | Self.control | Self.option | Self.command)
        let hasRealModifier = kept & (Self.control | Self.option | Self.command) != 0
        guard hasRealModifier || Self.functionKeys.contains(keyCode) else { return nil }
        self.keyCode = keyCode
        self.modifiers = kept
        self.label = label
    }
}

/// Finger slot to action, as stored in UserDefaults.
public struct FingerActionMap: Codable, Equatable {
    private var actions: [String: FingerAction] = [:]

    public init() {}

    public subscript(slot: Int) -> FingerAction? {
        get { actions[String(slot)] }
        set { actions[String(slot)] = newValue }
    }
}
