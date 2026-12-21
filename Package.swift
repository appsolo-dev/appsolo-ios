// swift-tools-version:5.9
// Appsolo 1.2.0. Generated from the Appsolo SDK sources: this
// repository is a mirror, and every release replaces its contents.
import PackageDescription

/// Where the vendored KSCrash sources find their own headers.
let kscrashHeaderSearchPaths = [
  "KSCrash/KSCrashCore/include",
  "KSCrash/KSCrashRecordingCore/include",
  "KSCrash/KSCrashRecording/include",
  "KSCrash/KSCrashRecording",
  "KSCrash/KSCrashRecording/Monitors",
]

let package = Package(
  name: "Appsolo",
  // iOS 15 is the SDK's floor (StoreKit 2). macOS 12 lets `swift build` compile
  // the package on a Mac; the SDK is meant for iOS apps.
  platforms: [.iOS(.v15), .macOS(.v12)],
  products: [
    .library(name: "Appsolo", targets: ["Appsolo"]),
    // The Notification Service Extension base class. A separate product, so the
    // extension target links only this (no Appsolo, no StoreKit).
    .library(name: "AppsoloNotificationService", targets: ["AppsoloNotificationService"]),
  ],
  dependencies: [],
  targets: [
    .target(
      name: "Appsolo",
      dependencies: ["AppsoloKSCrash"],
      path: "Sources/Appsolo",
      resources: [.copy("PrivacyInfo.xcprivacy")]
    ),
    // The crash engine: a namespaced source copy of KSCrash (MIT, see
    // Sources/AppsoloKSCrash/KSCrash/VENDORED.md) behind a small C bridge.
    // Only the bridge header is public.
    .target(
      name: "AppsoloKSCrash",
      dependencies: [],
      path: "Sources/AppsoloKSCrash",
      exclude: ["KSCrash/LICENSE", "KSCrash/VENDORED.md"],
      cSettings: kscrashHeaderSearchPaths.map { .headerSearchPath($0) },
      cxxSettings: kscrashHeaderSearchPaths.map { .headerSearchPath($0) },
      linkerSettings: [.linkedLibrary("c++")]
    ),
    .target(
      name: "AppsoloNotificationService",
      dependencies: [],
      path: "Sources/AppsoloNotificationService"
    ),
  ]
)
