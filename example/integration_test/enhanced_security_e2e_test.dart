// End-to-end checks with enhanced security mode ON in the workspace: every
// request must carry a signed user token whose scope matches the tenant.
// Run from example/ against a workspace that has the mode enabled:
//
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/enhanced_security_e2e_test.dart -d <device> \
//     --dart-define=E2E_DISTINCT_ID=<user> --dart-define=E2E_OTHER_ID=<another user>
//
// Tokens come from SUPRSEND_AUTH_TOKEN_URL in example/.env
// (GET /authentication-token/<distinct_id>/?tenant_id=<scope>).
//
// Optional --dart-define values:
// - E2E_IOS_SPM=true: the iOS build has the SwiftPM feature set.
// - ES_GROUPS=1,2,...: run only these groups.
//
// Every step prints one line: ES|platform|group|step|status|statusCode|
// errorType|errorMessage|ms|verdict. The verdict is OK or DIFF against the
// expected outcome; nothing is asserted, so every step runs.
// ignore_for_file: avoid_print

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:suprsend_flutter_sdk/suprsend_flutter_sdk.dart';

const _id = String.fromEnvironment('E2E_DISTINCT_ID');
const _otherId = String.fromEnvironment('E2E_OTHER_ID');
const _iosSpm = bool.fromEnvironment('E2E_IOS_SPM');
const _only = String.fromEnvironment('ES_GROUPS');

const _tenant = 't-1';
const _invalidTenant = 'dfgd';
const _category = 'refund-promotion';

final String _platform = defaultTargetPlatform.name;
final bool _fullFeatures =
    defaultTargetPlatform == TargetPlatform.android || _iosSpm;

String _group = '';
int _diffs = 0;
late String _tokenHost;

bool _runs(int group) =>
    _only.isEmpty || _only.split(',').map((g) => g.trim()).contains('$group');

String _clip(String? s) {
  final flat = (s ?? '').replaceAll('\n', ' ').replaceAll('|', '/');
  return flat.length > 160 ? '${flat.substring(0, 160)}…' : flat;
}

void _note(String name, Object? value) =>
    print('ES|$_platform|$_group|$name|note|||${_clip('$value')}||');

/// Runs one SDK call and prints its result. [ok] is the expected outcome.
Future<R> _step<R extends SSResponse>(
  String name,
  Future<R> Function() call, {
  bool? ok,
}) async {
  final sw = Stopwatch()..start();
  final R r = await call();
  sw.stop();
  var verdict = '';
  if (ok != null) {
    if (r.isSuccess == ok) {
      verdict = 'OK';
    } else {
      verdict = 'DIFF expected ${ok ? 'success' : 'error'}';
      _diffs++;
    }
  }
  print('ES|$_platform|$_group|$name|${r.status}|${r.statusCode}|'
      '${r.errorType}|${_clip(r.errorMessage)}|${sw.elapsedMilliseconds}|'
      '$verdict');
  await Future<void>.delayed(const Duration(milliseconds: 500));
  return r;
}

/// A signed token for [id]. [scope] is the token's `scope.tenant_id`: null for
/// none, one tenant, or several separated by commas.
Future<String> _token(String id, {String? scope}) async {
  var uri =
      Uri.parse('$_tokenHost/authentication-token/${Uri.encodeComponent(id)}/');
  if (scope != null) {
    uri = uri.replace(queryParameters: {'tenant_id': scope});
  }
  final r = await http.get(uri).timeout(const Duration(seconds: 15));
  if (r.statusCode != 200) {
    throw StateError('token endpoint answered ${r.statusCode}');
  }
  return (json.decode(r.body) as Map<String, dynamic>)['token'] as String;
}

int _nonce = 0;

/// A JWT-shaped token made here instead of by the backend, expiring in
/// [seconds]. The SDKs only read its `exp` to decide when to refresh, and a
/// workspace with enhanced security off ignores it, so the refresh callback
/// can be checked there as well.
String _localToken(int seconds) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(json.encode(value))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final payload = {
    'entity_type': 'subscriber',
    'entity_id': _id,
    'iat': now,
    'exp': now + seconds,
    'jti': 'local-${_nonce++}',
    'scope': {'tenant_id': null},
  };
  return '${part({'alg': 'none', 'typ': 'JWT'})}.${part(payload)}.local';
}

/// Prints [value] with a verdict: OK when [pass], else DIFF.
void _expect(String name, Object? value, bool pass) {
  if (!pass) _diffs++;
  print('ES|$_platform|$_group|$name|note|||${_clip('$value')}||'
      '${pass ? 'OK' : 'DIFF'}');
}

Future<void> _wait(int seconds, String why) async {
  _note('wait', '$seconds s: $why');
  await Future<void>.delayed(Duration(seconds: seconds));
}

Future<void> _session() async {
  _note('isIdentified', await SuprSend.isIdentified());
  _note('isIdentified(checkUserToken)',
      await SuprSend.isIdentified(checkUserToken: true));
  _note('distinctId', await SuprSend.getDistinctId());
}

/// Whether requests are authorised right now (one track call).
Future<void> _where(String label, {bool? ok}) =>
    _step('track $label', () => SuprSend.track('es_event'), ok: ok);

Future<void> _preferences({required String label}) async {
  final prefs = SuprSend.user.preferences;
  if (!_fullFeatures) {
    await _step('getPreferences ($label)', prefs.getPreferences, ok: false);
    return;
  }
  final loaded =
      await _step('getPreferences ($label)', prefs.getPreferences, ok: true);
  final original = loaded.body?.findCategory(_category)?.preference;
  if (original == null) {
    _note('category $_category', 'not found, skipping updates');
    return;
  }
  final flipped = original == PreferenceOptions.optIn
      ? PreferenceOptions.optOut
      : PreferenceOptions.optIn;
  await _step('updateCategoryPreference -> ${flipped.name} ($label)',
      () => prefs.updateCategoryPreference(_category, flipped),
      ok: true);
  await Future<void>.delayed(const Duration(seconds: 2));
  final reread =
      await _step('getPreferences reread ($label)', prefs.getPreferences);
  _note('persisted ($label)',
      reread.body?.findCategory(_category)?.preference == flipped);
  await _step('updateCategoryPreference restore ($label)',
      () => prefs.updateCategoryPreference(_category, original),
      ok: true);
  await Future<void>.delayed(const Duration(seconds: 2));
  await _step('getOverallChannelPreferences ($label)',
      prefs.getOverallChannelPreferences,
      ok: true);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await dotenv.load();
    _tokenHost = (dotenv.env['SUPRSEND_AUTH_TOKEN_URL'] ?? '')
        .replaceAll(RegExp(r'/+$'), '');
    SuprSend(dotenv.env['SUPRSEND_PUBLIC_KEY']!,
        host: dotenv.env['SUPRSEND_HOST'],
        appName: 'Flutter E2E',
        appVersion: '1.0');
    await SuprSend.enableLogging();
    print('ES|$_platform|setup|config|note|||distinctId=$_id other=$_otherId '
        'fullFeatures=$_fullFeatures groups=${_only.isEmpty ? 'all' : _only}||');
  });

  tearDownAll(() async {
    print('ES|$_platform|done|diffs|note|||$_diffs||');
  });

  testWidgets('1 no token', (tester) async {
    if (!_runs(1)) return;
    _group = 'no-token';
    await SuprSend.reset();
    await _step('identify without token', () => SuprSend.identify(_id),
        ok: false);
    await _session();
    await _where('after failed identify', ok: false);
    await _step('user.set after failed identify',
        () => SuprSend.user.set('es_key', 'x'),
        ok: false);
    await _step('identify without token (tenant $_tenant)',
        () => SuprSend.identify(_id, tenantId: _tenant),
        ok: false);
    await _session();
    await SuprSend.reset();
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('2 wrong tokens', (tester) async {
    if (!_runs(2)) return;
    _group = 'wrong-token';
    await SuprSend.reset();
    // No reset between the failures: a failed identify must not leave a
    // session behind that the next identify would silently reuse.
    await _step('identify with garbage token',
        () => SuprSend.identify(_id, userToken: 'abc.def.ghi'),
        ok: false);
    await _session();
    final others = await _token(_otherId);
    await _step("identify with another user's token",
        () => SuprSend.identify(_id, userToken: others),
        ok: false);
    await _session();
    final noScope = await _token(_id);
    await _step('identify tenant $_tenant with unscoped token',
        () => SuprSend.identify(_id, tenantId: _tenant, userToken: noScope),
        ok: false);
    final t1 = await _token(_id, scope: _tenant);
    await _step('identify default tenant with $_tenant token',
        () => SuprSend.identify(_id, userToken: t1),
        ok: false);
    final def = await _token(_id, scope: 'default');
    await _step('identify tenant null with scope "default" token',
        () => SuprSend.identify(_id, userToken: def),
        ok: false);
    await _step('identify tenant $_tenant with scope "default" token',
        () => SuprSend.identify(_id, tenantId: _tenant, userToken: def),
        ok: false);
    await _session();
    // Recovery: the next identify with a good token must work. The tenant set
    // by the failed call above must not stick.
    await _step('identify with valid token after failures',
        () => SuprSend.identify(_id, userToken: noScope),
        ok: true);
    await _where('after recovery', ok: true);
    await _step('reset', SuprSend.reset, ok: true);
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('3 valid token, default tenant', (tester) async {
    if (!_runs(3)) return;
    _group = 'default';
    await SuprSend.reset();
    Future<String?> refresh(String old, Map<String, dynamic> payload) =>
        _token(_id);
    final token = await _token(_id);
    await _step(
        'identify with token',
        () =>
            SuprSend.identify(_id, userToken: token, refreshUserToken: refresh),
        ok: true);
    await _session();
    await _step('track', () => SuprSend.track('es_event'), ok: true);
    await _step('track with properties',
        () => SuprSend.track('es_event', {'plan': 'pro', 'n': 2}),
        ok: true);
    await _step(
        'track with tenant $_tenant option (out of scope)',
        () => SuprSend.track(
            'es_event', null, const TrackOptions(tenantId: _tenant)),
        ok: false);
    final u = SuprSend.user;
    await _step('user.set', () => u.set('es_plan', 'pro'), ok: true);
    await _step('user.setOnce', () => u.setOnce('es_first', 'x'), ok: true);
    await _step('user.increment', () => u.increment('es_count', 1), ok: true);
    await _step('user.append', () => u.append('es_tags', 'a'), ok: true);
    await _step('user.remove', () => u.remove('es_tags', 'a'), ok: true);
    await _step('user.unset',
        () => u.unset(['es_plan', 'es_first', 'es_count', 'es_tags', 'es_key']),
        ok: true);
    await _step('addEmail', () => u.addEmail('es-e2e@example.com'), ok: true);
    await _step('removeEmail', () => u.removeEmail('es-e2e@example.com'),
        ok: true);
    await _step('addSMS', () => u.addSMS('+918989898989'), ok: true);
    await _step('removeSMS', () => u.removeSMS('+918989898989'), ok: true);
    await _step('setPreferredLanguage', () => u.setPreferredLanguage('en'),
        ok: true);
    await _step('setTimezone', () => u.setTimezone('Asia/Kolkata'), ok: true);
    await _preferences(label: 'default');
    if (_fullFeatures) {
      await _step(
          'getPreferences(tenantId: $_tenant) with unscoped token',
          () => SuprSend.user.preferences
              .getPreferences(const PreferenceArgs(tenantId: _tenant)));
    }

    await _step('changeTenant($_tenant) out of scope',
        () => SuprSend.changeTenant(_tenant));
    await _where('on $_tenant with unscoped token', ok: false);
    await _step('changeTenant(null) back', () => SuprSend.changeTenant(null));
    await _where('back on default', ok: true);
    if (_fullFeatures) {
      await _step(
          'changeTenant($_tenant, copy) out of scope',
          () => SuprSend.changeTenant(_tenant,
              pushTokenAction: PushTokenAction.copy));
      await _where('after out-of-scope copy');
      await SuprSend.changeTenant(null);
      await _step(
          'changeTenant($_tenant, move) out of scope',
          () => SuprSend.changeTenant(_tenant,
              pushTokenAction: PushTokenAction.move));
      await _where('after out-of-scope move');
      await SuprSend.changeTenant(null);
      await _where('back on default after copy/move attempts', ok: true);
    }
    await _step('reset', SuprSend.reset, ok: true);
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('4 valid token, tenant t-1', (tester) async {
    if (!_runs(4)) return;
    _group = 'tenant';
    await SuprSend.reset();
    Future<String?> refresh(String old, Map<String, dynamic> payload) =>
        _token(_id, scope: _tenant);
    final token = await _token(_id, scope: _tenant);
    await _step(
        'identify tenant $_tenant with $_tenant token',
        () => SuprSend.identify(_id,
            tenantId: _tenant, userToken: token, refreshUserToken: refresh),
        ok: true);
    await _where('on $_tenant', ok: true);
    await _step('user.set', () => SuprSend.user.set('es_plan', 'pro'),
        ok: true);
    await _step('user.unset', () => SuprSend.user.unset('es_plan'), ok: true);
    await _step(
        'track with tenant $_invalidTenant option (out of scope)',
        () => SuprSend.track(
            'es_event', null, const TrackOptions(tenantId: _invalidTenant)),
        ok: false);
    await _preferences(label: _tenant);
    await _step(
        'changeTenant(null) out of scope', () => SuprSend.changeTenant(null));
    await _where('on default with $_tenant token', ok: false);
    await _step(
        'changeTenant($_tenant) back', () => SuprSend.changeTenant(_tenant));
    await _where('back on $_tenant', ok: true);
    await _step('reset', SuprSend.reset, ok: true);
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('5 multi-tenant token', (tester) async {
    if (!_runs(5)) return;
    _group = 'multi';
    await SuprSend.reset();
    const scope = 'default,$_tenant';
    Future<String?> refresh(String old, Map<String, dynamic> payload) =>
        _token(_id, scope: scope);
    final token = await _token(_id, scope: scope);
    await _step(
        'identify tenant "default" with [default, $_tenant] token',
        () => SuprSend.identify(_id,
            tenantId: 'default', userToken: token, refreshUserToken: refresh),
        ok: true);
    await _where('on "default"', ok: true);
    await _step('changeTenant($_tenant)', () => SuprSend.changeTenant(_tenant));
    await _where('on $_tenant', ok: true);
    await _step(
        'changeTenant("default")', () => SuprSend.changeTenant('default'));
    await _where('on "default" again', ok: true);
    await _step('changeTenant(null)', () => SuprSend.changeTenant(null));
    await _where('on null tenant (scope has "default", not null)', ok: false);
    await SuprSend.changeTenant('default');
    if (_fullFeatures) {
      await _step(
          'changeTenant($_tenant, copy)',
          () => SuprSend.changeTenant(_tenant,
              pushTokenAction: PushTokenAction.copy),
          ok: true);
      await _where('after copy to $_tenant', ok: true);
      await _step(
          'changeTenant("default", move)',
          () => SuprSend.changeTenant('default',
              pushTokenAction: PushTokenAction.move),
          ok: true);
      await _where('after move to "default"', ok: true);
      await _step(
          'changeTenant($_invalidTenant, copy) out of scope',
          () => SuprSend.changeTenant(_invalidTenant,
              pushTokenAction: PushTokenAction.copy));
      await _where('after out-of-scope copy');
      await SuprSend.changeTenant('default');
      await _step(
          'changeTenant($_invalidTenant, move) out of scope',
          () => SuprSend.changeTenant(_invalidTenant,
              pushTokenAction: PushTokenAction.move));
      await _where('after out-of-scope move');
      await SuprSend.changeTenant('default');
    }
    await _step('changeTenant($_invalidTenant) out of scope',
        () => SuprSend.changeTenant(_invalidTenant));
    await _where('on $_invalidTenant', ok: false);
    await SuprSend.changeTenant('default');
    await _where('back on "default"', ok: true);
    await _step('reset', SuprSend.reset, ok: true);

    _group = 'invalid-tenant';
    final bad = await _token(_id, scope: _invalidTenant);
    await _step('identify tenant $_invalidTenant with $_invalidTenant token',
        () => SuprSend.identify(_id, tenantId: _invalidTenant, userToken: bad));
    await _where('on $_invalidTenant');
    if (_fullFeatures) {
      await _step('getPreferences on $_invalidTenant',
          SuprSend.user.preferences.getPreferences,
          ok: false);
    }
    await _step('reset', SuprSend.reset);
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('6 token expires, no refresh callback', (tester) async {
    if (!_runs(6)) return;
    _group = 'expiry-no-callback';
    await SuprSend.reset();
    final token = await _token(_id);
    await _step('identify with token, no callback',
        () => SuprSend.identify(_id, userToken: token),
        ok: true);
    await _where('while valid', ok: true);
    // A second identify for the same user only swaps the token.
    final second = await _token(_id);
    await _step('identify again with a newer token',
        () => SuprSend.identify(_id, userToken: second),
        ok: true);
    await _where('with newer token', ok: true);
    await _wait(125, 'until the token has expired');
    await _where('after expiry', ok: false);
    await _step('user.set after expiry', () => SuprSend.user.set('es_k', 'v'),
        ok: false);
    await _session();
    final fresh = await _token(_id);
    await _step('identify again with a fresh token',
        () => SuprSend.identify(_id, userToken: fresh),
        ok: true);
    await _where('after fresh token', ok: true);
    await _step('reset', SuprSend.reset, ok: true);

    final expired = token; // > 2 minutes old by now
    await _step('identify with an expired token, no callback',
        () => SuprSend.identify(_id, userToken: expired),
        ok: false);
    await _session();
    var calls = 0;
    await _step(
        'identify with an expired token, callback returns a fresh one',
        () => SuprSend.identify(_id, userToken: expired,
                refreshUserToken: (old, payload) {
              calls++;
              return _token(_id);
            }),
        ok: true);
    _note('refresh calls', calls);
    await _where('after refresh at identify', ok: true);
    await _step('reset', SuprSend.reset, ok: true);
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('7 token expires, callback gives nothing', (tester) async {
    if (!_runs(7)) return;
    _group = 'expiry-bad-callback';
    await SuprSend.reset();
    var mode = 'null';
    final calls = <String>[];
    final reported = <FlutterErrorDetails>[];
    final originalOnError = FlutterError.onError;
    FlutterError.onError = reported.add;
    try {
      final token = await _token(_id);
      await _step(
          'identify with token and callback',
          () => SuprSend.identify(_id, userToken: token,
                  refreshUserToken: (old, payload) async {
                calls.add(mode);
                switch (mode) {
                  case 'null':
                    return null;
                  case 'blank':
                    return '   ';
                  case 'garbage':
                    return 'abc.def.ghi';
                  case 'throws':
                    throw StateError('token backend down');
                  default:
                    return _token(_id);
                }
              }),
          ok: true);
      await _where('while valid', ok: true);
      await _wait(125, 'until the token has expired');
      for (final m in ['null', 'blank', 'throws', 'garbage']) {
        mode = m;
        final before = calls.length;
        await _where('after expiry, callback $m', ok: false);
        _note('refresh calls ($m)', calls.length - before);
      }
      _note(
          'reported errors',
          reported
              .map((e) => '${e.library}: ${e.exception}')
              .toSet()
              .join('; '));
      await _session();
      mode = 'null';
      await _step(
          'reset with an expired token (callback null)', SuprSend.reset);
      await _session();
      // Clean up properly: the reset above couldn't detach the push token.
      final fresh = await _token(_id);
      await _step('identify with a fresh token',
          () => SuprSend.identify(_id, userToken: fresh),
          ok: true);
      await _step('reset', SuprSend.reset, ok: true);
    } finally {
      FlutterError.onError = originalOnError;
    }
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('8 token refreshed by the callback', (tester) async {
    if (!_runs(8)) return;
    _group = 'refresh';
    await SuprSend.reset();
    final calls = <String>[];
    final token = await _token(_id);
    await _step(
        'identify with token and callback',
        () => SuprSend.identify(_id, userToken: token,
                refreshUserToken: (old, payload) async {
              calls.add('old_matches=${old == token} '
                  'entity_id=${payload['entity_id']} '
                  'scope=${payload['scope']} exp=${payload['exp']}');
              return _token(_id);
            }),
        ok: true);
    await _where('while fresh', ok: true);
    _note('refresh calls while fresh', calls.length);
    await _wait(95, 'into the 30 s window before expiry');
    await _where('inside the refresh window', ok: true);
    _note('refresh calls inside the window', '${calls.length} $calls');
    await _wait(35, 'until the first token has expired');
    await _where('after the first token expired', ok: true);
    await _step(
        'user.set after refresh', () => SuprSend.user.set('es_refreshed', true),
        ok: true);
    await _step('user.unset', () => SuprSend.user.unset('es_refreshed'),
        ok: true);
    _note('refresh calls in total', calls.length);
    await _step('reset', SuprSend.reset, ok: true);
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('9 returning user with a bad token', (tester) async {
    if (!_runs(9)) return;
    _group = 'returning-user';
    await SuprSend.reset();
    // Make this device know the user first: one good identify, then logout.
    final good = await _token(_id);
    await _step('identify with valid token',
        () => SuprSend.identify(_id, userToken: good),
        ok: true);
    await _step('reset', SuprSend.reset, ok: true);

    await _step('identify again without token', () => SuprSend.identify(_id),
        ok: false);
    await _session();
    await _where('after identify without token', ok: false);
    await SuprSend.reset();

    await _step('identify again with garbage token',
        () => SuprSend.identify(_id, userToken: 'abc.def.ghi'),
        ok: false);
    await _session();
    await _where('after identify with garbage token', ok: false);
    await SuprSend.reset();

    final others = await _token(_otherId);
    await _step("identify again with another user's token",
        () => SuprSend.identify(_id, userToken: others),
        ok: false);
    await _session();
    await _where("after identify with another user's token", ok: false);
    await SuprSend.reset();
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('10 token update keeps the refresh callback', (tester) async {
    if (!_runs(10)) return;
    _group = 'token-update';
    await SuprSend.reset();
    var calls = 0;
    final old = await _token(_id);
    final first = await _token(_id);
    await _step(
        'identify with token and callback',
        () => SuprSend.identify(_id, userToken: first,
                refreshUserToken: (o, payload) {
              calls++;
              return _token(_id);
            }),
        ok: true);
    final second = await _token(_id);
    await _step('identify again with a newer token, no callback',
        () => SuprSend.identify(_id, userToken: second),
        ok: true);
    await _where('with the newer token', ok: true);
    await _wait(125, 'until the newer token has expired');
    await _where('after expiry (callback from the first identify)', ok: true);
    _note('refresh calls', calls);
    await _step('reset', SuprSend.reset);

    calls = 0;
    await _step(
        'identify with an expired token, callback returns a fresh one',
        () => SuprSend.identify(_id, userToken: old,
                refreshUserToken: (o, payload) {
              calls++;
              return _token(_id);
            }),
        ok: true);
    _note('refresh calls at identify', calls);
    await _where('after identify with expired token + callback', ok: true);
    _note('refresh calls after track', calls);
    await _step('reset', SuprSend.reset, ok: true);
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('11 logout after the token expired', (tester) async {
    if (!_runs(11)) return;
    _group = 'logout-expired';
    await SuprSend.reset();
    var calls = 0;
    final first = await _token(_id);
    await _step(
        'identify with token and callback',
        () => SuprSend.identify(_id, userToken: first,
                refreshUserToken: (o, payload) {
              calls++;
              return _token(_id);
            }),
        ok: true);
    await _where('while valid', ok: true);
    await _wait(125, 'until the token has expired');
    // No other call in between: reset itself has to refresh the token to
    // remove the push token on the server.
    await _step('reset right after expiry', SuprSend.reset);
    _note('refresh calls during reset', calls);
    await _wait(5, 'let the removal land');
  }, timeout: const Timeout(Duration(minutes: 4)));

  // Needs no token endpoint: also runs with enhanced security off.
  testWidgets('12 refresh callback with locally made tokens', (tester) async {
    if (!_runs(12)) return;
    _group = 'callback-local';
    await SuprSend.reset();
    var calls = 0;
    Future<String?> refresh(String old, Map<String, dynamic> payload) async {
      calls++;
      return _localToken(600);
    }

    // The signed-in user gets a newer token without a callback: the callback
    // from the first identify stays in use.
    await _step(
        'identify with token and callback',
        () => SuprSend.identify(_id,
            userToken: _localToken(40), refreshUserToken: refresh));
    await _step('identify again with a newer token, no callback',
        () => SuprSend.identify(_id, userToken: _localToken(40)));
    await _wait(45, 'until the newer token has expired');
    await _where('after expiry');
    _expect('refresh calls after a token update without a callback', calls,
        calls >= 1);
    await _step('reset', SuprSend.reset);

    // Logout right after expiry, with no call in between: reset itself asks
    // for a new token to remove the push token.
    calls = 0;
    await _step(
        'identify with token and callback',
        () => SuprSend.identify(_id,
            userToken: _localToken(40), refreshUserToken: refresh));
    await _where('while valid');
    _note('refresh calls while valid', calls);
    await _wait(45, 'until the token has expired');
    await _step('reset right after expiry', SuprSend.reset);
    _expect('refresh calls during reset', calls, calls >= 1);
  }, timeout: const Timeout(Duration(minutes: 4)));
}
