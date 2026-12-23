# AppsoloNotificationService: the Notification Service Extension base class
# for Appsolo rich push notifications, as a CocoaPods pod.
#
# Separate from Appsolo on purpose: the extension target must not link
# the full SDK (memory cap). Foundation + UserNotifications only. Published
# from the public mirror https://github.com/appsolo-dev/appsolo-ios like
# Appsolo.podspec, under the same tag and version.
Pod::Spec.new do |s|
  s.name         = "AppsoloNotificationService"
  s.version      = "1.2.1"
  s.summary      = "Appsolo push — UNNotificationServiceExtension base class (image attachments, received tracking)."
  s.homepage     = "https://github.com/appsolo-dev/appsolo-ios"
  s.license      = { :type => "MIT", :file => "LICENSE" }
  s.authors      = "Appsolo"
  s.platforms    = { :ios => "15.0" }
  s.source       = { :git => "https://github.com/appsolo-dev/appsolo-ios.git", :tag => s.version.to_s }
  s.source_files = "Sources/AppsoloNotificationService/**/*.swift"
  s.swift_version = "5.9"
  s.frameworks   = "UserNotifications"
  # App extensions may only link extension-safe API.
  s.pod_target_xcconfig = { "APPLICATION_EXTENSION_API_ONLY" => "YES" }
end
