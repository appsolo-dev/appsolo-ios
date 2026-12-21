# Appsolo

The native iOS SDK of [Swiss-Knife](https://swiss.remneys.com): subscriptions and
in-app purchases over StoreKit 2, analytics, crash reporting, performance and
push notifications, with no third-party dependencies.

This repository is generated from the SDK's sources for each release and holds
exactly the Swift package and its two podspecs. Changes
made here are overwritten by the next release. React Native apps do not need
it: `@appsolodev/react-native-sdk` on npm carries the same sources.

## Install with Swift Package Manager

In Xcode: File > Add Package Dependencies, enter
`https://github.com/appsolo-dev/appsolo-ios` and choose "Up to Next Major Version" from
`1.2.0`. Add the `Appsolo` library to your app target.

In a `Package.swift`:

```swift
dependencies: [
  .package(url: "https://github.com/appsolo-dev/appsolo-ios", from: "1.2.0"),
],
targets: [
  .target(
    name: "YourApp",
    dependencies: [.product(name: "Appsolo", package: "appsolo-ios")]
  ),
]
```

Requires iOS 15 or newer and Swift 5.9 (Xcode 15) or newer. Releases are tagged
with their version (`1.2.0`, no "v").

## Install with CocoaPods

The repository carries both podspecs at each release tag. In your `Podfile`:

```ruby
platform :ios, "15.0"
use_frameworks!

target "YourApp" do
  pod "Appsolo", :git => "https://github.com/appsolo-dev/appsolo-ios.git", :tag => "1.2.0"
end

# Only for a Notification Service Extension (see Rich push notifications):
target "YourNotificationService" do
  pod "AppsoloNotificationService", :git => "https://github.com/appsolo-dev/appsolo-ios.git", :tag => "1.2.0"
end
```

## Configure and sell

```swift
import Appsolo

// Once, at launch (for example in application(_:didFinishLaunchingWithOptions:)).
Appsolo.configure(
  apiKey: "YOUR_SDK_KEY",
  proxyURL: "https://your-appsolo-host"
)

// The offering configured for this app, and a purchase.
let offerings = try await Appsolo.getOfferings()
if let package = offerings.current?.availablePackages.first {
  let result = try await Appsolo.purchasePackage(package)
  let isPro = result.customerInfo.entitlements.active["pro"] != nil
}

// Entitlement changes (renewals, refunds, restores) as they happen.
Task {
  for await info in Appsolo.customerInfoStream {
    // update your UI from info.entitlements.active
  }
}
```

`apiKey` is your app's SDK key and `proxyURL` is the address of your
Swiss-Knife server. If your app already uses another in-app purchase library,
call `Appsolo.configureCore(apiKey:proxyURL:)` instead of `configure`: it
sets up identity, attribution and analytics without observing StoreKit
transactions.

## Rich push notifications

`AppsoloNotificationService` is a second product of this package: the base
class for a Notification Service Extension that downloads the notification's
image and records its delivery. It does not link `Appsolo`, so the
extension stays within its memory limit. Add the product to the extension target
only, then subclass it:

```swift
import AppsoloNotificationService

final class NotificationService: AppsoloNotificationServiceExtension {
  // Optional: also record `received` for deliveries the app never sees.
  override var trackingConfiguration: TrackingConfiguration? {
    .init(apiKey: "YOUR_SDK_KEY", baseURL: URL(string: "https://your-appsolo-host")!)
  }
}
```

## License

MIT, see [LICENSE](LICENSE).
