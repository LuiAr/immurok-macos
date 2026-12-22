import AppKit
import ApplicationServices
import FingerActionKit

/// Toggles the microphone button of the current Google Meet or Microsoft Teams call.
///
/// First it looks for the button itself and presses it, which leaves every window where
/// it is. If the button cannot be reached (background tab, or an app that hides its
/// contents from accessibility), it brings the call forward, presses the button or sends
/// the call app's own shortcut, and then returns to the previous app and tab.
///
/// Teams used to offer a local control API, but Microsoft retired it on 30 June 2026.
@MainActor
struct CallMuteToggler {
    enum Result {
        /// The button was read again after the press and had changed.
        case confirmed(MicState)
        /// Something was pressed, but the call app did not report the new state.
        case unconfirmed(CallService)
        case noCall
        case failed(CallService)
    }

    private struct MicButton {
        let element: AXUIElement
        let service: CallService
    }

    private struct CallPlace {
        let app: NSRunningApplication
        let service: CallService
        let window: AXUIElement?
        let tab: AXUIElement?
        let previousTab: AXUIElement?
    }

    private static let teamsBundles: Set<String> = ["com.microsoft.teams2", "com.microsoft.teams"]
    private static let webAppPrefixes = [
        "com.google.Chrome.app.", "com.microsoft.edgemac.app.", "com.brave.Browser.app.",
        "com.apple.Safari.WebApp.",
    ]

    func toggle() async -> Result {
        let apps = callApps()
        let deadline = CFAbsoluteTimeGetCurrent() + 2 * AXAppProbe.scanTimeBudget
        for app in apps {
            if let button = micButton(in: app, deadline: deadline) {
                return await press(button)
            }
        }
        for app in apps {
            if let place = callPlace(in: app) {
                return await bringForwardAndToggle(place)
            }
        }
        return .noCall
    }

    // MARK: - Where a call can be

    /// The front app first, then browsers, then Teams. Teams comes last because it
    /// usually runs all day, so only a browser tab is real evidence of a call.
    private func callApps() -> [NSRunningApplication] {
        func rank(_ app: NSRunningApplication) -> Int {
            if app.isActive { return 0 }
            return isTeams(app) ? 2 : 1
        }
        return NSWorkspace.shared.runningApplications
            .filter { isTeams($0) || isBrowser($0) }
            .sorted { rank($0) < rank($1) }
    }

    private func isTeams(_ app: NSRunningApplication) -> Bool {
        Self.teamsBundles.contains(app.bundleIdentifier ?? "")
    }

    private func isBrowser(_ app: NSRunningApplication) -> Bool {
        let bundleID = app.bundleIdentifier ?? ""
        return AuthContextDetector.webBrowserBundles.contains(bundleID)
            || Self.webAppPrefixes.contains { bundleID.hasPrefix($0) }
    }

    private func callPlace(in app: NSRunningApplication) -> CallPlace? {
        guard let root = AXAppProbe.responsiveApplication(pid: app.processIdentifier, tag: "call-place") else { return nil }
        if isTeams(app) {
            // A full-screen call in another Space is missing from the window list,
            // so Teams counts even without a window.
            return CallPlace(app: app, service: .teams, window: nil, tab: nil, previousTab: nil)
        }
        for window in elements(root, kAXWindowsAttribute) {
            if let service = CallMatcher.service(title: string(window, kAXTitleAttribute) ?? "") {
                return CallPlace(app: app, service: service, window: window, tab: nil, previousTab: nil)
            }
            let tabs = browserTabs(in: window)
            for tab in tabs {
                let titles = [string(tab, kAXTitleAttribute), string(tab, kAXDescriptionAttribute)]
                guard let service = titles.compactMap({ $0 }).compactMap(CallMatcher.service(title:)).first else { continue }
                let selected = tabs.first { (attribute($0, kAXValueAttribute) as? NSNumber)?.boolValue == true }
                return CallPlace(app: app, service: service, window: window, tab: tab, previousTab: selected)
            }
        }
        return nil
    }

    /// Browser tabs are radio buttons in the window frame. Page contents are skipped.
    private func browserTabs(in window: AXUIElement) -> [AXUIElement] {
        let deadline = CFAbsoluteTimeGetCurrent() + AXAppProbe.scanTimeBudget
        var tabs: [AXUIElement] = []
        walk(window, deadline: deadline) { element, node in
            if node.role == "AXWebArea" { return .skipChildren }
            if node.role == kAXRadioButtonRole {
                tabs.append(element)
                return .skipChildren
            }
            return .descend
        }
        return tabs
    }

    // MARK: - The button

    private func micButton(in app: NSRunningApplication, deadline: CFAbsoluteTime) -> MicButton? {
        guard CFAbsoluteTimeGetCurrent() < deadline,
              let root = AXAppProbe.responsiveApplication(pid: app.processIdentifier, tag: "call-mic") else { return nil }
        if isTeams(app) {
            return micButton(under: root, service: .teams, deadline: deadline)
        }
        var found: MicButton?
        walk(root, deadline: deadline) { element, node in
            guard node.role == "AXWebArea" else { return .descend }
            if let service = CallMatcher.service(url: url(of: element)) {
                found = micButton(under: element, service: service, deadline: deadline)
            }
            return found == nil ? .skipChildren : .stop
        }
        return found
    }

    private func micButton(under root: AXUIElement, service: CallService, deadline: CFAbsoluteTime) -> MicButton? {
        var found: MicButton?
        walk(root, deadline: deadline) { element, node in
            guard node.role == kAXButtonRole || node.role == kAXCheckBoxRole else { return .descend }
            if CallMatcher.isMicButton(domID: string(element, "AXDOMIdentifier"), label: label(of: element)) {
                found = MicButton(element: element, service: service)
                return .stop
            }
            return .skipChildren
        }
        return found
    }

    private func press(_ button: MicButton) async -> Result {
        let before = CallMatcher.micState(label: label(of: button.element))
        guard AXUIElementPerformAction(button.element, kAXPressAction as CFString) == .success else {
            return .failed(button.service)
        }
        guard let before else { return .unconfirmed(button.service) }
        let changed = await waitUntil(timeout: 1.5) {
            let now = CallMatcher.micState(label: label(of: button.element))
            return now != nil && now != before
        }
        guard changed else { return .unconfirmed(button.service) }
        return .confirmed(before == .live ? .muted : .live)
    }

    // MARK: - Bringing the call forward

    private func bringForwardAndToggle(_ place: CallPlace) async -> Result {
        let previousApp = NSWorkspace.shared.frontmostApplication
        let result = await toggleInFront(place)
        if let previousTab = place.previousTab {
            AXUIElementPerformAction(previousTab, kAXPressAction as CFString)
        }
        // Go back only if the call is still in front: the user may have moved on.
        if let previousApp, previousApp != place.app, isFrontmost(place.app) {
            bringToFront(previousApp)
        }
        return result
    }

    private func toggleInFront(_ place: CallPlace) async -> Result {
        bringToFront(place.app)
        if let window = place.window {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        if let tab = place.tab {
            AXUIElementPerformAction(tab, kAXPressAction as CFString)
        }
        guard await waitUntil(timeout: 1.5, { isFrontmost(place.app) && callIsShowing(place) }) else {
            return .failed(place.service)
        }
        // The page needs a moment to take keyboard focus after its window comes forward.
        try? await Task.sleep(nanoseconds: 250_000_000)

        let deadline = CFAbsoluteTimeGetCurrent() + AXAppProbe.scanTimeBudget
        if let button = micButton(in: place.app, deadline: deadline) {
            return await press(button)
        }
        guard isFrontmost(place.app), callIsShowing(place), !addressBarOrPasswordHasFocus() else {
            return .failed(place.service)
        }
        sendShortcut(for: place.service)
        // Let the shortcut land before another app comes back to the front.
        try? await Task.sleep(nanoseconds: 200_000_000)
        return .unconfirmed(place.service)
    }

    /// Command-D adds a bookmark on any other page, so the browser must show the call.
    private func callIsShowing(_ place: CallPlace) -> Bool {
        guard place.window != nil else { return true }
        let root = AXUIElementCreateApplication(place.app.processIdentifier)
        guard let focused = element(root, kAXFocusedWindowAttribute) else { return false }
        return CallMatcher.service(title: string(focused, kAXTitleAttribute) ?? "") == place.service
    }

    private func addressBarOrPasswordHasFocus() -> Bool {
        guard let focused = element(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute) else { return false }
        return string(focused, kAXRoleAttribute) == kAXTextFieldRole || AXSecureField.matches(focused)
    }

    private func sendShortcut(for service: CallService) {
        switch service {
        case .meet:
            KeySender.send("d", ansiKeyCode: 2, flags: .maskCommand)
        case .teams:
            KeySender.send("m", ansiKeyCode: 46, flags: [.maskCommand, .maskShift])
        }
    }

    /// Setting the accessibility attribute works from a background app, where
    /// NSRunningApplication.activate() may be refused.
    private func bringToFront(_ app: NSRunningApplication) {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(root, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    private func isFrontmost(_ app: NSRunningApplication) -> Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
    }

    private func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) async -> Bool {
        let deadline = CFAbsoluteTimeGetCurrent() + timeout
        while !condition() {
            guard CFAbsoluteTimeGetCurrent() < deadline else { return false }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return true
    }

    // MARK: - Reading accessibility

    private enum Step {
        case descend
        case skipChildren
        case stop
    }

    private func walk(_ root: AXUIElement, deadline: CFAbsoluteTime,
                      visit: (AXUIElement, AXNode.Snapshot) -> Step) {
        var pending = [root]
        while let element = pending.popLast(), CFAbsoluteTimeGetCurrent() < deadline {
            let node = AXNode.snapshot(element)
            switch visit(element, node) {
            case .descend:
                pending.append(contentsOf: node.children.reversed())
            case .skipChildren:
                continue
            case .stop:
                return
            }
        }
    }

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private func string(_ element: AXUIElement, _ name: String) -> String? {
        attribute(element, name) as? String
    }

    private func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(parent, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func elements(_ parent: AXUIElement, _ name: String) -> [AXUIElement] {
        attribute(parent, name) as? [AXUIElement] ?? []
    }

    private func url(of webArea: AXUIElement) -> String {
        let value = attribute(webArea, "AXURL")
        return (value as? URL)?.absoluteString ?? value as? String ?? ""
    }

    /// Browsers put a button's accessible name in either the title or the description.
    private func label(of button: AXUIElement) -> String {
        for name in [kAXDescriptionAttribute, kAXTitleAttribute] {
            if let text = string(button, name), !text.isEmpty { return text }
        }
        return ""
    }
}
