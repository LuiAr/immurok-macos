import Foundation

/// Tells a touch from a hold. The device reports the match first and the hold at least
/// half a second later, and it never reports that the finger was lifted. So when a hold
/// locks the Mac, an action waits until the hold report would have arrived.
public enum HoldToLock {
    /// The firmware's half second, plus time for the report to travel over Bluetooth.
    static let window: TimeInterval = 0.8

    /// A hold report may already be queued behind a slow match. Giving way for a moment
    /// lets it be handled before the action.
    static let minimumWait: TimeInterval = 0.05

    /// Seconds to wait before running the action, or nil to run it at once.
    public static func wait(for action: FingerAction, sinceMatch elapsed: TimeInterval,
                            isEnabled: Bool) -> TimeInterval? {
        guard isEnabled, action != .preset(.lockMac) else { return nil }
        return min(max(window - elapsed, minimumWait), window)
    }
}
