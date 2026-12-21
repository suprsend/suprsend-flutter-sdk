# Android Push Setup (FCM Push)

### Prerequisites

- [Integration of SuprSend Flutter SDK](../README.md#integration-steps)
- Configuring Android vendor form in SuprSend Dashboard

> **Tip:**
> Example can be found in the
> [`example/`](https://github.com/suprsend/suprsend-flutter-sdk/tree/main/example)
> app.

## Step 1: Create a Firebase project in the firebase console

Create a Firebase project (or reuse an existing one) in the
[Firebase console](https://console.firebase.google.com/) and register your
Android app using its `applicationId` (the same value as `applicationId` in
`android/app/build.gradle`).

## Step 2: Adding google-services.json to your project

Download the **`google-services.json`** file for your registered Android app from
the Firebase console and place it in your app module:

```
android/app/google-services.json
```

## Step 3: Adding Firebase dependencies and plugins

Depending on your project, use either the **Groovy** (`*.gradle`) or **Kotlin
DSL** (`*.gradle.kts`) snippets below.

**1. Declare the Google Services Gradle plugin** in `settings.gradle` (top-level,
`apply false`). Add it to your existing `plugins { }` block:

```groovy
// Groovy — android/settings.gradle
plugins {
    // ...
    id "com.google.gms.google-services" version "4.3.13" apply false // or latest version
}

// Kotlin DSL — android/settings.gradle.kts
plugins {
    // ...
    id("com.google.gms.google-services") version "4.3.13" apply false // or latest version
}
```

**2. Apply the plugin** in your app module. Add it to the existing `plugins { }`
block:

```groovy
// Groovy — android/app/build.gradle
plugins {
    // ...
    id "com.google.gms.google-services"
}

// Kotlin DSL — android/app/build.gradle.kts
plugins {
    // ...
    id("com.google.gms.google-services")
}
```

**3. Add the Firebase Messaging dependency** in your app module.

```groovy
// Groovy — android/app/build.gradle
dependencies {
    implementation "com.google.firebase:firebase-messaging:23.0.6" // or latest version
}

// Kotlin DSL — android/app/build.gradle.kts
dependencies {
    implementation("com.google.firebase:firebase-messaging:23.0.6") // or latest version
}
```

## Step 4: Implementing push

### Use SuprSend Background service (Recommended)

This is simplest way to implement push and everything is handled by suprsend background service like Token generating, attaching it to user, showing notification and tracking analytics. Register the SDK's messaging service inside the `<application>` tag of
`android/app/src/main/AndroidManifest.xml`:

```xml
<service
    android:name="app.suprsend.fcm.SSFirebaseMessagingService"
    android:enabled="true"
    android:exported="false">
    <intent-filter>
        <action android:name="com.google.firebase.MESSAGING_EVENT" />
    </intent-filter>
</service>
```

The SDK fetches this device's FCM token itself and keeps it up to date. It attaches the token to the user at `SuprSend.identify`, and removes it on `SuprSend.reset()` (unless you pass `unsubscribePush: false`). With `SuprSend.changeTenant(..., pushTokenAction: PushTokenAction.copy)` or `PushTokenAction.move` it also attaches the token to the new tenant. You don't need to call `SuprSend.user.addPush` on Android: it only sends a request to add the token you pass.

### Use the firebase_messaging plugin

Use this when your app already receives FCM messages in Dart with the
[`firebase_messaging`](https://pub.dev/packages/firebase_messaging) plugin. You
pass each message to `SuprSend.push.handleMessage`, and the SDK shows the
notification and tracks delivery, clicks and dismissals.

**1. Remove the SuprSend messaging service**, so a push isn't shown twice. Add
this inside the `<application>` tag of `android/app/src/main/AndroidManifest.xml`,
and `xmlns:tools="http://schemas.android.com/tools"` to the `<manifest>` tag:

```xml
<service
    android:name="app.suprsend.fcm.SSFirebaseMessagingService"
    tools:node="remove" />
```

**2. Pass messages to SuprSend** in the foreground and the background:

```dart
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:suprsend_flutter_sdk/suprsend_flutter_sdk.dart';

@pragma('vm:entry-point')
Future<void> onBackgroundMessage(RemoteMessage message) async {
  await SuprSend.push.handleMessage(message.data);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  SuprSend('YOUR_PUBLIC_KEY');

  FirebaseMessaging.onBackgroundMessage(onBackgroundMessage);
  FirebaseMessaging.onMessage.listen((message) async {
    final shown = await SuprSend.push.handleMessage(message.data);
    if (!shown) {
      // Not a SuprSend push: handle your own message here.
    }
  });

  runApp(const MyApp());
}
```

`handleMessage` returns `false` and shows nothing when the message isn't from
SuprSend. `SuprSend.push.isSuprSendMessage(message.data)` does the same check
without showing anything.

**3. Send refreshed tokens to SuprSend.** The SDK still attaches this device's
FCM token at `SuprSend.identify`. Without the SuprSend messaging service it
isn't told when FCM replaces the token, so pass the new one yourself:

```dart
FirebaseMessaging.instance.onTokenRefresh.listen((token) {
  SuprSend.user.addPush(token); // needs an identified user
});
```

> **Note**
> The background handler depends on `firebase_messaging` starting your Dart code
> for each push. Some devices restrict this for apps the user has force-stopped
> or that are battery-restricted. The SuprSend background service doesn't have
> this extra step, so prefer it when your app doesn't need `firebase_messaging`.

`handleMessage` is for Android. On iOS the system shows the notification, so it
does nothing there; follow the [iOS push setup](IOS_PUSH_SETUP.md).

## Targeting Android 13 (API-33)

### Step 1: Add POST_NOTIFICATIONS permission in AndroidManifest.xml if not present already.

```xml
<manifest ...>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <application ...>
        ...
    </application>
</manifest>
```

### Step 2: Ask notification permission to show push notifications

The example uses
[`permission_handler`](https://pub.dev/packages/permission_handler):

```dart
import 'package:permission_handler/permission_handler.dart';

Future<void> requestNotificationPermission() async {
  final status = await Permission.notification.status;
  // Android 13+ shows the POST_NOTIFICATIONS dialog; older versions grant by default.
  if (status.isDenied) {
    await Permission.notification.request();
  }
}
```
