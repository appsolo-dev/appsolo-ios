// packages/swiss-knife-ios/Sources/Appsolo/Context/BuildEnvironment.swift
//
// Which kind of build is running: a development build (Debug configuration
// or the Simulator), a test build (TestFlight, or any build signed with a
// provisioning profile: ad hoc, development, enterprise) or an App Store
// production build.
//
// Every request to the backend carries it in `X-Appsolo-Environment`
// (`BackendHttpClient.makeRequest`), so the server can tell test traffic
// (events, crashes, sessions, spans) from real users' traffic. On the Free
// plan the server shows only test data; production data is still accepted
// and stored, the SDK is never answered differently because of it.
//
// A server that receives no header (an older SDK) treats the traffic as
// production.

import Foundation

internal enum BuildEnvironment: String, Sendable, Equatable, CaseIterable {
    case development
    case test
    case production

    /// The request header the value travels in.
    static let headerName = "X-Appsolo-Environment"

    /// The running build's environment, decided once per process.
    static let current: BuildEnvironment = {
        #if DEBUG
        let isDebug = true
        #else
        let isDebug = false
        #endif
        #if targetEnvironment(simulator)
        let isSimulator = true
        #else
        let isSimulator = false
        #endif
        return classify(
            isDebugBuild: isDebug,
            isSimulator: isSimulator,
            receiptURL: Bundle.main.appStoreReceiptURL,
            hasEmbeddedProvisioningProfile:
                Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil
        )
    }()

    /// The pure rule, for tests.
    ///
    /// - A Debug build or the Simulator is `development`.
    /// - A sandbox receipt (TestFlight, or a development-signed build run
    ///   outside Xcode) is `test`.
    /// - A provisioning profile in the bundle (ad hoc, development or
    ///   enterprise distribution; App Store builds have none) is `test`.
    /// - Anything else is `production`.
    static func classify(
        isDebugBuild: Bool,
        isSimulator: Bool,
        receiptURL: URL?,
        hasEmbeddedProvisioningProfile: Bool
    ) -> BuildEnvironment {
        if isDebugBuild || isSimulator { return .development }
        if receiptURL?.lastPathComponent == "sandboxReceipt" { return .test }
        if hasEmbeddedProvisioningProfile { return .test }
        return .production
    }
}
