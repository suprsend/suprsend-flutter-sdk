import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'emitter.dart';
import 'options.dart';
import 'ss_response.dart';
import 'suprsend_user.dart';
import 'version.dart';

/// Returns a new user token when the one passed to [SuprSend.identify] has
/// expired.
///
/// Receives the expired token and its decoded JWT payload (empty when the
/// token isn't a JWT). Return `null` when no new token can be fetched.
typedef SSRefreshUserTokenCallback = Future<String?> Function(
  String oldUserToken,
  Map<String, dynamic> tokenPayload,
);

/// Entry point of the SuprSend SDK.
///
/// Configure it once in `main` with `SuprSend('YOUR_PUBLIC_KEY')`, then call
/// [identify] after login and on every app launch. Everything else is static:
/// [track], [changeTenant], [reset], [user] and [emitter].
class SuprSend {
  SuprSend._();

  static const MethodChannel _channel = MethodChannel('suprsend_flutter_sdk');

  /// The identified user: properties, channels, push tokens and preferences.
  static final SuprSendUser user = createUser(_channel);

  /// Preference events (`preferencesUpdated`, `preferencesError`).
  static final SSEmitter emitter = createEmitter(_ensureHandlerRegistered);

  static SSRefreshUserTokenCallback? _refreshUserToken;
  static bool _handlerRegistered = false;

  /// Configures the SDK with your workspace [publicKey]. Call it once in
  /// `main`, before any other method.
  ///
  /// [host] is only needed for a self-hosted or region-specific SuprSend API.
  /// [appName] and [appVersion] identify your app in requests.
  ///
  /// Throws an [ArgumentError] when [publicKey] is empty. If the native SDK
  /// fails to configure, the error is reported to [FlutterError.onError].
  factory SuprSend(
    String publicKey, {
    String? host,
    String? appName,
    String? appVersion,
  }) {
    if (publicKey.trim().isEmpty) {
      throw ArgumentError.value(publicKey, 'publicKey', 'must not be empty');
    }
    _ensureHandlerRegistered();
    unawaited(_channel.invokeMethod<void>('configure', {
      'publicKey': publicKey,
      'host': host,
      'appName': appName,
      'appVersion': appVersion,
      'sdkName': kSuprSendSdkName,
      'sdkVersion': kSuprSendSdkVersion,
    }).catchError((Object error, StackTrace stack) =>
        _reportError(error, stack, 'while configuring SuprSend')));
    return _instance;
  }

  static final SuprSend _instance = SuprSend._();

  /// Identifies the user with [distinctId]. Later calls act on this user.
  ///
  /// Call it after login and on every app launch: the SDK doesn't restore the
  /// user between launches.
  ///
  /// - [userToken]: the signed JWT from your server, needed when enhanced
  ///   security mode is on.
  /// - [tenantId]: the active tenant, for workspaces with several tenants. It
  ///   must match `scope.tenant_id` in [userToken].
  /// - [refreshUserToken]: called when [userToken] expires, to get a new one.
  ///   Identifying the signed-in user again without it (to update [userToken],
  ///   for example) keeps the callback already set.
  static Future<SSResponse> identify(
    String distinctId, {
    String? userToken,
    String? tenantId,
    SSRefreshUserTokenCallback? refreshUserToken,
  }) async {
    // Like the native SDKs, no callback keeps the one already set. When this
    // call starts a new session they drop theirs and never ask for it, so a
    // callback left here is not called.
    final previous = _refreshUserToken;
    if (refreshUserToken != null) {
      _refreshUserToken = refreshUserToken;
      _ensureHandlerRegistered();
    }
    var accepted = false;
    try {
      final result = await _channel.invokeMethod<dynamic>('identify', {
        'distinctId': distinctId,
        'userToken': userToken,
        'tenantId': tenantId,
        'hasRefreshUserToken': refreshUserToken != null,
      });
      final response = SSResponse.fromMap(result as Map<dynamic, dynamic>?);
      accepted = response.isSuccess;
      return response;
    } finally {
      // Native didn't take this callback (another user is signed in, or the
      // new session failed), so the one in use before stays.
      if (!accepted &&
          refreshUserToken != null &&
          identical(_refreshUserToken, refreshUserToken)) {
        _refreshUserToken = previous;
      }
    }
  }

  static void _ensureHandlerRegistered() {
    if (_handlerRegistered) return;
    _channel.setMethodCallHandler(_handleNativeCall);
    _handlerRegistered = true;
  }

  static Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'preferencesEvent':
        dispatchPreferenceEvent(emitter, call.arguments);
        return null;
      case 'refreshUserToken':
        final callback = _refreshUserToken;
        if (callback == null) return null;
        final args = call.arguments is Map
            ? call.arguments as Map<dynamic, dynamic>
            : const <dynamic, dynamic>{};
        final oldUserToken = (args['oldUserToken'] as String?) ?? '';
        try {
          return await callback(oldUserToken, _decodeJwtPayload(oldUserToken));
        } catch (error, stack) {
          // Reply null so the native side falls back to retry/expire.
          _reportError(error, stack, 'in the refreshUserToken callback');
          return null;
        }
      default:
        return null;
    }
  }

  static void _reportError(Object error, StackTrace stack, String context) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'suprsend_flutter_sdk',
      context: ErrorDescription(context),
    ));
  }

  static Map<String, dynamic> _decodeJwtPayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return const {};
      final normalized = base64.normalize(parts[1]);
      final decoded = utf8.decode(base64.decode(normalized));
      final payload = json.decode(decoded);
      return payload is Map<String, dynamic> ? payload : const {};
    } catch (_) {
      return const {};
    }
  }

  /// Whether a user is identified. With [checkUserToken], also requires that
  /// the user was identified with a user token.
  static Future<bool> isIdentified({bool checkUserToken = false}) async {
    final result = await _channel.invokeMethod<bool>('isIdentified', {
      'checkUserToken': checkUserToken,
    });
    return result ?? false;
  }

  /// Tracks [event] with optional [properties]. [TrackOptions.tenantId]
  /// attributes this one event to a tenant without changing the active tenant.
  static Future<SSResponse> track(
    String event, [
    Map<String, dynamic>? properties,
    TrackOptions? options,
  ]) async {
    final result = await _channel.invokeMethod<dynamic>('track', {
      'event': event,
      'properties': properties,
      'tenantId': options?.tenantId,
    });
    return SSResponse.fromMap(result as Map<dynamic, dynamic>?);
  }

  /// Logs the user out: clears the user, user token, tenant and loaded
  /// preferences. With [unsubscribePush] (the default), this device's push
  /// token is removed from the user first. Wait for it to finish before
  /// identifying the next user.
  static Future<SSResponse> reset({bool unsubscribePush = true}) async {
    // Forgotten only after the native logout: removing the push token may
    // first need a new user token from the callback.
    final callback = _refreshUserToken;
    final result = await _channel.invokeMethod<dynamic>('reset', {
      'unsubscribePush': unsubscribePush,
    });
    // Unless an identify that started meanwhile has set its own.
    if (identical(_refreshUserToken, callback)) _refreshUserToken = null;
    return SSResponse.fromMap(result as Map<dynamic, dynamic>?);
  }

  /// Switches the active tenant of the identified user. A `null` or empty
  /// [tenantId] clears the active tenant, so later calls use the default
  /// tenant. [pushTokenAction] says what happens to this device's push token:
  /// `copy` also attaches it to the new tenant, `move` moves it there. If
  /// attaching fails, the previous tenant is restored and the error is
  /// returned.
  ///
  /// On iOS, clearing the tenant needs Swift Package Manager (SuprSendSwift
  /// 2.1.3+). With CocoaPods, clearing and any [pushTokenAction] other than
  /// [PushTokenAction.none] return an `UNSUPPORTED_ACTION` error.
  static Future<SSResponse> changeTenant(
    String? tenantId, {
    PushTokenAction pushTokenAction = PushTokenAction.none,
  }) async {
    final result = await _channel.invokeMethod<dynamic>('changeTenant', {
      'tenantId': tenantId,
      'pushTokenAction': pushTokenAction.name,
    });
    return SSResponse.fromMap(result as Map<dynamic, dynamic>?);
  }

  /// Turns on verbose logs from the native SDK. Use it only while debugging.
  static Future<void> enableLogging() {
    return _channel.invokeMethod<void>('enableLogging');
  }

  /// The identified user's distinct id, or `null` when no user is identified.
  static Future<String?> getDistinctId() {
    return _channel.invokeMethod<String?>('getDistinctId');
  }
}
