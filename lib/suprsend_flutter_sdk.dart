/// SuprSend Flutter SDK: user identification, event tracking, user channels,
/// notification preferences and push notifications, on top of the native
/// SuprSend Android and iOS SDKs.
///
/// ```dart
/// void main() {
///   WidgetsFlutterBinding.ensureInitialized();
///   SuprSend('YOUR_PUBLIC_KEY');
///   runApp(const MyApp());
/// }
///
/// // After login, and on every app launch:
/// await SuprSend.identify('user-distinct-id');
/// await SuprSend.track('product_viewed', {'product_id': 'p-42'});
/// ```
library;

export 'src/emitter.dart' show SSEmitter, SSEmitterEvent;
export 'src/options.dart';
export 'src/preference_models.dart';
export 'src/preferences.dart' show SuprSendPreferences;
export 'src/ss_response.dart';
export 'src/suprsend_client.dart';
export 'src/suprsend_push.dart' show SuprSendPush;
export 'src/suprsend_user.dart' show SuprSendUser;
