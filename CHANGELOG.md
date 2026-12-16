# Changelog

## 3.1.0

### Added

- Preferences: `SuprSend.user.preferences` reads and updates category, channel and
  overall channel preferences, digest schedules and category properties.
  `SuprSend.emitter` delivers `preferencesUpdated` and `preferencesError` events.
  See [Preferences](doc/PREFERENCES.md). On iOS this needs Swift Package Manager;
  with CocoaPods the methods return an `UNSUPPORTED_ACTION` error.
- `SuprSend.changeTenant` takes an optional `pushTokenAction` (`copy` / `move`)
  that also attaches this device's push token to the new tenant, and now returns
  an `SSResponse`. On iOS, `copy` and `move` need Swift Package Manager.
- `SuprSend.changeTenant(null)` (or `''`) clears the active tenant, so later
  calls use the default tenant. On iOS this needs Swift Package Manager with
  SuprSendSwift 2.1.3+; with CocoaPods it returns an `UNSUPPORTED_ACTION` error.
- `SuprSend.track` takes an optional `TrackOptions(tenantId: ...)` that attributes
  one event to a tenant.
- `user.addSlack`, `user.removeSlack`, `user.addMSTeams` and `user.removeMSTeams`.
- An iOS privacy manifest (`PrivacyInfo.xcprivacy`) for the plugin, with both
  Swift Package Manager and CocoaPods.
- API documentation for every public class and method.

### Changed

- Android now uses the native SDK `com.suprsend:native` `3.0.0`.
- Call `SuprSend.identify` on every app launch. The Android SDK no longer
  restores the user between launches, which matches iOS.
- On Android the SDK attaches this device's FCM token at `identify` by itself.
  `user.addPush` only sends a request to add the token you pass.
- On Android, Firebase Messaging `23.0.6` or newer is used.
- `SuprSend('')` (an empty public key) throws an `ArgumentError`. On Android it
  used to fail later with an uncaught `PlatformException`, and on iOS it was
  accepted. If the native SDK fails to configure, the error is reported to
  `FlutterError.onError` instead of escaping as an unhandled async error.
- `refreshUserToken` may return `null` when no new token can be fetched.
  Existing callbacks that return `Future<String>` still work. Errors thrown by
  the callback are reported to `FlutterError.onError` instead of being
  ignored, and the SDK still treats them as "no token".
- On iOS, the SDK stops waiting for `refreshUserToken` after 30 seconds and
  treats a blank token as no token, like Android.
- `reset` forgets the `refreshUserToken` callback of the previous user, once
  the logout has finished.
- `identify` for the user who is already signed in keeps the `refreshUserToken`
  callback when none is passed, like the native SDKs. It used to drop it, so
  the token was no longer refreshed after a token update.
- `user.addPush` and `user.removePush` pick the platform with
  `defaultTargetPlatform` instead of `dart:io`, so the package no longer
  imports `dart:io`.

### Deprecated

- The `SuprSendUser` constructor. Use `SuprSend.user`; the constructor will be
  removed in 4.0.0.

### iOS package managers

- Added Swift Package Manager support for iOS. Flutter uses it by default from
  3.44, and from 3.24 when SwiftPM is turned on. CocoaPods is still supported,
  so apps on any supported Flutter version build without changes.
- With SwiftPM, the plugin depends on `suprsend-swift-sdk` `2.1.3`+. With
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
  (2.1.0+) native `changeTenant` API. With CocoaPods and a pinned 2.1.x it
  returns the native error instead of always reporting success, and with
  CocoaPods an empty tenant returns `UNSUPPORTED_ACTION` instead of being saved
  as `""`.
- With SwiftPM, `user.increment` sends values at full precision. It used to
  round them to a 32-bit `Float` (about 7 significant digits, so `123456789`
  became `123456790`). With CocoaPods, SuprSendSwift 2.0.0 accepts only `Float`,
  so values are still rounded.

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
