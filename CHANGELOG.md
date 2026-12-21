# Changelog

## 4.0.0

This version has breaking changes. Refer the
[migration guide](doc/MIGRATION_FROM_V3.md) to upgrade from v3.

### Breaking changes

Android now uses the native SDK 3.1.0, and iOS can build with Swift Package
Manager. No method was removed or renamed, but these behave differently than
in 3.0.0:

- **Call `SuprSend.identify` on every app launch.** On Android the SDK used to
  restore the signed-in user from the previous launch. It no longer does, which
  matches iOS. If your app calls `identify` only at login, then after a restart
  `isIdentified()` is `false`, other calls return a `VALIDATION_ERROR` ("User
  isn't authenticated") and the push token isn't attached. Call `identify` at
  startup when a user is signed in. A failed `identify` is not retried by later
  calls, so check its response.
- **`await` calls whose order matters.** On Android, calls used to run one at a
  time, in the order they were made. They now run in parallel, as on iOS. Wait
  for `identify` before calls that need the user, and for `reset` before the
  next `identify`.
- **`SuprSend('')` throws an `ArgumentError`** for an empty or blank public key.
  On Android it used to fail later with an uncaught `PlatformException`, and on
  iOS it was accepted.
- **On Android, `user.addPush` only sends the token you pass.** It no longer
  saves that token as this device's token, and before `identify` it returns an
  error instead of sending the token later. The SDK attaches this device's FCM
  token at `identify` by itself, so most apps can remove the call.
- **iOS apps that build with CocoaPods must add one line to `ios/Podfile`.**
  The plugin needs `SuprSendSwift` 2.2.0+, which CocoaPods' own registry doesn't
  have, so the Podfile gets it from GitHub. Without the line `pod install`
  fails. See [iOS package managers](#ios-package-managers).
- **iOS apps that build with Swift Package Manager and have a Notification
  Service Extension must move the extension to the Swift package.** The plugin
  now supports SwiftPM, so Flutter 3.44+ (or 3.24+ with SwiftPM turned on) uses
  it instead of CocoaPods. An extension that still gets `pod 'SuprSendSwift'`
  fails to link. See [iOS package managers](#ios-package-managers).
- **On Android, Firebase Messaging `23.0.6` or newer is used.** If your app pins
  an older `firebase-messaging`, raise it.

These type changes need no action in most apps:

- `SSRefreshUserTokenCallback` returns `Future<String?>` instead of
  `Future<String>`. Callbacks that return `Future<String>` still work. Code that
  calls a value of this type itself has to handle `null`.
- `user.set`, `setOnce`, `increment`, `append`, `remove` and `unset` take an
  `Object` as their first parameter. Existing calls with a map or a list compile
  unchanged. A class that implements or extends `SuprSendUser`, such as a test
  fake, has to be updated.

### Added

- Preferences: `SuprSend.user.preferences` reads and updates category, channel and
  overall channel preferences, digest schedules and category properties.
  `SuprSend.emitter` delivers `preferencesUpdated` and `preferencesError` events.
  See [Preferences](doc/PREFERENCES.md).
- `SuprSend.changeTenant` takes an optional `pushTokenAction` (`copy` / `move`)
  that also attaches this device's push token to the new tenant, and now returns
  an `SSResponse`.
- `SuprSend.changeTenant(null)` (or `''`) clears the active tenant, so later
  calls use the default tenant.
- `SuprSend.track` takes an optional `TrackOptions(tenantId: ...)` that attributes
  one event to a tenant.
- `user.setLocation(UserLocation(...))` sends the user's location for the
  active tenant, with an optional `LocationPermission` and precision.
- `SuprSend.push.handleMessage(message.data)` shows and tracks a SuprSend push
  that an Android app received in Dart with the `firebase_messaging` plugin, and
  `SuprSend.push.isSuprSendMessage` tells whether a message is from SuprSend.
  See [Android push setup](doc/ANDROID_PUSH_SETUP.md#use-the-firebase_messaging-plugin).
- `user.addSlack`, `user.removeSlack`, `user.addMSTeams` and `user.removeMSTeams`.
- `user.set`, `setOnce`, `increment`, `append` and `remove` also take one key
  with its value, for example `user.set('name', 'Jane')`. `user.unset` also
  takes a single key: `user.unset('plan')`. Arguments that fit neither form
  throw an `ArgumentError`.
- An iOS privacy manifest (`PrivacyInfo.xcprivacy`) for the plugin, with both
  Swift Package Manager and CocoaPods.
- API documentation for every public class and method, and a guide to
  [events and user methods](doc/EVENTS_AND_USER_METHODS.md).

### Changed

- Android now uses the native SDK `com.suprsend:native` `3.1.0`.
- If the native SDK fails to configure, the error is reported to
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
  removed in 5.0.0.

### iOS package managers

- Added Swift Package Manager support for iOS. Flutter uses it by default from
  3.44, and from 3.24 when SwiftPM is turned on. CocoaPods is still supported.
- iOS now uses the native SDK `SuprSendSwift` `2.2.0`+ with both package
  managers, so every feature works with both. SwiftPM fetches it by itself.
  With CocoaPods, add this line to the `Runner` target in `ios/Podfile`, and to
  the Notification Service Extension target if you have one:

  ```ruby
  pod 'SuprSendSwift', :git => 'https://github.com/suprsend/suprsend-swift-sdk.git', :tag => '2.2.0'
  ```

  See [iOS installation](README.md#ios).
- `import SuprSendSwift` in `AppDelegate.swift` and the Notification Service
  Extension works with both package managers.
- If your app builds with SwiftPM and your Notification Service Extension gets
  `pod 'SuprSendSwift'` from the Podfile, move the extension to the Swift
  package. Otherwise linking the extension fails with `Undefined symbol:
  SuprSend.SuprSendNotificationService`. See Step 5 of the
  [iOS push setup](doc/IOS_PUSH_SETUP.md).
- `changeTenant` on iOS returns the native error instead of always reporting
  success.
- `user.increment` on iOS sends values at full precision. It used to round them
  to a 32-bit `Float` (about 7 significant digits, so `123456789` became
  `123456790`).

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
