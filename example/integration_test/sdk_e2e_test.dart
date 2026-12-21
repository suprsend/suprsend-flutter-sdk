// End-to-end test of the SDK on a real device against the SuprSend backend in
// example/.env. Run from example/:
//
//   flutter test integration_test/sdk_e2e_test.dart -d <device>
//
// Optional --dart-define values:
// - E2E_DISTINCT_ID: user to test with (default: a fresh flutter-e2e-* id).
// - E2E_IOS_SPM=true: the iOS build has the SwiftPM feature set (preferences,
//   clearing the tenant, pushTokenAction).
// - E2E_INVALID_TENANT: a tenant id that doesn't exist (default: asdf).
//
// Every step prints one line: E2E|platform|group|step|status|statusCode|
// errorType|errorMessage|ms. Steps with a known outcome are asserted; the rest
// (e.g. the invalid tenant) are recorded for review.
// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:suprsend_flutter_sdk/suprsend_flutter_sdk.dart';

const _validTenant = 't-1';
const _invalidTenant =
    String.fromEnvironment('E2E_INVALID_TENANT', defaultValue: 'asdf');
const _iosSpm = bool.fromEnvironment('E2E_IOS_SPM');

final String _platform = defaultTargetPlatform.name;
final bool _isAndroid = defaultTargetPlatform == TargetPlatform.android;
final bool _fullFeatures = _isAndroid || _iosSpm;
final String _distinctId =
    const String.fromEnvironment('E2E_DISTINCT_ID').isNotEmpty
        ? const String.fromEnvironment('E2E_DISTINCT_ID')
        : 'flutter-e2e-$_platform-${DateTime.now().millisecondsSinceEpoch}';

String _group = '';

String _clip(String? s) {
  final flat = (s ?? '').replaceAll('\n', ' ').replaceAll('|', '/');
  return flat.length > 220 ? '${flat.substring(0, 220)}…' : flat;
}

/// Runs one SDK call, prints its result line and checks the expectation.
Future<R> _step<R extends SSResponse>(
  String name,
  Future<R> Function() call, {
  bool? success,
  String? errorType,
  bool gapOnIosPods = false,
}) async {
  final sw = Stopwatch()..start();
  final R r = await call();
  sw.stop();
  final line = 'E2E|$_platform|$_group|$name|${r.status}|${r.statusCode}|'
      '${r.errorType}|${_clip(r.errorMessage)}|${sw.elapsedMilliseconds}';
  print(line);
  // SuprSendSwift 2.0.0 (the CocoaPods path) skips some input checks that
  // Android and SuprSendSwift 2.1+ make. Log those as GAP instead of failing.
  if (gapOnIosPods &&
      !_fullFeatures &&
      success != null &&
      r.isSuccess != success) {
    _note('$name GAP', 'expected isSuccess=$success, got ${r.isSuccess}');
    return r;
  }
  if (success != null) expect(r.isSuccess, success, reason: line);
  if (errorType != null) expect(r.errorType, errorType, reason: line);
  return r;
}

void _note(String name, Object? value) =>
    print('E2E|$_platform|$_group|$name|note|||${_clip('$value')}|');

String _fakeJwt(Map<String, Object?> claims) {
  String part(Object json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final signature =
      base64Url.encode(List<int>.filled(64, 7)).replaceAll('=', '');
  return '${part({'alg': 'ES256', 'typ': 'JWT'})}.${part(claims)}.$signature';
}

int _nowSecs() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// Starts listening for the next preference event; await the result after
/// triggering an update.
Future<(SSEmitterEvent, PreferenceResponse)?> _nextPreferenceEvent(
    Duration timeout) {
  final completer = Completer<(SSEmitterEvent, PreferenceResponse)>();
  final subs = [
    for (final event in SSEmitterEvent.values)
      SuprSend.emitter.on(event, (r) {
        if (!completer.isCompleted) completer.complete((event, r));
      }),
  ];
  return completer.future
      .timeout(timeout)
      .then<(SSEmitterEvent, PreferenceResponse)?>((v) => v)
      .catchError((Object _) => null)
      .whenComplete(() {
    for (final s in subs) {
      s.cancel();
    }
  });
}

Future<void> _freshSession({String? tenantId}) async {
  await SuprSend.reset(unsubscribePush: true);
  await _step('identify(tenant=$tenantId)',
      () => SuprSend.identify(_distinctId, tenantId: tenantId),
      success: true);
}

PreferenceCategory? _firstCategory(
    PreferenceData? data, bool Function(PreferenceCategory) test) {
  for (final section in data?.sections ?? const <PreferenceSection>[]) {
    for (final c in section.subcategories ?? const <PreferenceCategory>[]) {
      if (test(c)) return c;
    }
  }
  return null;
}

String _summary(PreferenceData? data) {
  final cats = <String>[];
  for (final section in data?.sections ?? const <PreferenceSection>[]) {
    for (final c in section.subcategories ?? const <PreferenceCategory>[]) {
      cats.add('${c.category}:${c.preference.wireValue}'
          '${c.isEditable ? '' : '(locked)'}'
          '[${(c.channels ?? []).map((ch) => '${ch.channel}=${ch.preference.wireValue}').join(',')}]'
          '{digest:${c.digestScheduleOptions?.length ?? 0},props:${c.properties?.length ?? 0}}');
    }
  }
  final overall = (data?.channelPreferences ?? [])
      .map((c) => '${c.channel}=${c.isRestricted ? 'required' : 'all'}')
      .join(',');
  return 'sections=${data?.sections?.length} cats=${cats.join(' ')} overall=$overall';
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const timeout = Timeout(Duration(minutes: 5));

  setUpAll(() async {
    await dotenv.load();
    SuprSend(dotenv.env['SUPRSEND_PUBLIC_KEY']!,
        host: dotenv.env['SUPRSEND_HOST'],
        appName: 'Flutter E2E',
        appVersion: '1.0');
    await SuprSend.enableLogging();
    print('E2E|$_platform|setup|config|note|||distinctId=$_distinctId '
        'fullFeatures=$_fullFeatures|');
  });

  testWidgets('1 before identify', (tester) async {
    _group = 'pre-identify';
    await _step('reset (no user)', () => SuprSend.reset(), success: true);
    expect(await SuprSend.isIdentified(), isFalse);
    expect(await SuprSend.getDistinctId(), isNull);
    await _step('track', () => SuprSend.track('e2e_event'), success: false);
    await _step('user.set', () => SuprSend.user.set('e2e_k', 'v'),
        success: false);
    await _step(
        'getPreferences', () => SuprSend.user.preferences.getPreferences(),
        success: false, errorType: _fullFeatures ? null : 'UNSUPPORTED_ACTION');
    await _step('changeTenant(t-1)', () => SuprSend.changeTenant(_validTenant));
    final emptyId = await _step('identify("")', () => SuprSend.identify(''),
        success: false, gapOnIosPods: true);
    if (emptyId.isSuccess) await SuprSend.reset();
    final blankId = await _step(
        'identify("   ")', () => SuprSend.identify('   '),
        success: false, gapOnIosPods: true);
    if (blankId.isSuccess) await SuprSend.reset();
    expect(await SuprSend.isIdentified(), isFalse);
  }, timeout: timeout);

  testWidgets('2 identify and session (default tenant)', (tester) async {
    _group = 'session';
    await _freshSession();
    expect(await SuprSend.isIdentified(), isTrue);
    expect(await SuprSend.isIdentified(checkUserToken: true), isFalse);
    expect(await SuprSend.getDistinctId(), _distinctId);
    await _step(
        'identify same user again', () => SuprSend.identify(_distinctId),
        success: true);
    await _step('identify other user without reset',
        () => SuprSend.identify('$_distinctId-other'));
    _note(
        'distinctId after other-user identify', await SuprSend.getDistinctId());
    await _freshSession();
  }, timeout: timeout);

  testWidgets('3 track', (tester) async {
    _group = 'track';
    await _freshSession();
    await _step('plain', () => SuprSend.track('e2e_event'), success: true);
    await _step(
        'with properties',
        () => SuprSend.track('e2e_event', {
              'str': 'Tschüss 😀',
              'int': 42,
              'double': 2.5,
              'bool': true,
              'list': [1, 'two', 3.0],
              'nested': {
                'a': {'b': 'c'}
              },
              'null': null,
            }),
        success: true);
    await _step(
        'tenant t-1 option',
        () => SuprSend.track(
            'e2e_event', {'k': 1}, const TrackOptions(tenantId: _validTenant)),
        success: true);
    await _step(
        'tenant $_invalidTenant option',
        () => SuprSend.track('e2e_event', {'k': 1},
            const TrackOptions(tenantId: _invalidTenant)));
    await _step('empty name', () => SuprSend.track(''),
        success: false, gapOnIosPods: true);
    await _step('blank name', () => SuprSend.track('   '),
        success: false, gapOnIosPods: true);
    await _step(r'reserved $ name', () => SuprSend.track(r'$app_launched'));
    await _step('ss_ name', () => SuprSend.track('ss_e2e'));
  }, timeout: timeout);

  testWidgets('4 user properties', (tester) async {
    _group = 'properties';
    await _freshSession();
    final u = SuprSend.user;
    await _step('set map', () => u.set({'e2e_name': 'Test', 'e2e_plan': 'pro'}),
        success: true);
    await _step('set single string', () => u.set('e2e_city', 'Bengaluru'),
        success: true);
    await _step('set single bool', () => u.set('e2e_beta', true),
        success: true);
    await _step('set map value',
        () => u.set('e2e_address', {'zip': '560001', 'country': 'IN'}),
        success: true);
    await _step('set list value', () => u.set('e2e_list', ['a', 'b']),
        success: true);
    await _step('setOnce map',
        () => u.setOnce({'e2e_first_seen': DateTime.now().toIso8601String()}),
        success: true);
    await _step('setOnce single', () => u.setOnce('e2e_referrer', 'e2e'),
        success: true);
    await _step('increment int', () => u.increment('e2e_count', 1),
        success: true);
    await _step('increment double', () => u.increment('e2e_balance', 2.5),
        success: true);
    await _step('increment negative', () => u.increment('e2e_count', -1),
        success: true);
    await _step('increment big int', () => u.increment('e2e_big', 123456789),
        success: true);
    await _step('increment map',
        () => u.increment({'e2e_count': 2, 'e2e_balance': 0.5}),
        success: true);
    await _step('append string', () => u.append('e2e_tags', 'flutter'),
        success: true);
    await _step('append number', () => u.append('e2e_lucky', 7), success: true);
    await _step('append map', () => u.append({'e2e_tags': 'dart'}),
        success: true);
    await _step('remove string', () => u.remove('e2e_tags', 'flutter'),
        success: true);
    await _step('remove number', () => u.remove('e2e_lucky', 7), success: true);
    await _step('remove map', () => u.remove({'e2e_tags': 'dart'}),
        success: true);
    await _step('unset single', () => u.unset('e2e_city'), success: true);
    await _step('unset list',
        () => u.unset(['e2e_plan', 'e2e_beta', 'e2e_list', 'e2e_address']),
        success: true);
    await _step(r'set reserved $email key', () => u.set(r'$email', 'x@y.z'));
    await _step('set ss_ key', () => u.set('ss_e2e', 'x'));
    await _step('set empty key', () => u.set('', 'x'));
    await _step('set empty map', () => u.set(<String, dynamic>{}));
    await _step('unset empty list', () => u.unset(<String>[]));
    await _step('increment non-existing', () => u.increment('e2e_new', 3),
        success: true);
    await _step(
        'unset cleanup',
        () => u.unset([
              'e2e_name',
              'e2e_first_seen',
              'e2e_referrer',
              'e2e_count',
              'e2e_balance',
              'e2e_big',
              'e2e_tags',
              'e2e_lucky',
              'e2e_new'
            ]),
        success: true);
  }, timeout: timeout);

  testWidgets('4b location', (tester) async {
    _group = 'location';
    await _freshSession();
    final u = SuprSend.user;
    // On iOS with CocoaPods the plugin answers UNSUPPORTED_ACTION for every call.
    final unsupported = _fullFeatures ? null : 'UNSUPPORTED_ACTION';
    await _step(
        'setLocation required only',
        () => u.setLocation(
            const UserLocation(lat: 12.9716, lng: 77.5946, accuracyMeters: 20)),
        success: _fullFeatures,
        errorType: unsupported);
    await _step(
        'setLocation all fields',
        () => u.setLocation(UserLocation(
            lat: 12.9716,
            lng: 77.5946,
            accuracyMeters: 15.5,
            recordedAt: DateTime.now().subtract(const Duration(minutes: 1)),
            permission: LocationPermission.whileUsing,
            precision: _isAndroid ? 'fine' : 'fullAccuracy')),
        success: _fullFeatures,
        errorType: unsupported);
    await _step(
        'setLocation lat out of range',
        () => u.setLocation(
            const UserLocation(lat: 91, lng: 77.5946, accuracyMeters: 20)),
        success: false,
        errorType: unsupported ?? 'VALIDATION_ERROR');
    await _step(
        'setLocation lng out of range',
        () => u.setLocation(
            const UserLocation(lat: 12.9716, lng: -181, accuracyMeters: 20)),
        success: false,
        errorType: unsupported ?? 'VALIDATION_ERROR');
    await _step(
        'setLocation negative accuracy',
        () => u.setLocation(
            const UserLocation(lat: 12.9716, lng: 77.5946, accuracyMeters: -1)),
        success: false,
        errorType: unsupported ?? 'VALIDATION_ERROR');
  }, timeout: timeout);

  testWidgets('5 channels', (tester) async {
    _group = 'channels';
    await _freshSession();
    final u = SuprSend.user;
    const email = 'flutter-e2e@example.com';
    const mobile = '+918989898989';
    await _step('addEmail', () => u.addEmail(email), success: true);
    await _step('removeEmail', () => u.removeEmail(email), success: true);
    await _step('addEmail invalid', () => u.addEmail('not-an-email'),
        success: false);
    await _step('addEmail empty', () => u.addEmail(''), success: false);
    await _step('addSMS', () => u.addSMS(mobile), success: true);
    await _step('removeSMS', () => u.removeSMS(mobile), success: true);
    await _step('addSMS invalid', () => u.addSMS('12345'), success: false);
    await _step('addSMS no plus', () => u.addSMS('918989898989'));
    await _step('addWhatsapp', () => u.addWhatsapp(mobile), success: true);
    await _step('removeWhatsapp', () => u.removeWhatsapp(mobile),
        success: true);
    await _step('addWhatsapp invalid', () => u.addWhatsapp('abc'),
        success: false);
    await _step('addPush dummy', () => u.addPush('e2e_dummy_push_token'));
    await _step('removePush dummy', () => u.removePush('e2e_dummy_push_token'));
    await _step('addPush empty', () => u.addPush(''),
        success: false, gapOnIosPods: true);
    const slack = {'email': email, 'access_token': 'xoxb-e2e-dummy'};
    await _step('addSlack', () => u.addSlack(slack), success: true);
    await _step('removeSlack', () => u.removeSlack(slack), success: true);
    const slackHook = {
      'incoming_webhook': {'url': 'https://hooks.slack.com/services/e2e'}
    };
    await _step('addSlack webhook', () => u.addSlack(slackHook), success: true);
    await _step('removeSlack webhook', () => u.removeSlack(slackHook),
        success: true);
    await _step('addSlack empty', () => u.addSlack({}));
    const teams = {
      'incoming_webhook': {'url': 'https://example.com/teams-e2e'}
    };
    await _step('addMSTeams', () => u.addMSTeams(teams), success: true);
    await _step('removeMSTeams', () => u.removeMSTeams(teams), success: true);
    await _step('addMSTeams empty', () => u.addMSTeams({}));
    await _step('setPreferredLanguage en', () => u.setPreferredLanguage('en'),
        success: true);
    await _step('setPreferredLanguage invalid',
        () => u.setPreferredLanguage('xx-invalid'));
    await _step('setTimezone Asia/Kolkata', () => u.setTimezone('Asia/Kolkata'),
        success: true);
    await _step('setTimezone invalid', () => u.setTimezone('Mars/Phobos'));
  }, timeout: timeout);

  Future<void> preferenceSuite(String tenantLabel) async {
    final prefs = SuprSend.user.preferences;
    // The backend creates a new user from its first identify event, a few
    // seconds later. Until then GET …/preference/ answers 404 "not found".
    final ready = Stopwatch()..start();
    var probe = await prefs.getPreferences();
    var probes = 1;
    while (probe.statusCode == 404 &&
        tenantLabel != _invalidTenant &&
        ready.elapsed < const Duration(seconds: 30)) {
      await Future<void>.delayed(const Duration(seconds: 2));
      probe = await prefs.getPreferences();
      probes++;
    }
    _note('new-user readiness',
        '$probes probe(s), ${ready.elapsedMilliseconds} ms, last ${probe.statusCode}');
    final loaded = await _step('getPreferences', prefs.getPreferences);
    _note('data', _summary(loaded.body));
    if (!loaded.isSuccess) return;
    final data = loaded.body!;

    final editable = _firstCategory(data, (c) => c.isEditable);
    if (editable != null) {
      final original = editable.preference;
      final flipped = original == PreferenceOptions.optIn
          ? PreferenceOptions.optOut
          : PreferenceOptions.optIn;
      final event = _nextPreferenceEvent(const Duration(seconds: 10));
      final r = await _step(
          'updateCategoryPreference ${editable.category}->${flipped.name}',
          () => prefs.updateCategoryPreference(editable.category, flipped),
          success: true);
      expect(r.body?.findCategory(editable.category)?.preference, flipped,
          reason: 'optimistic body');
      final ev = await event;
      _note('event after category update',
          '${ev?.$1.name} ${ev?.$2.status} ${ev?.$2.errorType} ${ev?.$2.errorMessage}');
      expect(ev?.$1, SSEmitterEvent.preferencesUpdated);
      final reread = await _step(
          'getPreferences (verify)', prefs.getPreferences,
          success: true);
      expect(reread.body?.findCategory(editable.category)?.preference, flipped,
          reason: 'persisted on server');
      final restoreEvent = _nextPreferenceEvent(const Duration(seconds: 10));
      await _step('updateCategoryPreference restore',
          () => prefs.updateCategoryPreference(editable.category, original),
          success: true);
      _note('event after restore', (await restoreEvent)?.$1.name);
    }

    final withChannel = _firstCategory(data,
        (c) => c.isEditable && (c.channels ?? []).any((ch) => ch.isEditable));
    if (withChannel != null) {
      final channel = withChannel.channels!.firstWhere((ch) => ch.isEditable);
      final flipped = channel.preference == PreferenceOptions.optIn
          ? PreferenceOptions.optOut
          : PreferenceOptions.optIn;
      final event = _nextPreferenceEvent(const Duration(seconds: 10));
      final r = await _step(
          'updateChannelPreferenceInCategory ${channel.channel}@${withChannel.category}->${flipped.name}',
          () => prefs.updateChannelPreferenceInCategory(
              channel.channel, flipped, withChannel.category),
          success: true);
      _note(
          'optimistic channel',
          r.body
              ?.findCategory(withChannel.category)
              ?.channels
              ?.firstWhere((c) => c.channel == channel.channel)
              .preference
              .name);
      _note('event after channel update', (await event)?.$1.name);
      final restoreEvent = _nextPreferenceEvent(const Duration(seconds: 10));
      await _step(
          'updateChannelPreferenceInCategory restore',
          () => prefs.updateChannelPreferenceInCategory(
              channel.channel, channel.preference, withChannel.category),
          success: true);
      _note('event after channel restore', (await restoreEvent)?.$1.name);
    }

    final overall = data.channelPreferences ?? [];
    if (overall.isNotEmpty) {
      final ch = overall.first;
      final event = _nextPreferenceEvent(const Duration(seconds: 10));
      final r = await _step(
          'updateOverallChannelPreference ${ch.channel}->${ch.isRestricted ? 'all' : 'required'}',
          () => prefs.updateOverallChannelPreference(
              ch.channel,
              ch.isRestricted
                  ? ChannelLevelPreferenceOptions.all
                  : ChannelLevelPreferenceOptions.required),
          success: true);
      _note(
          'optimistic overall',
          r.body?.channelPreferences
              ?.firstWhere((c) => c.channel == ch.channel)
              .isRestricted);
      _note('event after overall update', (await event)?.$1.name);
      final restoreEvent = _nextPreferenceEvent(const Duration(seconds: 10));
      await _step(
          'updateOverallChannelPreference restore',
          () => prefs.updateOverallChannelPreference(
              ch.channel,
              ch.isRestricted
                  ? ChannelLevelPreferenceOptions.required
                  : ChannelLevelPreferenceOptions.all),
          success: true);
      _note('event after overall restore', (await restoreEvent)?.$1.name);
    }

    final locked = _firstCategory(data, (c) => !c.isEditable);
    if (locked != null) {
      await _step(
          'update locked category ${locked.category}',
          () => prefs.updateCategoryPreference(
              locked.category, PreferenceOptions.optOut),
          success: false);
    }
    await _step(
        'update unknown category',
        () => prefs.updateCategoryPreference(
            'e2e-no-such-category', PreferenceOptions.optOut),
        success: false);
    await _step(
        'update unknown channel',
        () => prefs.updateOverallChannelPreference(
            'e2e-no-such-channel', ChannelLevelPreferenceOptions.required),
        success: false);

    final digest =
        _firstCategory(data, (c) => (c.digestScheduleOptions?.length ?? 0) > 0);
    if (digest != null) {
      final schedules = digest.digestScheduleOptions!;
      _note(
          'digest options',
          schedules
              .map((s) =>
                  '${s.id}:${s.frequency?.name}:sel=${s.isUserSelected}:def=${s.isDefault}')
              .join(' '));
      final active = schedules.firstWhere((s) => s.isUserSelected,
          orElse: () => schedules.firstWhere((s) => s.isDefault,
              orElse: () => schedules.first));
      final other =
          schedules.firstWhere((s) => s.id != active.id, orElse: () => active);
      final r = await _step(
          'updateDigestScheduleInCategory ${digest.category}->${other.id}',
          () => prefs.updateDigestScheduleInCategory(digest.category,
              UpdateCategoryDigestSchedulePayload(id: other.id)));
      _note('digest response category', r.body?.category);
      if (other.id != active.id) {
        await _step(
            'updateDigestScheduleInCategory restore ${active.id}',
            () => prefs.updateDigestScheduleInCategory(digest.category,
                UpdateCategoryDigestSchedulePayload(id: active.id)));
      }
      await _step(
          'updateDigestScheduleInCategory unknown id',
          () => prefs.updateDigestScheduleInCategory(digest.category,
              const UpdateCategoryDigestSchedulePayload(id: 'e2e-no-such')));
    } else {
      _note('digest', 'no category with digest schedules');
    }

    final withProps =
        _firstCategory(data, (c) => (c.properties?.isNotEmpty ?? false));
    if (withProps != null) {
      final p = withProps.properties!.first;
      _note(
          'property',
          '${p.key} type=${p.valueType?.name} value=${p.value} '
              'default=${p.defaultValue} policy=${p.editPolicy?.name}');
      final value = p.value ?? p.defaultValue;
      if (value != null) {
        await _step(
            'updatePropertiesInCategory ${withProps.category}.${p.key} same value',
            () => prefs.updatePropertiesInCategory(withProps.category,
                [UpdateCategoryPropertyPayload(key: p.key, value: value)]));
      }
    } else {
      _note('properties', 'no category with properties');
    }

    final page = await _step('getCategories limit 2',
        () => prefs.getCategories(const CategoryArgs(limit: 2, offset: 0)),
        success: true);
    _note('categories page',
        'meta=${page.body?.meta?.count}/${page.body?.meta?.limit}/${page.body?.meta?.offset} results=${page.body?.results.length}');
    if (editable != null) {
      final one = await _step('getCategory ${editable.category}',
          () => prefs.getCategory(editable.category),
          success: true);
      expect(one.body?.category, editable.category);
    }
    await _step(
        'getCategory unknown', () => prefs.getCategory('e2e-no-such-category'),
        success: false);
    final overallRes = await _step(
        'getOverallChannelPreferences', prefs.getOverallChannelPreferences,
        success: true);
    _note('overall', _summary(overallRes.body));
    await _step(
        'getPreferences args (no opt-out, fr, tags)',
        () => prefs.getPreferences(const PreferenceArgs(
            showOptOutChannels: false, locale: 'fr', tags: 'e2e')));
    await _step(
        'getPreferences tenant=$_invalidTenant arg',
        () => prefs
            .getPreferences(const PreferenceArgs(tenantId: _invalidTenant)));
    await _step(
        'getPreferences tenant=$_validTenant arg',
        () =>
            prefs.getPreferences(const PreferenceArgs(tenantId: _validTenant)));
    _note('tenant label', tenantLabel);
  }

  testWidgets('6 preferences per tenant', (tester) async {
    if (!_fullFeatures) {
      _group = 'prefs-cocoapods';
      await _freshSession();
      for (final call in <String, Future<SSResponse> Function()>{
        'getPreferences': () => SuprSend.user.preferences.getPreferences(),
        'getCategories': () => SuprSend.user.preferences.getCategories(),
        'getCategory': () => SuprSend.user.preferences.getCategory('x'),
        'getOverallChannelPreferences': () =>
            SuprSend.user.preferences.getOverallChannelPreferences(),
        'updateCategoryPreference': () => SuprSend.user.preferences
            .updateCategoryPreference('x', PreferenceOptions.optIn),
      }.entries) {
        await _step(call.key, call.value,
            success: false, errorType: 'UNSUPPORTED_ACTION');
      }
      return;
    }
    _group = 'prefs-before-get';
    await _freshSession();
    await _step(
        'update before getPreferences',
        () => SuprSend.user.preferences
            .updateCategoryPreference('anything', PreferenceOptions.optIn),
        success: false,
        errorType: 'VALIDATION_ERROR');

    _group = 'prefs-default';
    await _freshSession();
    await preferenceSuite('default');

    _group = 'prefs-t-1';
    await _freshSession(tenantId: _validTenant);
    await preferenceSuite(_validTenant);

    _group = 'prefs-$_invalidTenant';
    await SuprSend.reset();
    await _step('identify(tenant=$_invalidTenant)',
        () => SuprSend.identify(_distinctId, tenantId: _invalidTenant));
    await preferenceSuite(_invalidTenant);
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('7 changeTenant', (tester) async {
    _group = 'changeTenant';
    await _freshSession();
    final prefs = SuprSend.user.preferences;
    Future<void> where(String label) async {
      final r = await prefs.getPreferences();
      _note('prefs after $label',
          '${r.status} ${r.errorType} ${_summary(r.body)}');
      await _step(
          'track after $label', () => SuprSend.track('e2e_tenant_event'));
    }

    await _step('to t-1 (none)', () => SuprSend.changeTenant(_validTenant),
        success: true);
    await where('t-1');
    await _step('to t-1 again', () => SuprSend.changeTenant(_validTenant),
        success: true);
    await _step('to $_invalidTenant (none)',
        () => SuprSend.changeTenant(_invalidTenant));
    await where(_invalidTenant);
    await _step('clear with null', () => SuprSend.changeTenant(null),
        success: _fullFeatures,
        errorType: _fullFeatures ? null : 'UNSUPPORTED_ACTION');
    await where('null');
    await _step('to t-1 then clear with ""', () async {
      await SuprSend.changeTenant(_validTenant);
      return SuprSend.changeTenant('');
    },
        success: _fullFeatures,
        errorType: _fullFeatures ? null : 'UNSUPPORTED_ACTION');
    await _step('clear with "   "', () => SuprSend.changeTenant('   '),
        success: _fullFeatures ? null : false);

    await _step(
        'to t-1 (copy)',
        () => SuprSend.changeTenant(_validTenant,
            pushTokenAction: PushTokenAction.copy),
        success: _fullFeatures,
        errorType: _fullFeatures ? null : 'UNSUPPORTED_ACTION');
    await where('copy t-1');
    await _step(
        'to default (move)',
        () =>
            SuprSend.changeTenant(null, pushTokenAction: PushTokenAction.move),
        success: _fullFeatures,
        errorType: _fullFeatures ? null : 'UNSUPPORTED_ACTION');
    await where('move default');
    await _step(
        'to $_invalidTenant (copy)',
        () => SuprSend.changeTenant(_invalidTenant,
            pushTokenAction: PushTokenAction.copy),
        errorType: _fullFeatures ? null : 'UNSUPPORTED_ACTION');
    await where('copy $_invalidTenant (expected rollback)');
    await _step(
        'to $_invalidTenant (move)',
        () => SuprSend.changeTenant(_invalidTenant,
            pushTokenAction: PushTokenAction.move),
        errorType: _fullFeatures ? null : 'UNSUPPORTED_ACTION');
    await where('move $_invalidTenant (expected rollback)');
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('8 identify with tenants', (tester) async {
    _group = 'identify-tenant';
    for (final tenant in [_validTenant, null, _invalidTenant, '']) {
      await SuprSend.reset();
      await _step('identify(tenant=$tenant)',
          () => SuprSend.identify(_distinctId, tenantId: tenant),
          success: tenant == _invalidTenant ? null : true);
      await _step('track (tenant=$tenant)', () => SuprSend.track('e2e_event'));
      await _step('user.set (tenant=$tenant)',
          () => SuprSend.user.set('e2e_tenant_seen', '$tenant'));
      final p = await SuprSend.user.preferences.getPreferences();
      _note('getPreferences (tenant=$tenant)',
          '${p.status} ${p.errorType} ${_clip(p.errorMessage)} ${_summary(p.body)}');
    }
    await SuprSend.user.unset('e2e_tenant_seen');
  }, timeout: timeout);

  testWidgets('9 user token and refresh', (tester) async {
    _group = 'token';
    final now = _nowSecs();

    await SuprSend.reset();
    final longToken = _fakeJwt({
      'entity_type': 'subscriber',
      'entity_id': _distinctId,
      'iat': now,
      'exp': now + 3600,
    });
    await _step('identify fake token (1h)',
        () => SuprSend.identify(_distinctId, userToken: longToken));
    _note('isIdentified(checkUserToken)',
        await SuprSend.isIdentified(checkUserToken: true));
    await _step('track with fake token', () => SuprSend.track('e2e_event'));

    Future<void> refreshCase(
      String name,
      Future<String?> Function(String old, Map<String, dynamic> payload) cb, {
      int? minMs,
      int? maxMs,
      int expiresIn = -60,
      bool mustRefresh = true,
    }) async {
      await SuprSend.reset();
      final calls = <Map<String, dynamic>>[];
      // Already expired by default: every native path refreshes such a token
      // before the next request. A token that is only close to expiry is
      // refreshed early by Android and SuprSendSwift 2.1+, not by 2.0.0.
      final expiring = _fakeJwt({
        'entity_type': 'subscriber',
        'entity_id': _distinctId,
        'iat': now - 120,
        'exp': _nowSecs() + expiresIn,
        'e2e_case': name,
      });
      await _step(
          'identify expiring token ($name)',
          () => SuprSend.identify(_distinctId, userToken: expiring,
                  refreshUserToken: (old, payload) {
                calls.add({'old_matches': old == expiring, ...payload});
                return cb(old, payload);
              }));
      final sw = Stopwatch()..start();
      await _step(
          'track after expiring ($name)', () => SuprSend.track('e2e_event'));
      sw.stop();
      _note('refresh calls ($name)',
          '${calls.length} first=${calls.isEmpty ? null : calls.first} track_ms=${sw.elapsedMilliseconds}');
      if (!mustRefresh && calls.isEmpty) return;
      expect(calls, isNotEmpty, reason: 'refresh callback called ($name)');
      expect(calls.first['old_matches'], isTrue);
      expect(calls.first['e2e_case'], name);
      if (minMs != null) {
        expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(minMs));
      }
      if (maxMs != null) {
        expect(sw.elapsedMilliseconds, lessThan(maxMs));
      }
    }

    await refreshCase(
        'returns token',
        (old, payload) async => _fakeJwt({
              'entity_type': 'subscriber',
              'entity_id': _distinctId,
              'iat': _nowSecs(),
              'exp': _nowSecs() + 3600,
            }),
        maxMs: 15000);
    await refreshCase('returns null', (old, payload) async => null,
        maxMs: 15000);
    await refreshCase('returns blank', (old, payload) async => '   ',
        maxMs: 15000);

    final reported = <FlutterErrorDetails>[];
    final originalOnError = FlutterError.onError;
    FlutterError.onError = reported.add;
    try {
      await refreshCase('throws',
          (old, payload) async => throw StateError('e2e backend down'),
          maxMs: 15000);
      // reset() removes the push token first, which asks the callback for a
      // token once more. Log out here so that error is captured too.
      await SuprSend.reset();
    } finally {
      FlutterError.onError = originalOnError;
    }
    _note('reported errors (throws)',
        reported.map((e) => '${e.library}: ${e.exception}').join('; '));
    expect(
        reported.where((e) => e.library == 'suprsend_flutter_sdk'), isNotEmpty);

    await refreshCase('slow 40s', (old, payload) async {
      await Future<void>.delayed(const Duration(seconds: 40));
      return 'too-late';
    }, minMs: 25000, maxMs: 39000);

    await refreshCase('expires in 5s', (old, payload) async => null,
        expiresIn: 5, mustRefresh: _fullFeatures, maxMs: 15000);

    await SuprSend.reset();
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('10 reset', (tester) async {
    _group = 'reset';
    await _freshSession(tenantId: _validTenant);
    await _step('reset(unsubscribePush: false)',
        () => SuprSend.reset(unsubscribePush: false),
        success: true);
    expect(await SuprSend.isIdentified(), isFalse);
    expect(await SuprSend.getDistinctId(), isNull);
    await _step('track after reset', () => SuprSend.track('e2e_event'),
        success: false);
    await _step('getPreferences after reset',
        () => SuprSend.user.preferences.getPreferences(),
        success: false);
    await _freshSession();
    await _step('reset(unsubscribePush: true)',
        () => SuprSend.reset(unsubscribePush: true),
        success: true);
    await _step('reset twice', () => SuprSend.reset(), success: true);
    print('E2E|$_platform|done|all|note|||distinctId=$_distinctId|');
  }, timeout: timeout);
}
