import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Push messages received in Dart, for apps that get them from the
/// `firebase_messaging` plugin instead of the SuprSend messaging service.
/// Get it as `SuprSend.push`.
class SuprSendPush {
  SuprSendPush._(this._channel);

  final MethodChannel _channel;

  // Keys the native SDKs use to recognise a SuprSend push.
  static const String _androidPayloadKey = 'supr_send_n_pl';
  static const String _iosMarkerKey = 'via_suprsend';

  /// Whether [data] (for example `RemoteMessage.data`) is a push sent by
  /// SuprSend.
  bool isSuprSendMessage(Map<String, dynamic> data) =>
      data.containsKey(_androidPayloadKey) || data.containsKey(_iosMarkerKey);

  /// Shows the SuprSend push in [data] (for example `RemoteMessage.data`) and
  /// tracks it as delivered. Taps and dismissals are tracked by the SDK.
  ///
  /// Call it from `FirebaseMessaging.onMessage` and from the handler passed
  /// to `FirebaseMessaging.onBackgroundMessage`. Returns `false`, and shows
  /// nothing, when [data] is not a SuprSend push.
  ///
  /// Android only. Use it only when the SuprSend messaging service is removed
  /// from the manifest; otherwise that service already shows the push. On iOS
  /// the system shows the push, so this does nothing and returns `false`.
  Future<bool> handleMessage(Map<String, dynamic> data) async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    if (!data.containsKey(_androidPayloadKey)) return false;
    // FCM data is a map of strings.
    final payload = <String, String>{
      for (final entry in data.entries)
        if (entry.value != null) entry.key: entry.value.toString(),
    };
    final shown = await _channel
        .invokeMethod<bool>('handlePushMessage', {'data': payload});
    return shown ?? false;
  }
}

/// Package-internal (not exported): `SuprSend.push` is the only instance.
SuprSendPush createPush(MethodChannel channel) => SuprSendPush._(channel);
