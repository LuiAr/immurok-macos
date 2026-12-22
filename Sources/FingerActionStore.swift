import Foundation
import FingerActionKit

/// Which action each finger slot runs. Kept on this Mac, like the finger names.
@MainActor
final class FingerActionStore: ObservableObject {
    static let shared = FingerActionStore()

    private static let defaultsKey = "immurok.fingerActions"

    @Published private var map: FingerActionMap

    private init() {
        let stored = UserDefaults.standard.data(forKey: Self.defaultsKey)
        map = stored.flatMap { try? JSONDecoder().decode(FingerActionMap.self, from: $0) } ?? FingerActionMap()
    }

    func action(for slot: Int) -> FingerAction? {
        map[slot]
    }

    func setAction(_ action: FingerAction?, for slot: Int) {
        map[slot] = action
        UserDefaults.standard.set(try? JSONEncoder().encode(map), forKey: Self.defaultsKey)
    }

    /// Slots are reused, so a new finger must not inherit the actions of an unpaired device.
    func clearAll() {
        map = FingerActionMap()
        UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
    }
}
