import Foundation

/// Remembers the pam_key's ID, so that status checks do not read the key again.
///
/// macOS asks for permission on every read until the user allows this app, for example
/// after the app was signed with another certificate. The setup wizard checks the status
/// once a second, which used to bring the question back as soon as it was answered.
///
/// Only the ID is kept: a hash that is also stored in the world-readable
/// /etc/immurok/pam/<uid>.keyid. The key itself never stays in memory.
final class PamKeyIdCache {
    private enum Entry {
        case unread
        case known(String)
        case refused
    }

    private let lock = NSLock()
    private var entry = Entry.unread

    /// Calls `read` at most once, even if the user refuses. The lock is held meanwhile,
    /// so callers on other threads wait for that one answer instead of asking again.
    func id(read: () -> String?) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if case .unread = entry {
            entry = read().map(Entry.known) ?? .refused
        }
        guard case .known(let id) = entry else { return nil }
        return id
    }

    func remember(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        entry = .known(id)
    }

    func forget() {
        lock.lock()
        defer { lock.unlock() }
        entry = .unread
    }
}
