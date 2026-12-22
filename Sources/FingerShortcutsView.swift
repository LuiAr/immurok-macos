import AppKit
import SwiftUI
import FingerActionKit

/// Device page section where each enrolled finger gets an action.
struct FingerShortcutsView: View {
    @ObservedObject var fingerprints: FingerprintViewModel
    @ObservedObject var store = FingerActionStore.shared
    @State private var recordingSlot: Int?
    @State private var keyMonitor: Any?

    private enum Choice: Hashable {
        case none
        case preset(FingerPreset)
        case keys
    }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "hand.tap")
                        .foregroundColor(.accentColor)
                    Text("finger.shortcuts.title".localized)
                        .font(.headline)
                    InfoTip(text: "finger.shortcuts.hint".localized)
                }
                ForEach(fingerprints.authSlots, id: \.self) { slot in
                    row(for: slot)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
        .onDisappear { stopRecording() }
    }

    private func row(for slot: Int) -> some View {
        HStack {
            Text(fingerprints.fingerprintName(for: slot))
            Spacer()
            if recordingSlot == slot || recordedKeys(for: slot) != nil {
                Button(recordingSlot == slot ? "permission.hotkey.recording".localized : keysTitle(for: slot)) {
                    startRecording(for: slot)
                }
                .controlSize(.small)
            }
            Picker("", selection: choice(for: slot)) {
                Text("finger.action.none".localized).tag(Choice.none)
                Divider()
                ForEach(FingerPreset.allCases, id: \.self) { preset in
                    Text(preset.titleKey.localized).tag(Choice.preset(preset))
                }
                Divider()
                Text("finger.action.keys".localized).tag(Choice.keys)
            }
            .labelsHidden()
            .frame(maxWidth: 230)
        }
    }

    private func choice(for slot: Int) -> Binding<Choice> {
        Binding(
            get: {
                if recordingSlot == slot { return .keys }
                switch store.action(for: slot) {
                case .preset(let preset): return .preset(preset)
                case .keys: return .keys
                case nil: return .none
                }
            },
            set: { newChoice in
                stopRecording()
                switch newChoice {
                case .none: store.setAction(nil, for: slot)
                case .preset(let preset): store.setAction(.preset(preset), for: slot)
                case .keys: startRecording(for: slot)
                }
            }
        )
    }

    private func recordedKeys(for slot: Int) -> KeyCombo? {
        guard case .keys(let combo) = store.action(for: slot) else { return nil }
        return combo
    }

    private func keysTitle(for slot: Int) -> String {
        guard let combo = recordedKeys(for: slot) else { return "" }
        let symbols = [
            (KeyCombo.control, "⌃"), (KeyCombo.option, "⌥"), (KeyCombo.shift, "⇧"), (KeyCombo.command, "⌘"),
        ]
        return symbols.filter { combo.modifiers & $0.0 != 0 }.map(\.1).joined() + combo.label
    }

    // MARK: - Recording

    /// The finger keeps its old action until a usable combination is pressed. Esc cancels.
    private func startRecording(for slot: Int) {
        stopRecording()
        recordingSlot = slot
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let escape: UInt16 = 53
            let combo = KeyCombo(keyCode: event.keyCode, modifiers: event.modifierFlags.rawValue, label: keyLabel(for: event))
            if let combo {
                store.setAction(.keys(combo), for: slot)
                stopRecording()
            } else if event.keyCode == escape {
                stopRecording()
            }
            return nil
        }
    }

    private func stopRecording() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        recordingSlot = nil
    }

    /// The character on this keyboard layout, or a fixed name for keys such as arrows.
    private func keyLabel(for event: NSEvent) -> String {
        let typed = event.charactersIgnoringModifiers?.uppercased() ?? ""
        let isPrintable = typed.unicodeScalars.allSatisfy {
            CharacterSet.alphanumerics.union(.punctuationCharacters).union(.symbols).contains($0)
        }
        if !typed.isEmpty, isPrintable { return typed }
        return GlobalHotKey.displayString(keyCode: event.keyCode, modifiers: [])
    }
}
