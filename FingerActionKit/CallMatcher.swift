import Foundation

public enum CallService: String, Equatable {
    case meet = "Google Meet"
    case teams = "Microsoft Teams"
}

public enum MicState: Equatable {
    case live
    case muted
}

/// Recognises Google Meet and Microsoft Teams from what macOS accessibility reports.
/// Pure text rules, so they can be tested without a call.
public enum CallMatcher {
    private static let teamsHosts: Set<String> = [
        "teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft",
    ]
    private static let teamsMicButtonID = "microphone-button"

    private static let liveLabels = [
        "turn off microphone", "mute mic", "mute microphone", "désactiver le micro",
    ]
    private static let mutedLabels = [
        "turn on microphone", "unmute mic", "unmute microphone", "activer le micro",
    ]

    public static func service(url: String) -> CallService? {
        guard let parts = URLComponents(string: url), parts.scheme == "https",
              let host = parts.host?.lowercased() else { return nil }
        if host == "meet.google.com" {
            return containsMeetCode(parts.path) ? .meet : nil
        }
        return teamsHosts.contains(host) ? .teams : nil
    }

    /// Titles of browser tabs and windows. The Meet home page, "Google Meet", is not a call.
    public static func service(title: String) -> CallService? {
        for prefix in ["Meet - ", "Meet – ", "Meet — ", "Google Meet - Meet"] where title.hasPrefix(prefix) {
            return .meet
        }
        return title.contains("| Microsoft Teams") ? .teams : nil
    }

    public static func isMicButton(domID: String?, label: String) -> Bool {
        domID == teamsMicButtonID || micState(label: label) != nil
    }

    /// The button names the action it will do, so "Turn off microphone" means the mic is live.
    /// nil means the label is in a language this does not know: never guess a state from it.
    public static func micState(label: String) -> MicState? {
        let text = label.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping.lowercased()
        if liveLabels.contains(where: text.hasPrefix) { return .live }
        if mutedLabels.contains(where: text.hasPrefix) { return .muted }
        return nil
    }

    private static func containsMeetCode(_ path: String) -> Bool {
        path.range(of: "^/[a-z]{3}-[a-z]{4}-[a-z]{3}/?$", options: .regularExpression) != nil
    }
}
