// packages/swiss-knife-ios/Sources/Appsolo/Identity/PersistedAppUserID.swift
//
// The last logged-in app user id, kept across launches (RevenueCat parity).
//
// RevenueCat persists the app user id a `logIn` (or a `configure` with an
// `appUserID`) set, and a later `configure` WITHOUT an id resumes as that
// user until `logOut`. An app migrated from RevenueCat relies on it: it
// configures without an id at launch and calls `logIn` only once its own auth
// has loaded, sometimes long after. Without this record the SDK spent that
// window as the device's anonymous subject: a renewal `Transaction.updates`
// delivered was posted under the anonymous id, and entitlements were read for
// it.
//
// Stored in `UserDefaults` (like RevenueCat), not the Keychain: a reinstall
// starts signed out. One record per install, not per API key, like the
// DeviceID and the CustomerInfo cache.
//
// Written when the id is set (`Identity.logIn` committing, `configure` with a
// non-empty `appUserID`, which overwrites a different one). Cleared by every
// path that leaves the device anonymous: `Identity.logOut()`,
// `Identity.reset()`, and the complete local reset (`Identity.wipe()`, account
// deletion, `subject_deleted`), which clears it as early as its phase 1 so a
// process killed mid-reset never resumes the deleted user.

import Foundation

/// Where the record lives. `UserDefaults.standard` in an app; in memory for a
/// headless test run (`DeviceID.overrideEnvVar` set), so one run never resumes
/// a user an earlier run left behind.
internal protocol PersistedAppUserIDBacking: AnyObject {
    func read() -> String?
    func write(_ value: String?)
}

internal enum PersistedAppUserID {

    static let defaultsKey = "com.swissknife.identity.appUserID.v1"

    typealias Backing = PersistedAppUserIDBacking

    internal final class DefaultsBacking: Backing {
        private let defaults: UserDefaults
        init(defaults: UserDefaults = .standard) { self.defaults = defaults }
        func read() -> String? { defaults.string(forKey: PersistedAppUserID.defaultsKey) }
        func write(_ value: String?) {
            if let value {
                defaults.set(value, forKey: PersistedAppUserID.defaultsKey)
            } else {
                defaults.removeObject(forKey: PersistedAppUserID.defaultsKey)
            }
        }
    }

    internal final class InMemoryBacking: Backing {
        private var value: String?
        func read() -> String? { value }
        func write(_ value: String?) { self.value = value }
    }

    private static let lock = NSLock()
    private static var backing: Backing = DeviceID.injected != nil ? InMemoryBacking() : DefaultsBacking()

    /// The persisted logged-in user id, or nil when the device is anonymous.
    static func load() -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let value = backing.read(), !value.isEmpty else { return nil }
        return value
    }

    /// Record `userId` as the logged-in user (empty clears).
    static func save(_ userId: String) {
        lock.lock(); defer { lock.unlock() }
        backing.write(userId.isEmpty ? nil : userId)
    }

    /// Forget the logged-in user: the next `configure` without an id is
    /// anonymous.
    static func clear() {
        lock.lock(); defer { lock.unlock() }
        backing.write(nil)
    }

    /// Test seam: replace the backing (returns the previous one).
    @discardableResult
    static func _setBackingForTesting(_ newBacking: Backing) -> Backing {
        lock.lock(); defer { lock.unlock() }
        let previous = backing
        backing = newBacking
        return previous
    }
}
