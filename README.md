# SuprSend Flutter SDK

This SDK is used to integrate SuprSend features like Mobile Push, Preferences and InApp feed in to your Flutter application.

> 📘 This is v3 of suprsend_flutter_sdk
>
> - Documentation for v2 of this sdk is available [here](https://github.com/suprsend/suprsend-flutter-sdk-old/blob/main/README.md)
> - Please refer migration guide [here](doc/MIGRATION_FROM_V2.md).

## Installation

Add the SDK to your `pubspec.yaml`:

```yaml
dependencies:
  suprsend_flutter_sdk: ^3.0.0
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

In both cases, set the iOS deployment target to 15.0. That's `platform :ios, '15.0'` in `ios/Podfile` for CocoaPods, or the Runner target's **Minimum Deployments** in Xcode for SwiftPM. `import SuprSendSwift` works the same in `AppDelegate.swift` and in a Notification Service Extension with either.

**CocoaPods:** run `pod install` as usual. CocoaPods trunk is read-only and its newest `SuprSendSwift` is `2.0.0`. To get newer native SDK fixes, pin a release from GitHub in your `ios/Podfile`. Put the pin in the `Runner` target and in your Notification Service Extension target, if you have one:

```ruby
target 'Runner' do
  use_frameworks!
  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
  pod 'SuprSendSwift', :git => 'https://github.com/suprsend/suprsend-swift-sdk.git', :tag => '2.1.2'
end
```

**SwiftPM:** nothing to add for the app itself. Flutter fetches `suprsend-swift-sdk` 2.1.2 or newer. If an existing app switches to SwiftPM, for example by upgrading to Flutter 3.44+:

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
| `publicKey*` | **Required.** Your workspace public key from the SuprSend dashboard (**ApiKeys → Public Keys**). |
| `host`       | Optional. Custom SuprSend API host; only needed for self-hosted or region-specific setups.       |

### Step 2: Authenticate User

Authenticate user so that all the actions performed after authenticating will be w.r.t that user. This is mandatory step and need to be called before using any other method. This is usually performed after successful login and on reload of page to re-authenticate user (can be changed based on your requirement).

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
| refreshUserToken | This function is called by SDK internally to get new userToken when existing user token is expired. The returned string is used as the new userToken.                                                                                     |

### Step 3: Reset User

This will remove user data from SuprSend instance similar to logout action.

```dart
await SuprSend.reset();
```

## Change active tenant

Use the below method to switch the active tenant of identified user.

```dart
await SuprSend.changeTenant('tenant-id');
```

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

All SuprSend SDK methods returns `SSResponse`. Use it to check whether a call succeeded and to read error details when it didn't.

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
| errorType    | Error category, e.g. `VALIDATION_ERROR`, `NETWORK_ERROR`.        |
| errorMessage | Human-readable error message.                                    |
