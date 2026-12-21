import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'options.dart';
import 'preferences.dart';
import 'ss_response.dart';

/// The identified user: properties, channels, push tokens and preferences.
/// Get it as `SuprSend.user`.
///
/// Call `SuprSend.identify` first: these methods act on the identified user.
class SuprSendUser {
  /// Don't create a [SuprSendUser]; use `SuprSend.user`.
  @Deprecated('Use SuprSend.user. Will be removed in 5.0.0.')
  SuprSendUser(MethodChannel channel) : this._(channel);

  SuprSendUser._(this._channel) : preferences = createPreferences(_channel);

  final MethodChannel _channel;

  /// The user's notification preferences.
  final SuprSendPreferences preferences;

  Future<SSResponse> _invoke(String method, [Object? args]) async {
    final result = await _channel.invokeMethod<dynamic>(method, args);
    return SSResponse.fromMap(result as Map<dynamic, dynamic>?);
  }

  // Accepts either a `Map<String, V>` of properties, or a `String` key with
  // its value passed separately.
  static Map<String, V> _toProperties<V>(
      String method, Object keyOrProperties, V? value) {
    if (keyOrProperties is Map) {
      if (value != null) {
        throw ArgumentError(
            'value must not be passed when $method is called with a map');
      }
      // Check entries rather than the map's static type, so e.g. a
      // Map<String, dynamic> holding only numbers is accepted by increment.
      return keyOrProperties.map((k, v) {
        if (k is! String || v is! V) {
          throw ArgumentError.value(
              keyOrProperties, 'keyOrProperties', 'must be a Map<String, $V>');
        }
        return MapEntry(k, v);
      });
    }
    if (keyOrProperties is String) {
      if (value == null) {
        throw ArgumentError.notNull('value');
      }
      return {keyOrProperties: value};
    }
    throw ArgumentError.value(keyOrProperties, 'keyOrProperties',
        'must be a String key or a Map<String, $V>');
  }

  /// Sets user properties, replacing existing values:
  /// `set('name', 'Jane')` or `set({'name': 'Jane', 'age': 30})`.
  Future<SSResponse> set(Object keyOrProperties, [dynamic value]) => _invoke(
      'set',
      {'properties': _toProperties<dynamic>('set', keyOrProperties, value)});

  /// Sets user properties that aren't set yet; existing values are kept:
  /// `setOnce('signup_date', '2026-10-27')` or `setOnce({...})`.
  Future<SSResponse> setOnce(Object keyOrProperties, [dynamic value]) =>
      _invoke('setOnce', {
        'properties': _toProperties<dynamic>('setOnce', keyOrProperties, value)
      });

  /// Adds to numeric user properties:
  /// `increment('login_count', 1)` or `increment({'login_count': 1})`.
  ///
  /// Negative values decrement. On iOS with CocoaPods (SuprSendSwift 2.0.0)
  /// values are rounded to about 7 significant digits, e.g. `123456789` is
  /// sent as `123456790`. Android and iOS with Swift Package Manager send
  /// them unchanged.
  Future<SSResponse> increment(Object keyOrProperties, [num? value]) => _invoke(
      'increment',
      {'properties': _toProperties<num>('increment', keyOrProperties, value)});

  /// Appends values to list user properties:
  /// `append('tags', 'flutter')` or `append({'tags': 'flutter'})`.
  Future<SSResponse> append(Object keyOrProperties, [dynamic value]) => _invoke(
      'append',
      {'properties': _toProperties<dynamic>('append', keyOrProperties, value)});

  /// Removes values from list user properties:
  /// `remove('tags', 'flutter')` or `remove({'tags': 'flutter'})`.
  Future<SSResponse> remove(Object keyOrProperties, [dynamic value]) => _invoke(
      'remove',
      {'properties': _toProperties<dynamic>('remove', keyOrProperties, value)});

  /// Deletes user properties: `unset('plan')` or `unset(['plan', 'age'])`.
  Future<SSResponse> unset(Object keyOrKeys) {
    if (keyOrKeys is String) {
      return _invoke('unset', {
        'keys': [keyOrKeys]
      });
    }
    if (keyOrKeys is List && keyOrKeys.every((k) => k is String)) {
      return _invoke('unset', {'keys': keyOrKeys.cast<String>()});
    }
    throw ArgumentError.value(
        keyOrKeys, 'keyOrKeys', 'must be a String key or a List<String>');
  }

  /// Adds an email channel.
  Future<SSResponse> addEmail(String email) =>
      _invoke('addEmail', {'value': email});

  /// Removes an email channel.
  Future<SSResponse> removeEmail(String email) =>
      _invoke('removeEmail', {'value': email});

  /// Adds an SMS channel. [mobile] is in E.164 format, e.g. `+15555550100`.
  Future<SSResponse> addSMS(String mobile) =>
      _invoke('addSms', {'value': mobile});

  /// Removes an SMS channel.
  Future<SSResponse> removeSMS(String mobile) =>
      _invoke('removeSms', {'value': mobile});

  /// Adds a WhatsApp channel. [mobile] is in E.164 format, e.g.
  /// `+15555550100`.
  Future<SSResponse> addWhatsapp(String mobile) =>
      _invoke('addWhatsapp', {'value': mobile});

  /// Removes a WhatsApp channel.
  Future<SSResponse> removeWhatsapp(String mobile) =>
      _invoke('removeWhatsapp', {'value': mobile});

  /// Adds a Slack channel, e.g. `{'email': ..., 'access_token': ...}` or
  /// `{'incoming_webhook': {'url': ...}}`.
  Future<SSResponse> addSlack(Map<String, dynamic> data) =>
      _invoke('addSlack', {'value': data});

  /// Removes a Slack channel; [data] has the same shape as for [addSlack].
  Future<SSResponse> removeSlack(Map<String, dynamic> data) =>
      _invoke('removeSlack', {'value': data});

  /// Adds a Microsoft Teams channel, e.g.
  /// `{'tenant_id': ..., 'service_url': ..., 'conversation_id': ...}` or
  /// `{'incoming_webhook': {'url': ...}}`.
  Future<SSResponse> addMSTeams(Map<String, dynamic> data) =>
      _invoke('addMSTeams', {'value': data});

  /// Removes a Microsoft Teams channel; [data] has the same shape as for
  /// [addMSTeams].
  Future<SSResponse> removeMSTeams(Map<String, dynamic> data) =>
      _invoke('removeMSTeams', {'value': data});

  /// Sets the user's preferred language as an ISO 639-1 code, e.g. `en`.
  Future<SSResponse> setPreferredLanguage(String language) =>
      _invoke('setPreferredLanguage', {'value': language});

  /// Sets the user's timezone as an IANA name, e.g. `America/New_York`.
  Future<SSResponse> setTimezone(String timezone) =>
      _invoke('setTimezone', {'value': timezone});

  /// Sends the user's location for the active tenant (set in
  /// `SuprSend.identify` or `SuprSend.changeTenant`), or for the default
  /// tenant when none is set. With a user token, the active tenant must be in
  /// the token's `scope.tenant_id`.
  ///
  /// A latitude, longitude or accuracy that is out of range returns a
  /// `VALIDATION_ERROR` and nothing is sent.
  ///
  /// On iOS this needs Swift Package Manager (SuprSendSwift 2.2.0+); with
  /// CocoaPods it returns an `UNSUPPORTED_ACTION` error.
  Future<SSResponse> setLocation(UserLocation location) =>
      _invoke('setLocation', {
        'lat': location.lat,
        'lng': location.lng,
        'accuracyMeters': location.accuracyMeters,
        'recordedAt': location.recordedAt?.millisecondsSinceEpoch,
        'permission': location.permission?.name,
        'precision': location.precision,
      });

  /// Adds a push token: the APNs token on iOS, the FCM token on Android.
  ///
  /// On Android the SDK already attaches this device's FCM token at
  /// `SuprSend.identify`; call this only to add a token you manage yourself.
  Future<SSResponse> addPush(String token) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _invoke('addiOSPush', {'token': token});
    }
    return _invoke('setAndroidFcmPush', {'token': token});
  }

  /// Removes a push token: the APNs token on iOS, the FCM token on Android.
  Future<SSResponse> removePush(String token) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _invoke('removeiOSPush', {'token': token});
    }
    return _invoke('removeAndroidFcmPush', {'token': token});
  }
}

/// Package-internal (not exported): `SuprSend.user` is the only instance.
SuprSendUser createUser(MethodChannel channel) => SuprSendUser._(channel);
