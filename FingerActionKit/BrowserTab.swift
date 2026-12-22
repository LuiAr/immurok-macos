import Foundation

/// One browser tab, as listed by a script that prints a line per tab:
/// window ID, tab ID, whether the tab is the shown one of its window, and URL, separated by tabs.
/// Windows come front to back.
public struct BrowserTab: Equatable {
    public let windowID: String
    public let id: String
    public let isShown: Bool
    public let url: String

    public init(windowID: String, id: String, isShown: Bool, url: String) {
        self.windowID = windowID
        self.id = id
        self.isShown = isShown
        self.url = url
    }

    public var service: CallService? { CallMatcher.service(url: url) }

    /// The ID goes back into a script, so anything that is not a plain ID is dropped.
    public static func parse(_ listing: String) -> [BrowserTab] {
        listing.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 4, isPlainID(fields[1]) else { return nil }
            return BrowserTab(windowID: fields[0], id: fields[1], isShown: fields[2] == "true", url: fields[3])
        }
    }

    private static func isPlainID(_ id: String) -> Bool {
        id.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil
    }
}

extension Array where Element == BrowserTab {
    /// A Meet tab is in a call by its address. A Teams tab may only show a calendar, so it comes second.
    public var callTab: BrowserTab? {
        first { $0.service == .meet } ?? first { $0.service == .teams }
    }

    public var tabInFront: BrowserTab? {
        first { $0.windowID == first?.windowID && $0.isShown }
    }

    /// Tabs to show again, in order, after `tab` was brought to the front.
    public func tabsToRestore(after tab: BrowserTab) -> [BrowserTab] {
        let sameWindow = first { $0.windowID == tab.windowID && $0.isShown }
        let candidates = [sameWindow, tabInFront].compactMap { $0 }
        return candidates.enumerated().filter { index, candidate in
            candidate != tab && !candidates[..<index].contains(candidate)
        }.map(\.element)
    }
}
