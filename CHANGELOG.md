# Changelog

## 3.1.0

- Added Swift Package Manager support for iOS. Flutter uses it by default from
  3.44, and from 3.24 when SwiftPM is turned on. CocoaPods is still supported,
  so apps on any supported Flutter version build without changes.
- With SwiftPM, the plugin depends on `suprsend-swift-sdk` `2.1.2`+. With
  CocoaPods it still resolves `SuprSendSwift` from CocoaPods trunk, which is now
  read-only and stops at `2.0.0`. To get newer native fixes, pin a tag in your
  Podfile (see [iOS installation](README.md#ios)).
- `import SuprSendSwift` in `AppDelegate.swift` and the Notification Service
  Extension works with both package managers.
- If your app builds with SwiftPM and your Notification Service Extension gets
  `pod 'SuprSendSwift'` from the Podfile, move the extension to the Swift
  package. Otherwise linking the extension fails with `Undefined symbol:
  SuprSend.SuprSendNotificationService`. See Step 5 of the
  [iOS push setup](doc/IOS_PUSH_SETUP.md).
- `changeTenant` on iOS now works with both the synchronous (2.0.0) and async
  (2.1.0+) native `changeTenant` API.

## 3.0.0

First release of v3, rewritten on top of the latest native SuprSend Android and
iOS SDKs. This version has breaking changes — refer the
[migration guide](doc/MIGRATION_FROM_V2.md) to upgrade from v2.

- Authentication changed from workspace key + secret to public API key and signed
  user token (`SuprSend.identify(distinctId, userToken: jwt)`), with
  `refreshUserToken` callback support.
- SDK is now initialized from Dart in `main` instead of `SSApi.init` (Android)
  and `SuprSendSDKConfiguration` (iOS).
- Renamed the `suprsend` class to `SuprSend`, exported from a single
  `suprsend_flutter_sdk.dart` library.
- All methods are now awaitable and return `SSResponse` with status, status code
  and error details.
- Added multi-tenant support: `tenantId` in `identify` and `SuprSend.changeTenant`.
- Added `isIdentified`, `getDistinctId`, `enableLogging`, `user.setPreferredLanguage`
  and `user.setTimezone`.
- Renamed user channel methods to `add*` / `remove*` (`addEmail`, `removeEmail`,
  `addSMS`, `removeSMS`, `addWhatsapp`, `removeWhatsapp`) and push methods to
  `user.addPush` / `user.removePush`.
- Removed `purchaseMade`, `setSuperProperties`, `unSetSuperProperty`, `flush`,
  `setLogLevel`, `LogLevels` and `showNotification`.
- Minimum supported versions are now iOS 15.0 and Android `minSdk` 19.
