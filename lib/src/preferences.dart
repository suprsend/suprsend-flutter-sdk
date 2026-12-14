import 'package:flutter/services.dart';

import 'preference_models.dart';
import 'ss_response.dart';

/// Reads and updates the user's notification preferences. Get it as
/// `SuprSend.user.preferences`.
///
/// - Call [getPreferences] first: the update methods change the data it loaded.
/// - [updateCategoryPreference], [updateChannelPreferenceInCategory] and
///   [updateOverallChannelPreference] return the updated data at once and send
///   the request about 1 s later; the server's result arrives through
///   `SuprSend.emitter`.
/// - [updateDigestScheduleInCategory] and [updatePropertiesInCategory] are sent
///   immediately and return the server's reply.
///
/// On iOS, preferences need the app to build with Swift Package Manager. With
/// CocoaPods every method returns an `UNSUPPORTED_ACTION` error.
class SuprSendPreferences {
  SuprSendPreferences._(this._channel);

  final MethodChannel _channel;

  Future<Map<dynamic, dynamic>?> _invoke(
      String method, Map<String, dynamic> arguments) async {
    final result = await _channel.invokeMethod<dynamic>(method, arguments);
    return result as Map<dynamic, dynamic>?;
  }

  /// Gets all of the user's preferences. Later updates reuse [args].
  Future<PreferenceResponse> getPreferences([PreferenceArgs? args]) async =>
      PreferenceResponse.fromMap(
          await _invoke('getPreferences', {'args': args?.toMap()}));

  /// Gets a page of categories.
  Future<CategoriesResponse> getCategories([CategoryArgs? args]) async =>
      CategoriesResponse.fromMap(
          await _invoke('getCategories', {'args': args?.toMap()}));

  /// Gets one category by its slug.
  Future<CategoryResponse> getCategory(String category,
          [PreferenceArgs? args]) async =>
      CategoryResponse.fromMap(await _invoke(
          'getCategory', {'category': category, 'args': args?.toMap()}));

  /// Gets the overall channel preferences. Only [PreferenceArgs.tenantId] is
  /// used.
  Future<PreferenceResponse> getOverallChannelPreferences(
          [PreferenceArgs? args]) async =>
      PreferenceResponse.fromMap(await _invoke(
          'getOverallChannelPreferences', {'args': args?.toMap()}));

  /// Opts the user in or out of a category. Returns the updated data; the
  /// request is sent about 1 s later.
  Future<PreferenceResponse> updateCategoryPreference(
    String category,
    PreferenceOptions preference, [
    PreferenceArgs? args,
  ]) async =>
      PreferenceResponse.fromMap(await _invoke('updateCategoryPreference', {
        'category': category,
        'preference': preference.wireValue,
        'args': args?.toMap(),
      }));

  /// Opts the user in or out of a channel in a category; opting in also opts
  /// the category in. Returns the updated data; the request is sent about 1 s
  /// later.
  Future<PreferenceResponse> updateChannelPreferenceInCategory(
    String channel,
    PreferenceOptions preference,
    String category, [
    PreferenceArgs? args,
  ]) async =>
      PreferenceResponse.fromMap(
          await _invoke('updateChannelPreferenceInCategory', {
        'channel': channel,
        'preference': preference.wireValue,
        'category': category,
        'args': args?.toMap(),
      }));

  /// Updates an overall channel preference. Returns the updated data; the
  /// request is sent about 1 s later.
  Future<PreferenceResponse> updateOverallChannelPreference(
    String channel,
    ChannelLevelPreferenceOptions preference, [
    PreferenceArgs? args,
  ]) async =>
      PreferenceResponse.fromMap(
          await _invoke('updateOverallChannelPreference', {
        'channel': channel,
        'preference': preference.wireValue,
        'args': args?.toMap(),
      }));

  /// Updates a category's digest schedule. Sent immediately; on success the
  /// server's category is returned and merged into the preference data.
  Future<CategoryResponse> updateDigestScheduleInCategory(
    String category,
    UpdateCategoryDigestSchedulePayload digestSchedule, [
    PreferenceArgs? args,
  ]) async =>
      CategoryResponse.fromMap(await _invoke('updateDigestScheduleInCategory', {
        'category': category,
        'digestSchedule': digestSchedule.toMap(),
        'args': args?.toMap(),
      }));

  /// Updates a category's custom properties. Sent immediately; on success the
  /// server's category is returned and merged into the preference data.
  Future<CategoryResponse> updatePropertiesInCategory(
    String category,
    List<UpdateCategoryPropertyPayload> properties, [
    PreferenceArgs? args,
  ]) async =>
      CategoryResponse.fromMap(await _invoke('updatePropertiesInCategory', {
        'category': category,
        'properties': properties.map((p) => p.toMap()).toList(),
        'args': args?.toMap(),
      }));
}

/// Package-internal (not exported): `SuprSend.user.preferences` is the only
/// instance.
SuprSendPreferences createPreferences(MethodChannel channel) =>
    SuprSendPreferences._(channel);
