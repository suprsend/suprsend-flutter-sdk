#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint suprsend_flutter_sdk.podspec` to validate before publishing.
#
# Used by Flutter when the app builds iOS dependencies with CocoaPods (Flutter
# < 3.44, or SwiftPM turned off). SwiftPM uses suprsend_flutter_sdk/Package.swift.
#
Pod::Spec.new do |s|
  s.name             = 'suprsend_flutter_sdk'
  s.version          = '4.0.0'
  s.summary          = 'SuprSend Flutter SDK.'
  s.description      = <<-DESC
Flutter wrapper around the native SuprSend SDKs for user identification, event
tracking, user channels and push notifications.
                       DESC
  s.homepage         = 'https://www.suprsend.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'SuprSend' => 'tech@suprsend.com' }
  s.source           = { :path => '.' }
  s.source_files = 'suprsend_flutter_sdk/Sources/suprsend_flutter_sdk/**/*.swift'
  s.resource_bundles = {
    'suprsend_flutter_sdk_privacy' => ['suprsend_flutter_sdk/Sources/suprsend_flutter_sdk/PrivacyInfo.xcprivacy']
  }
  s.dependency 'Flutter'
  # CocoaPods trunk is read-only since 2 Dec 2026 and its newest SuprSendSwift is
  # 2.0.0, while SwiftPM (Package.swift) resolves the latest 2.x. The plugin's
  # Swift code must compile against both (e.g. `changeTenant` is sync in 2.0.0,
  # async from 2.1.0). Apps can pin a newer 2.x in their Podfile with
  # `pod 'SuprSendSwift', :git => ..., :tag => ...`.
  s.dependency 'SuprSendSwift', '~> 2.0'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
