# Migrating to v4 from v3

v4 moves Android to the latest native SuprSend Android SDK and adds Swift Package Manager support on iOS. No Dart method was removed or renamed, so your v3 code still compiles. What changes is how some calls behave, mostly on Android. Following are changes in detail:

### Installation

The minimum versions stay the same: iOS 15.0 and Android `minSdk` 19. Bump the version in `pubspec.yaml`, then run `flutter pub get`.

```yaml v4
# pubspec.yaml (v4)
dependencies:
  suprsend_flutter_sdk: ^4.0.0
```

```yaml v3
# pubspec.yaml (v3)
dependencies:
  suprsend_flutter_sdk: ^3.0.0
```

On Android, v4 uses Firebase Messaging `23.0.6` or newer (v3 used `22.0.0`). If your app pins an older `firebase-messaging` in `android/app/build.gradle`, raise it.

On iOS, read [Swift Package Manager](#swift-package-manager-on-ios) below before you build. Both CocoaPods and SwiftPM apps have a step there.

<br />

### Identify user on every app launch

In v3 the Android SDK restored the signed-in user from the previous launch, so on Android it was enough to call `identify` once after login.

In v4 the user is not restored on either platform. Call `identify` after login **and on every app launch** while a user is signed in. Until it has succeeded, `isIdentified()` returns `false`, other methods return a `VALIDATION_ERROR` ("User isn't authenticated. Call identify method before performing any action"), and this device's push token isn't attached to the user.

A failed `identify` is no longer retried by later calls, so check its response.

```dart v4
// v4: after login, and again on every app launch
Future<void> identifySignedInUser() async {
  final userId = await myAuth.currentUserId(); // your app's own session
  if (userId == null) return;

  final response = await SuprSend.identify(userId, userToken: jwt);
  if (!response.isSuccess) {
    // Not retried by later calls: call identify again, e.g. when the network is back.
  }
}
```

```dart v3
// v3: on Android, once after login was enough
await SuprSend.identify(userId, userToken: jwt);
```

<br />

### Wait for calls whose order matters

In v3, calls on Android ran one at a time, in the order they were made, even without `await`.

In v4, calls run in parallel on both platforms, so a call made later can finish first. Wait for `identify` before calls that need the user, and for `reset` before identifying the next user.

```dart v4
// v4
await SuprSend.identify('user-distinct-id', userToken: jwt);
await SuprSend.track('app_opened'); // sent after identify has finished

await SuprSend.reset();
await SuprSend.identify('next-user-id', userToken: nextJwt);
```

```dart v3
// v3: this order was kept on Android without await
SuprSend.identify('user-distinct-id', userToken: jwt);
SuprSend.track('app_opened');
```

<br />

### Empty public key

`SuprSend('')` now throws an `ArgumentError` when the public key is empty or blank. In v3 an empty key failed later on Android with an uncaught `PlatformException`, and was accepted on iOS.

If your app reads the key from configuration, for example a `.env` file or `String.fromEnvironment`, make sure it is set in every build.

<br />

### Push token on Android

In v4 the Android SDK fetches this device's FCM token itself. It attaches the token to the user at `identify` and removes it on `reset()`, unless you pass `unsubscribePush: false`.

`SuprSend.user.addPush(token)` now only sends a request to add the token you pass. It no longer saves that token as this device's token, and before `identify` it returns an error instead of sending the token later. If your app calls `addPush` with the device's own FCM token, you can remove the call.

Nothing changes on iOS: `AppDelegate.swift` still passes the APNs token to the native SDK. See [iOS Push Setup](IOS_PUSH_SETUP.md).

<br />

### Swift Package Manager on iOS

The plugin now supports Swift Package Manager (SwiftPM) as well as CocoaPods, and Flutter picks one for you:

| Your app | iOS dependencies come from |
| :--- | :--- |
| Flutter 3.44+ (default) | SwiftPM |
| Flutter 3.24–3.43 with `flutter config --enable-swift-package-manager` | SwiftPM |
| Flutter below 3.44 by default, or SwiftPM turned off | CocoaPods |

**If your app builds with CocoaPods**, add one line to `ios/Podfile`. v4 needs `SuprSendSwift` 2.2.0 or newer, and CocoaPods' own registry stops at 2.0.0, so the line gets it from GitHub:

```ruby
pod 'SuprSendSwift', :git => 'https://github.com/suprsend/suprsend-swift-sdk.git', :tag => '2.2.0'
```

Put it in the `Runner` target, after `flutter_install_all_ios_pods`. If you have a Notification Service Extension, replace its `pod 'SuprSendSwift'` line with the same line; both targets must use it. Then run `pod install`. Without the line, `pod install` fails with `CocoaPods could not find compatible versions for pod "SuprSendSwift"`.

**If your app builds with SwiftPM**, the v3 plugin still came from CocoaPods, because it had no Swift package. The v4 plugin comes from SwiftPM, so:

- Don't add the line above, and remove any `pod 'SuprSendSwift'` line from the `Runner` target in `ios/Podfile`.
- If you have a Notification Service Extension that gets `pod 'SuprSendSwift'` from the Podfile, move it to the Swift package. Otherwise the build fails while linking the extension, with errors like `Undefined symbol: SuprSend.SuprSendNotificationService`. Follow Step 5 of the [iOS Push Setup](IOS_PUSH_SETUP.md).

`import SuprSendSwift` works with both package managers, so the code in `AppDelegate.swift` and in the extension doesn't change.

<br />

### Token refresh callback

`refreshUserToken` may now return `null` when a new token can't be fetched. Callbacks that return a `String` work unchanged. What changed around it:

- Errors thrown by the callback are reported to `FlutterError.onError`. In v3 they were ignored. The SDK still treats them as "no token". If your `FlutterError.onError` reports everything as a fatal crash, catch errors in the callback and return `null`.
- On iOS the SDK now stops waiting for the callback after 30 seconds and treats a blank token as no token, like Android.
- `identify` for the user who is already signed in keeps the callback when you don't pass one. In v3 it dropped the callback, so the token was no longer refreshed.
- `reset` forgets the callback of the user who logged out.

```dart v4
// v4
await SuprSend.identify(
  'user-distinct-id',
  userToken: jwt,
  refreshUserToken: (oldUserToken, tokenPayload) async {
    try {
      return await myBackend.fetchSuprSendToken();
    } catch (_) {
      return null; // no new token
    }
  },
);
```

```dart v3
// v3: had to return a String
await SuprSend.identify(
  'user-distinct-id',
  userToken: jwt,
  refreshUserToken: (oldUserToken, tokenPayload) async {
    return await myBackend.fetchSuprSendToken();
  },
);
```

<br />

### Change tenant

`changeTenant` returned nothing in v3. In v4 it returns an `SSResponse`, so you can check whether the switch succeeded. It can also copy or move this device's push token to the new tenant, and a `null` tenant clears the active tenant.

```dart v4
// v4
final response = await SuprSend.changeTenant(
  'tenant-id',
  pushTokenAction: PushTokenAction.copy, // optional, defaults to PushTokenAction.none
);
if (!response.isSuccess) {
  print('${response.errorType}: ${response.errorMessage}');
}

await SuprSend.changeTenant(null); // back to the default tenant
```

```dart v3
// v3
await SuprSend.changeTenant('tenant-id');
```

<br />

### Type changes

These need no action in most apps.

| Change in v4 | What to do |
| :--- | :--- |
| `SSRefreshUserTokenCallback` returns `Future<String?>` instead of `Future<String>`. | Nothing for the callbacks you pass. Code that calls a value of this type itself has to handle `null`. |
| `user.set`, `setOnce`, `increment`, `append`, `remove` and `unset` take an `Object` as their first parameter, so they also accept one key with its value. | Existing calls with a map or a list compile unchanged. A class that implements or extends `SuprSendUser`, such as a test fake, has to be updated. Arguments that fit neither form throw an `ArgumentError`. |
| The `SuprSendUser` constructor is deprecated. | Use `SuprSend.user`. The constructor will be removed in v5. |

<br />

### Newly added in v4

| Method | Description |
| :--- | :--- |
| `SuprSend.user.preferences` | Reads and updates the user's notification preferences, digest schedules and category properties. See [Preferences](PREFERENCES.md). |
| `SuprSend.emitter` | Delivers `preferencesUpdated` and `preferencesError` events. |
| `SuprSend.changeTenant(id, pushTokenAction: action)` | Also copies or moves this device's push token to the new tenant. |
| `SuprSend.changeTenant(null)` | Clears the active tenant. |
| `SuprSend.track(event, properties, TrackOptions(tenantId: id))` | Attributes one event to a tenant without changing the active tenant. |
| `SuprSend.user.addSlack(data)` / `removeSlack(data)` | Adds or removes a Slack channel. |
| `SuprSend.user.addMSTeams(data)` / `removeMSTeams(data)` | Adds or removes a Microsoft Teams channel. |
| `SuprSend.user.set('key', value)` | Key and value forms of `set`, `setOnce`, `increment`, `append` and `remove`, and `unset('key')` for a single key. See [Events and User methods](EVENTS_AND_USER_METHODS.md). |

<br />

After migrating please test all library methods to see if everything is working properly. If you face any issue in migration process please reach out to us on our [slack community](https://join.slack.com/t/suprsendcommunity/shared_invite/zt-3932rw936-XNWY1RC8bsffh4if4ZyoXQ) or drop an email to us on [support@suprsend.com](mailto:support@suprsend.com)
