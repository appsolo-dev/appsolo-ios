// packages/swiss-knife-ios/Sources/Appsolo/Identity/IdentityCallOrder.swift
//
// Starts identity changes in the order they were issued.
//
// The React Native bridge used to run each identity call in its own `Task`,
// so two calls JavaScript made one after the other (an app that logs out on
// its first render, before its stored user is read, then logs in once it is)
// started natively in whatever order the scheduler picked: the earlier
// `logOut` could overtake the later `logIn` and leave the device anonymous.
//
// Each `run` block starts only after every block issued before it has
// returned. A block does the synchronous START of its change (for a login
// `Identity._startLogIn`, which takes its generation before returning) and
// hands any waiting to a task of its own, so a slow login (the identify
// request) never holds up the calls after it: those still start after it,
// and supersede it.

import Foundation

@_spi(ReactNative) public final class IdentityCallOrder: @unchecked Sendable {

    /// The order the React Native bridge starts identity changes in.
    public static let shared = IdentityCallOrder()

    internal init() {}

    private let lock = NSLock()
    private var tail: Task<Void, Never>?

    /// Run `start` after the `start` of every earlier `run` call has returned.
    public func run(_ start: @escaping @Sendable () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        let previous = tail
        tail = Task {
            await previous?.value
            start()
        }
    }

    /// Resolves once every block issued so far has run (tests).
    func drained() async {
        let last: Task<Void, Never>? = {
            lock.lock()
            defer { lock.unlock() }
            return tail
        }()
        await last?.value
    }
}
