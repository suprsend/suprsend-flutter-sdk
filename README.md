# SuprSend Flutter SDK

This SDK is used to integrate SuprSend features like Mobile Push and Preferences in to your Flutter application.

> 📘 This is v4 of suprsend_flutter_sdk
>
> - Upgrading from v3? Please refer the migration guide [here](doc/MIGRATION_FROM_V3.md).
> - Upgrading from v2? Follow the [v2 to v3 migration guide](doc/MIGRATION_FROM_V2.md) first, then the v3 to v4 guide above.
> - Documentation for v2 of this sdk is available [here](https://github.com/suprsend/suprsend-flutter-sdk-old/blob/main/README.md)

## Documentation

| Guide | What it covers |
| :--- | :--- |
| This page | Installation, creating the client, authenticating users, tenants and responses. |
| [Events and User methods](doc/EVENTS_AND_USER_METHODS.md) | `track`, user channels (email, SMS, WhatsApp, Slack, MS Teams, push) and user properties. |
| [Preferences](doc/PREFERENCES.md) | Reading and updating notification preferences, digest schedules and category properties. |
| [Android Push Setup (FCM)](doc/ANDROID_PUSH_SETUP.md) | Firebase setup and the SuprSend messaging service. |
| [iOS Push Setup (APNs)](doc/IOS_PUSH_SETUP.md) | Capabilities, `AppDelegate` and the Notification Service Extension. |
| [Migrating from v3](doc/MIGRATION_FROM_V3.md) | Changes between v3 and v4 of this SDK. |
| [Migrating from v2](doc/MIGRATION_FROM_V2.md) | Changes between v2 and v3 of this SDK. |
| [Changelog](CHANGELOG.md) | What changed in each release. |

The [example app](example/) shows these methods in a working app.

## Installation

Add the SDK to your `pubspec.yaml`:

```yaml
dependencies:
  suprsend_flutter_sdk: ^4.0.0
```

```sh
flutter pub get
```

**Requirements:** iOS 15.0+, Android minSdk 19.

### iOS

The plugin supports both Swift Package Manager (SwiftPM) and CocoaPods. Flutter picks one for you:

| Your app | iOS dependencies come from |
| --- | --- |
| Flutter 3.44+ (default) | SwiftPM |
| Flutter 3.24–3.43 with `flutter config --enable-swift-package-manager` | SwiftPM |
| Flutter below 3.44 by default, or SwiftPM turned off | CocoaPods |

[Preferences](doc/PREFERENCES.md), `changeTenant`'s `pushTokenAction`, clearing the tenant with `changeTenant(null)` and `user.setLocation` need SwiftPM on iOS. With CocoaPods they return an `UNSUPPORTED_ACTION` error.

In both cases, set the iOS deployment target to 15.0. That's `platform :ios, '15.0'` in `ios/Podfile` for CocoaPods, or the Runner target's **Minimum Deployments** in Xcode for SwiftPM. `import SuprSendSwift` works the same in `AppDelegate.swift` and in a Notification Service Extension with either.

**CocoaPods:** run `pod install` as usual. CocoaPods trunk is read-only and its newest `SuprSendSwift` is `2.0.0`. To get newer native SDK fixes, pin a release from GitHub in your `ios/Podfile`. Put the pin in the `Runner` target and in your Notification Service Extension target, if you have one:

```ruby
target 'Runner' do
  use_frameworks!
  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
  pod 'SuprSendSwift', :git => 'https://github.com/suprsend/suprsend-swift-sdk.git', :tag => '2.2.0'
end
```

**SwiftPM:** nothing to add for the app itself. Flutter fetches `suprsend-swift-sdk` 2.2.0 or newer. If an existing app switches to SwiftPM, for example by upgrading to Flutter 3.44+:

- Remove any `pod 'SuprSendSwift'` line from the `Runner` target in `ios/Podfile`.
- If you have a Notification Service Extension that gets `pod 'SuprSendSwift'` from the Podfile, move it to the Swift package (Step 5 of the [iOS push setup](doc/IOS_PUSH_SETUP.md)). Otherwise the build fails while linking the extension, with errors like `Undefined symbol: SuprSend.SuprSendNotificationService`. The extension's code doesn't change.

## Integration Steps

### Step 1: Create Client Instance

Initialize the SuprSend client inside `main`. All the methods of SuprSend SDK can be accessed only after creating instance.

```dart
import 'package:suprsend_flutter_sdk/suprsend_flutter_sdk.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  SuprSend('YOUR_PUBLIC_KEY');

  runApp(const MyApp());
}
```

| Parameter    | Description                                                                                      |
| ------------ | ------------------------------------------------------------------------------------------------ |
| `publicKey*` | **Required.** Your workspace public key from the SuprSend dashboard (**ApiKeys → Public Keys**). An empty key throws an `ArgumentError`. |
| `host`       | Optional. Custom SuprSend API host; only needed for self-hosted or region-specific setups.       |
| `appName`    | Optional. Your app's name, sent with requests to identify the app.                               |
| `appVersion` | Optional. Your app's version, sent with requests together with `appName`.                        |

### Step 2: Authenticate User

Authenticate user so that all the actions performed after authenticating will be w.r.t that user. This is mandatory step and need to be called before using any other method. Call it after login and again on every app launch: the SDK doesn't restore the user between launches.

```dart
await SuprSend.identify(
  'user-distinct-id',
  userToken: jwt, // only needed in production environments for security
  tenantId: 'tenant-id', // only needed in multi-tenant workspaces
  refreshUserToken: (oldUserToken, tokenPayload) async {
    return await myBackend.fetchSuprSendToken();
  },
);
```

| Properties       | Description                                                                                                                                                                                                                               |
| :--------------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| distinctId\*     | Unique identifier to identify a user across platform.                                                                                                                                                                                     |
| userToken        | Mandatory when enhanced security mode is on. This is ES256 JWT token generated in your server-side. Refer [docs](https://docs.suprsend.com/docs/client-authentication#enhanced-security-mode-with-signed-user-token) to create userToken. |
| tenantId         | Needed only when your workspace has multiple tenants/brands. Scopes the identified users activity to that tenant. Its value must match `scope.tenant_id` in the `userToken` payload, else it raises a scoping error.                      |
| refreshUserToken | This function is called by SDK internally to get new userToken when existing user token is expired. The returned string is used as the new userToken. Return `null` if a new token can't be fetched. Errors it throws are reported to `FlutterError.onError`. |

Wait for `identify` to finish before calling other methods. Until it has succeeded they return a `VALIDATION_ERROR`, because no user is authenticated. `identify` returns an [`SSResponse`](#api-response), so you can check whether it succeeded.

To check the current user at any time:

```dart
final bool identified = await SuprSend.isIdentified();
final bool hasToken = await SuprSend.isIdentified(checkUserToken: true); // also needs a userToken
final String? distinctId = await SuprSend.getDistinctId(); // null when no user is identified
```

### Step 3: Reset User

This will remove user data from SuprSend instance similar to logout action. Wait for it to finish before identifying the next user.

```dart
await SuprSend.reset();

// Keep this device's push token on the user, so they still get push after logout.
await SuprSend.reset(unsubscribePush: false);
```

| Parameter       | Description                                                                                                                                 |
| :-------------- | :------------------------------------------------------------------------------------------------------------------------------------------ |
| unsubscribePush | Defaults to `true`: this device's push token is removed from the user before logout, so the device stops getting that user's notifications. |

## Change active tenant

Use the below method to switch the active tenant of identified user.

```dart
final response = await SuprSend.changeTenant(
  'tenant-id',
  pushTokenAction: PushTokenAction.copy, // optional, defaults to PushTokenAction.none
);
```

| Parameter         | Description                                                                                                                                                                                      |
| :---------------- | :----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| tenantId\*        | Tenant to switch to. Later events and preference calls use it. Pass `null` or `''` to clear the active tenant, so later calls use the default tenant. On iOS, clearing needs SwiftPM (SuprSendSwift 2.2.0+); with CocoaPods it returns an `UNSUPPORTED_ACTION` error. |
| pushTokenAction   | What happens to this device's push token. `none` leaves it on the current tenant, `copy` also attaches it to the new tenant, `move` moves it there. If attaching fails, the previous tenant is restored and the error is returned. On iOS, `copy` and `move` need SwiftPM. |

## Track events

```dart
await SuprSend.track('product_viewed', {'product_id': 'p-42'});

// Attribute one event to a tenant without changing the active tenant.
await SuprSend.track('invoice_paid', {'amount': 120}, const TrackOptions(tenantId: 'acme'));
```

## Update user profile

Set the user's channels, properties, language and timezone with `SuprSend.user`:

```dart
await SuprSend.user.addEmail('user@example.com');
await SuprSend.user.addSMS('+15555550100');

await SuprSend.user.set('name', 'John Doe');
await SuprSend.user.set({'plan': 'pro', 'designation': 'manager'});
await SuprSend.user.increment('login_count', 1);
await SuprSend.user.unset('plan');

await SuprSend.user.setPreferredLanguage('en');
await SuprSend.user.setTimezone('America/Bogota');
```

See [Events and User methods](doc/EVENTS_AND_USER_METHODS.md) for every method, including Slack, MS Teams, `setOnce`, `append`, `remove` and `setLocation`.

## Preferences

Let users choose which notifications they receive, per category and per channel:

```dart
final response = await SuprSend.user.preferences.getPreferences();
await SuprSend.user.preferences.updateCategoryPreference('newsletter', PreferenceOptions.optOut);

SuprSend.emitter.on(SSEmitterEvent.preferencesUpdated, (response) {
  // response.body is the full, current preference data.
});
```

See [Preferences](doc/PREFERENCES.md) for the full API. On iOS, preferences need SwiftPM.

## Push Notifications

Push is configured natively on each platform. Follow the platform-specific guide:

- [iOS Push Setup (APNs)](doc/IOS_PUSH_SETUP.md)
- [Android Push Setup (FCM)](doc/ANDROID_PUSH_SETUP.md)

## Logging

Add below code in `main` below the SuprSend instance creation to see logs for debugging.

```dart
await SuprSend.enableLogging();
```

## API Response

SuprSend SDK methods that send a request return an `SSResponse`. Use it to check whether a call succeeded and to read error details when it didn't.

```dart
final response = await SuprSend.user.addEmail('user@example.com');
if (response.isSuccess) {
  // handle success
} else {
  print('${response.errorType}: ${response.errorMessage}');
}
```

| Property     | Description                                                      |
| :----------- | :--------------------------------------------------------------- |
| status       | `"success"` or `"error"`.                                        |
| isSuccess    | `true` when the call succeeded (convenience getter over status). |
| statusCode   | HTTP status code, when available.                                |
| errorType    | Error category when the call failed. See the table below.        |
| errorMessage | Human-readable error message.                                    |

Preference methods return a subclass of `SSResponse` that also has a typed `body`. See [Preferences](doc/PREFERENCES.md).

| errorType            | Meaning                                                                                                                              |
| :------------------- | :----------------------------------------------------------------------------------------------------------------------------------- |
| `VALIDATION_ERROR`   | A check failed in the SDK or on the server, and nothing changed. Includes calls made before `identify`.                               |
| `NETWORK_ERROR`      | No reply arrived, for example when the device is offline or the request timed out.                                                    |
| `TOKEN_INVALID`      | The `userToken` is malformed, or the server rejected it.                                                                              |
| `TOKEN_EXPIRED`      | The `userToken` has expired.                                                                                                          |
| `PERMISSION_DENIED`  | The server refused the request.                                                                                                       |
| `NOT_FOUND`          | The server didn't find the resource.                                                                                                  |
| `UNSUPPORTED_ACTION` | The action isn't supported. On iOS with CocoaPods, preferences and some `changeTenant` options return it (see [iOS](#ios)).            |
| `UNKNOWN_ERROR`      | Anything else, including an unexpected error in the SDK.                                                                              |

`errorType` and `errorMessage` can be `null` when the server gives no reason.

SDK methods report failures in the returned `SSResponse` instead of throwing. Two mistakes in the calling code throw instead:

- `SuprSend('')` throws an `ArgumentError` when the public key is empty.
- The user property methods (`set`, `setOnce`, `increment`, `append`, `remove`, `unset`) throw an `ArgumentError` when their arguments have the wrong shape, for example a key without a value.
