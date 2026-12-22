import AppKit
import FingerActionKit

/// Runs the action assigned to a finger. The caller has already made sure that
/// nothing on screen is waiting for authentication.
@MainActor
final class FingerActionRunner {
    static let shared = FingerActionRunner()

    /// A second delivery of the same touch must not undo a toggle.
    private static let repeatWindow: TimeInterval = 0.5

    private var isRunning = false
    private var waiting: Task<Void, Never>?
    private var lastFinishedAt = Date.distantPast

    private init() {}

    /// Runs the action, after a short wait when holding the finger would lock the Mac.
    /// `mayRun` is asked again after the wait, because a prompt can appear meanwhile.
    func run(_ action: FingerAction, matchedAt: Date, holdLocksMac: Bool,
             mayRun: @escaping @MainActor () -> Bool, lockMac: @escaping @MainActor () -> Void) {
        guard waiting == nil else {
            LogManager.shared.log("[finger] action ignored: previous one is still waiting")
            return
        }
        let elapsed = Date().timeIntervalSince(matchedAt)
        guard let wait = HoldToLock.wait(for: action, sinceMatch: elapsed, isEnabled: holdLocksMac) else {
            runNow(action, lockMac: lockMac)
            return
        }
        waiting = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            self.waiting = nil
            guard mayRun() else {
                LogManager.shared.log("[finger] action not run: locked or authentication started meanwhile")
                return
            }
            self.runNow(action, lockMac: lockMac)
        }
    }

    /// The finger is being held, so the touch was meant to lock the Mac.
    func cancelWaiting() {
        guard let waiting else { return }
        waiting.cancel()
        self.waiting = nil
        LogManager.shared.log("[finger] action dropped: the finger is being held")
    }

    private func runNow(_ action: FingerAction, lockMac: @MainActor () -> Void) {
        guard !isRunning, Date().timeIntervalSince(lastFinishedAt) > Self.repeatWindow else {
            LogManager.shared.log("[finger] action ignored: previous one just ran")
            return
        }
        guard AXIsProcessTrusted() else {
            LogManager.shared.log("[finger] action not run: Accessibility permission is missing")
            FingerActionHUD.shared.show("notify.accessibility.body".localized, symbol: "exclamationmark.triangle")
            return
        }

        switch action {
        case .keys(let combo):
            LogManager.shared.log("[finger] run key combination")
            KeySender.send(combo)
        case .preset(let preset):
            LogManager.shared.log("[finger] run \(preset.rawValue)")
            switch preset {
            case .callMute:
                toggleCallMute()
                return
            case .playPause:
                KeySender.sendMediaKey(.playPause)
            case .soundMute:
                KeySender.sendMediaKey(.soundMute)
            case .screenshot:
                openScreenshotTool()
            case .lockMac:
                lockMac()
            case .copy:
                KeySender.send("c", ansiKeyCode: 8, flags: .maskCommand)
            case .paste:
                KeySender.send("v", ansiKeyCode: 9, flags: .maskCommand)
            }
        }
        lastFinishedAt = Date()
    }

    private func toggleCallMute() {
        isRunning = true
        Task { @MainActor in
            let startedAt = Date()
            let result = await CallMuteToggler().toggle()
            let milliseconds = Int(Date().timeIntervalSince(startedAt) * 1000)
            LogManager.shared.log("[finger] call mute result: \(result) after \(milliseconds) ms")
            show(result)
            isRunning = false
            lastFinishedAt = Date()
        }
    }

    private func show(_ result: CallMuteToggler.Result) {
        let hud = FingerActionHUD.shared
        switch result {
        case .confirmed(.muted):
            hud.show("finger.hud.muted".localized, symbol: "mic.slash.fill")
        case .confirmed(.live):
            hud.show("finger.hud.live".localized, symbol: "mic.fill")
        case .unconfirmed(let service):
            hud.show("finger.hud.unconfirmed".localized(service.rawValue), symbol: "questionmark.circle")
        case .noCall:
            hud.show("finger.hud.noCall".localized, symbol: "phone.down")
        case .needsPermission:
            hud.show("finger.hud.allowDia".localized, symbol: "exclamationmark.triangle")
        case .failed(let service):
            hud.show("finger.hud.failed".localized(service.rawValue), symbol: "exclamationmark.triangle")
        }
    }

    /// Apple's own capture toolbar, the one Shift-Command-5 opens. Opening the app
    /// works on every keyboard layout and needs no screen recording permission.
    private func openScreenshotTool() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

@MainActor
enum KeySender {
    /// Values of NX_KEYTYPE_PLAY and NX_KEYTYPE_MUTE in IOKit's ev_keymap.h.
    enum MediaKey: Int {
        case playPause = 16
        case soundMute = 7
    }

    static func send(_ combo: KeyCombo) {
        var flags: CGEventFlags = []
        if combo.modifiers & KeyCombo.shift != 0 { flags.insert(.maskShift) }
        if combo.modifiers & KeyCombo.control != 0 { flags.insert(.maskControl) }
        if combo.modifiers & KeyCombo.option != 0 { flags.insert(.maskAlternate) }
        if combo.modifiers & KeyCombo.command != 0 { flags.insert(.maskCommand) }
        post(CGKeyCode(combo.keyCode), flags: flags)
    }

    /// Shortcuts match the typed character, so find the key that makes it on this layout.
    static func send(_ character: String, ansiKeyCode: CGKeyCode, flags: CGEventFlags) {
        post(AppDelegate.virtualKey(producing: character) ?? ansiKeyCode, flags: flags)
    }

    static func sendMediaKey(_ key: MediaKey) {
        let mediaKeySubtype: Int16 = 8
        for state in [0xA, 0xB] {
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: mediaKeySubtype,
                data1: (key.rawValue << 16) | (state << 8),
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    private static func post(_ key: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }
}
