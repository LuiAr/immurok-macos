import AppKit
import FingerActionKit

/// Finds and shows tabs in Dia through its own scripting interface (Dia 1.7 or later).
/// Dia draws its tabs itself, so they cannot be relied on to look like Chrome's to accessibility.
@MainActor
enum DiaBrowser {
    static let bundleID = "company.thebrowser.dia"

    /// The user has not allowed immurok to control Dia, or has not answered yet.
    struct NotAllowed: Error {}

    private static let notPermitted = -1743
    private static let timedOut = -1712

    /// Tabs of the space each window is showing. Reads the properties of all tabs at once,
    /// because Dia fails on single properties such as `isFocused of tab 1`.
    static func tabs() throws -> [BrowserTab] {
        let listing = try run("""
        set fieldEnd to character id 9
        set lineEnd to character id 10
        set listing to ""
        with timeout of 5 seconds
            tell application id "\(bundleID)"
                repeat with w in every window
                    set windowID to (id of w) as text
                    set allTabs to properties of every tab of w
                    repeat with i from 1 to count of allTabs
                        set oneTab to item i of allTabs
                        set tabURL to ""
                        try
                            set tabURL to (URL of oneTab) as text
                        end try
                        set listing to listing & windowID & fieldEnd & ((id of oneTab) as text) & fieldEnd & ((isFocused of oneTab) as text) & fieldEnd & tabURL & lineEnd
                    end repeat
                end repeat
            end tell
        end timeout
        return listing
        """)
        return BrowserTab.parse(listing)
    }

    static func show(_ tab: BrowserTab) throws {
        _ = try run("""
        with timeout of 5 seconds
            tell application id "\(bundleID)"
                repeat with w in every window
                    repeat with t in every tab of w
                        if ((id of t) as text) is "\(tab.id)" then
                            focus t
                            return "ok"
                        end if
                    end repeat
                end repeat
            end tell
        end timeout
        return ""
        """)
    }

    private static func run(_ source: String) throws -> String {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let error else { return result?.stringValue ?? "" }
        let code = error[NSAppleScript.errorNumber] as? Int ?? 0
        // The error's own text can quote tab titles and addresses, so only the number is logged.
        LogManager.shared.log("[finger] Dia script error \(code)")
        if code == notPermitted || code == timedOut { throw NotAllowed() }
        return ""
    }
}
