// packages/swiss-knife-ios/Sources/Appsolo/Services/OfflineEntitlements.swift
//
// What `CustomerInfo` the SDK answers when the Appsolo backend cannot be
// read (a network error, a timeout, a 5xx, or a backend that is gone).
//
// A paying user keeps access through an outage of any length:
//
//   1. The last `CustomerInfo` the backend answered (the disk cache, however
//      old) is served with each entitlement cut at its own `expirationDate`:
//      one still before it stays active, one without a date (a lifetime
//      unlock) stays active, one past it is inactive. The backend reports a
//      subscription in a billing grace period with the date the grace ends,
//      so this is the rule the backend itself applies.
//   2. StoreKit 2's verified `Transaction.currentEntitlements` are added: a
//      product the App Store says the user owns grants every entitlement the
//      backend maps it to, even with no cache at all (the cache was evicted,
//      another user was signed in meanwhile). The product → entitlement map is
//      kept from the last successful `entitlements/list` read
//      (`ProductEntitlementMap`); a product the SDK never saw in such an
//      answer cannot be mapped, so on a fresh install that never reached the
//      backend no entitlement can be granted from the store.
//
// The answer is marked `entitlements.verification == .verifiedOnDevice`
// (RevenueCat's value for entitlements computed on the device), is never
// written to the cache, and never replaces what the backend says: the next
// read that reaches the backend is the answer again, refunds and revocations
// included.

import Foundation

/// The product → entitlement identifiers map the backend last answered,
/// persisted in `UserDefaults` so it outlives the CustomerInfo cache (which
/// lives in Caches, the OS may evict it, and a user switch deletes it). It
/// names products and entitlement keys of the app, nothing of the user.
internal final class ProductEntitlementMap {

    static let defaultsKey = "com.swissknife.entitlements.productEntitlementMap"

    private let defaults: UserDefaults
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Entitlement identifiers keyed by store product id.
    func current() -> [String: Set<String>] {
        lock.lock(); defer { lock.unlock() }
        return read()
    }

    /// Merge what an `entitlements/list` answer says: each entitlement's
    /// `product_identifiers` (every product the backend maps to it) replaces
    /// what was known for that entitlement; an older backend that sends only
    /// `product_identifier` (the product granting it now) adds that pair.
    func record(fromEntitlementsList json: [String: Any]) {
        guard let entitlements = json["entitlements"] as? [String: Any] else { return }
        lock.lock(); defer { lock.unlock() }
        var map = read()
        var changed = false
        for (key, raw) in entitlements {
            guard let ent = raw as? [String: Any] else { continue }
            // A promotional grant's `product_identifier` is a made-up
            // `rc_promo_…` product no store sells; its `product_identifiers`
            // are still the entitlement's real products.
            let promotional = (ent["store"] as? String)?.lowercased() == "promotional"
            var products = Set<String>()
            if let ids = ent["product_identifiers"] as? [String] {
                products.formUnion(ids.filter { !$0.isEmpty })
                // The full list for this entitlement: drop products it no longer has.
                for (product, keys) in map where keys.contains(key) && !products.contains(product) {
                    var rest = keys
                    rest.remove(key)
                    map[product] = rest.isEmpty ? nil : rest
                    changed = true
                }
            }
            if !promotional, let id = ent["product_identifier"] as? String, !id.isEmpty {
                products.insert(id)
            }
            for product in products where map[product]?.contains(key) != true {
                map[product, default: []].insert(key)
                changed = true
            }
        }
        if changed { write(map) }
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        defaults.removeObject(forKey: Self.defaultsKey)
    }

    private func read() -> [String: Set<String>] {
        guard let raw = defaults.dictionary(forKey: Self.defaultsKey) as? [String: [String]] else { return [:] }
        return raw.mapValues(Set.init)
    }

    private func write(_ map: [String: Set<String>]) {
        defaults.set(map.mapValues { Array($0).sorted() }, forKey: Self.defaultsKey)
    }
}

internal enum OfflineEntitlements {

    /// The offline answer from the last cached `CustomerInfo` (`cached`) and
    /// the verified store transactions the device holds (`store`), or nil when
    /// there is no cache and no store transaction maps to an entitlement:
    /// then there is nothing to answer and the caller reports its error.
    static func customerInfo(
        cached: CustomerInfo?,
        store: [TransactionFacts],
        map: [String: Set<String>],
        now: Date,
        userId: String
    ) -> CustomerInfo? {
        let owned = store.filter { tx in
            tx.revocationDate == nil
                && !tx.isConsumable
                && (tx.expirationDate.map { $0 > now } ?? true)
        }
        let grants = owned.flatMap { tx in (map[tx.productId] ?? []).map { (entitlement: $0, tx: tx) } }
        if cached == nil && grants.isEmpty { return nil }

        let base = cached ?? CustomerInfo.empty(originalAppUserId: userId)
        var all: [String: EntitlementInfo] = [:]
        var lapsedProducts = Set<String>()
        for (key, ent) in base.entitlements.all {
            if ent.isActive, let expires = ent.expirationDate, expires <= now {
                all[key] = ent.with(isActive: false, willRenew: false)
                lapsedProducts.insert(ent.productIdentifier)
            } else {
                all[key] = ent
            }
        }
        // A store transaction grants what it maps to; the later-expiring
        // transaction wins when two map to one entitlement.
        for (key, tx) in grants {
            if let held = all[key], held.isActive, outlasts(held.expirationDate, tx.expirationDate) {
                continue
            }
            all[key] = EntitlementInfo(
                identifier: key,
                isActive: true,
                // The device cannot tell whether it renews.
                willRenew: false,
                latestPurchaseDate: tx.purchaseDate,
                expirationDate: tx.expirationDate,
                productIdentifier: tx.productId,
                productPlanIdentifier: nil,
                isSandbox: tx.environment == .sandbox || tx.environment == .xcode,
                unsubscribeDetectedAt: nil,
                billingIssueDetectedAt: nil,
                periodType: .normal,
                store: .appStore,
                ownershipType: .purchased
            )
        }
        // Products the store says are owned are active whatever they map to
        // (the backend lists lifetime unlocks there too); a product whose
        // cached entitlement lapsed is not, unless the store still has it.
        let ownedProducts = Set(owned.map(\.productId))
        var active = base.activeSubscriptions.filter { !lapsedProducts.contains($0) || ownedProducts.contains($0) }
        for tx in owned where !active.contains(tx.productId) {
            active.append(tx.productId)
        }
        var purchaseDates = base.allPurchaseDates
        for tx in owned where (purchaseDates[tx.productId].map { $0 < tx.purchaseDate } ?? true) {
            purchaseDates[tx.productId] = tx.purchaseDate
        }
        let expirations = all.values.compactMap(\.expirationDate)
        return CustomerInfo(
            entitlements: EntitlementInfos(all: all, verification: .verifiedOnDevice),
            originalAppUserId: base.originalAppUserId,
            firstSeen: base.firstSeen,
            originalPurchaseDate: base.originalPurchaseDate ?? purchaseDates.values.min(),
            latestExpirationDate: [base.latestExpirationDate, expirations.max()].compactMap { $0 }.max(),
            allPurchaseDates: purchaseDates,
            activeSubscriptions: active,
            managementURL: base.managementURL
        )
    }

    /// Whether an expiry `a` lasts at least as long as `b` (nil = never expires).
    private static func outlasts(_ a: Date?, _ b: Date?) -> Bool {
        guard let a else { return true }
        guard let b else { return false }
        return a >= b
    }
}

extension EntitlementInfo {
    func with(isActive: Bool, willRenew: Bool) -> EntitlementInfo {
        EntitlementInfo(
            identifier: identifier,
            isActive: isActive,
            willRenew: willRenew,
            latestPurchaseDate: latestPurchaseDate,
            expirationDate: expirationDate,
            productIdentifier: productIdentifier,
            productPlanIdentifier: productPlanIdentifier,
            isSandbox: isSandbox,
            unsubscribeDetectedAt: unsubscribeDetectedAt,
            billingIssueDetectedAt: billingIssueDetectedAt,
            periodType: periodType,
            store: store,
            ownershipType: ownershipType
        )
    }
}
