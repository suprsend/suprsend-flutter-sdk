import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suprsend_flutter_sdk/src/version.dart';
import 'package:suprsend_flutter_sdk/suprsend_flutter_sdk.dart';

const _channel = MethodChannel('suprsend_flutter_sdk');

// A JWT whose payload is [payload]; the header and signature aren't checked.
String _jwt(Map<String, dynamic> payload) {
  String part(Object json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'ES256'})}.${part(payload)}.signature';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  final replies = <String, Object?>{};
  Object? configureError;
  // Runs inside the mocked native `reset`, before it replies.
  Future<void> Function()? duringReset;
  final reportedErrors = <FlutterErrorDetails>[];
  final originalOnError = FlutterError.onError;

  setUp(() async {
    replies.clear();
    configureError = null;
    duringReset = null;
    reportedErrors.clear();
    FlutterError.onError = reportedErrors.add;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'configure' && configureError != null) {
        throw configureError!;
      }
      if (call.method == 'reset') await duringReset?.call();
      return replies[call.method];
    });
    // The callback is static: drop the one a previous test left behind.
    await SuprSend.reset();
    calls.clear();
  });

  tearDown(() {
    FlutterError.onError = originalOnError;
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(_channel, null);
  });

  // Sends a call from the native side and returns Dart's decoded reply.
  Future<Object?> callFromNative(String method, Object? arguments) {
    final completer = Completer<Object?>();
    messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(MethodCall(method, arguments)),
      (data) => completer.complete(_channel.codec.decodeEnvelope(data!)),
    );
    return completer.future;
  }

  group('SuprSend factory', () {
    test('an empty public key throws without calling native', () async {
      expect(() => SuprSend(''), throwsArgumentError);
      expect(() => SuprSend('   '), throwsArgumentError);
      await pumpEventQueue();
      expect(calls, isEmpty);
    });

    test('sends configure with the SDK name and version', () async {
      SuprSend('pk', host: 'https://h', appName: 'App', appVersion: '1.0');
      await pumpEventQueue();

      expect(calls.single.method, 'configure');
      expect(calls.single.arguments, {
        'publicKey': 'pk',
        'host': 'https://h',
        'appName': 'App',
        'appVersion': '1.0',
        'sdkName': kSuprSendSdkName,
        'sdkVersion': kSuprSendSdkVersion,
      });
      expect(reportedErrors, isEmpty);
    });

    test('a native configure failure is reported, not thrown', () async {
      configureError = PlatformException(
          code: 'invalid_argument', message: 'publicKey cannot be empty');
      SuprSend('pk');
      await pumpEventQueue();

      expect(reportedErrors.single.exception, isA<PlatformException>());
      expect(reportedErrors.single.library, 'suprsend_flutter_sdk');
    });
  });

  group('identify', () {
    test('sends its arguments', () async {
      replies['identify'] = {'status': 'success', 'statusCode': 202};
      final res =
          await SuprSend.identify('u1', userToken: 'token', tenantId: 'acme');
      await SuprSend.identify('u2',
          refreshUserToken: (oldUserToken, tokenPayload) async => 'new');

      expect(res.isSuccess, isTrue);
      expect(res.statusCode, 202);
      expect(calls.map((c) => c.arguments).toList(), [
        {
          'distinctId': 'u1',
          'userToken': 'token',
          'tenantId': 'acme',
          'hasRefreshUserToken': false,
        },
        {
          'distinctId': 'u2',
          'userToken': null,
          'tenantId': null,
          'hasRefreshUserToken': true,
        },
      ]);
    });
  });

  group('refreshUserToken from native', () {
    final oldToken = _jwt({
      'distinct_id': 'u1',
      'scope': {'tenant_id': 'acme'},
    });

    test('calls the callback with the token and its payload', () async {
      String? receivedToken;
      Map<String, dynamic>? receivedPayload;
      await SuprSend.identify('u1', userToken: oldToken,
          refreshUserToken: (oldUserToken, tokenPayload) async {
        receivedToken = oldUserToken;
        receivedPayload = tokenPayload;
        return 'new-token';
      });

      final reply =
          await callFromNative('refreshUserToken', {'oldUserToken': oldToken});

      expect(reply, 'new-token');
      expect(receivedToken, oldToken);
      expect(receivedPayload, {
        'distinct_id': 'u1',
        'scope': {'tenant_id': 'acme'},
      });
    });

    test('a token that is not a JWT gives an empty payload', () async {
      Map<String, dynamic>? receivedPayload;
      await SuprSend.identify('u1',
          refreshUserToken: (oldUserToken, tokenPayload) async {
        receivedPayload = tokenPayload;
        return null;
      });

      final reply = await callFromNative(
          'refreshUserToken', {'oldUserToken': 'not-a-jwt'});

      expect(reply, isNull);
      expect(receivedPayload, isEmpty);
    });

    test('a callback that throws replies null and is reported', () async {
      await SuprSend.identify('u1',
          refreshUserToken: (oldUserToken, tokenPayload) async =>
              throw StateError('backend down'));

      final reply =
          await callFromNative('refreshUserToken', {'oldUserToken': oldToken});

      expect(reply, isNull);
      expect(reportedErrors.single.exception, isA<StateError>());
      expect(reportedErrors.single.library, 'suprsend_flutter_sdk');
    });

    test('reset forgets the callback', () async {
      var called = false;
      await SuprSend.identify('u1',
          refreshUserToken: (oldUserToken, tokenPayload) async {
        called = true;
        return 'new-token';
      });
      await SuprSend.reset();

      final reply =
          await callFromNative('refreshUserToken', {'oldUserToken': oldToken});

      expect(reply, isNull);
      expect(called, isFalse);
    });

    test('reset still answers a refresh asked for during the logout', () async {
      await SuprSend.identify('u1',
          userToken: oldToken,
          refreshUserToken: (oldUserToken, tokenPayload) async => 'new-token');
      Object? replyDuringReset;
      duringReset = () async {
        replyDuringReset = await callFromNative(
            'refreshUserToken', {'oldUserToken': oldToken});
      };

      await SuprSend.reset();

      expect(replyDuringReset, 'new-token');
      expect(
          await callFromNative('refreshUserToken', {'oldUserToken': oldToken}),
          isNull);
    });

    test('reset keeps the callback of an identify that started meanwhile',
        () async {
      await SuprSend.identify('u1',
          refreshUserToken: (oldUserToken, tokenPayload) async => 'token-u1');

      final reset = SuprSend.reset();
      await SuprSend.identify('u2',
          refreshUserToken: (oldUserToken, tokenPayload) async => 'token-u2');
      await reset;

      expect(
          await callFromNative('refreshUserToken', {'oldUserToken': oldToken}),
          'token-u2');
    });

    test('identifying the same user again without a callback keeps it',
        () async {
      var refreshes = 0;
      await SuprSend.identify('u1', userToken: oldToken,
          refreshUserToken: (oldUserToken, tokenPayload) async {
        refreshes++;
        return 'new-token';
      });
      await SuprSend.identify('u1', userToken: 'newer-token');

      final reply =
          await callFromNative('refreshUserToken', {'oldUserToken': oldToken});

      expect(reply, 'new-token');
      expect(refreshes, 1);
      // Native is told no callback came with this call, so it keeps its own.
      expect((calls.last.arguments as Map)['hasRefreshUserToken'], isFalse);
    });

    test('a new callback replaces the earlier one', () async {
      await SuprSend.identify('u1',
          userToken: oldToken,
          refreshUserToken: (oldUserToken, tokenPayload) async => 'first');
      await SuprSend.identify('u1',
          userToken: 'newer-token',
          refreshUserToken: (oldUserToken, tokenPayload) async => 'second');

      expect(
          await callFromNative('refreshUserToken', {'oldUserToken': oldToken}),
          'second');
    });

    test('an identify that native rejects keeps the callback in use', () async {
      await SuprSend.identify('u1',
          refreshUserToken: (oldUserToken, tokenPayload) async => 'token-u1');
      replies['identify'] = {
        'status': 'error',
        'errorType': 'VALIDATION_ERROR',
        'errorMessage':
            'User already loggedin, reset current user to login new user',
      };

      final res = await SuprSend.identify('u2',
          refreshUserToken: (oldUserToken, tokenPayload) async => 'token-u2');

      expect(res.isSuccess, isFalse);
      expect(
          await callFromNative('refreshUserToken', {'oldUserToken': oldToken}),
          'token-u1');
    });

    test('an identify that throws keeps the callback in use', () async {
      await SuprSend.identify('u1',
          refreshUserToken: (oldUserToken, tokenPayload) async => 'token-u1');
      messenger.setMockMethodCallHandler(_channel, (call) async {
        throw PlatformException(code: 'failed');
      });

      await expectLater(
          SuprSend.identify('u2',
              refreshUserToken: (oldUserToken, tokenPayload) async =>
                  'token-u2'),
          throwsA(isA<PlatformException>()));

      expect(
          await callFromNative('refreshUserToken', {'oldUserToken': oldToken}),
          'token-u1');
    });
  });

  group('session methods', () {
    test('reset, isIdentified and getDistinctId', () async {
      replies['reset'] = {'status': 'success'};
      replies['isIdentified'] = true;
      replies['getDistinctId'] = 'u1';

      expect((await SuprSend.reset(unsubscribePush: false)).isSuccess, isTrue);
      expect(await SuprSend.isIdentified(checkUserToken: true), isTrue);
      expect(await SuprSend.getDistinctId(), 'u1');

      expect(calls.map((c) => [c.method, c.arguments]).toList(), [
        [
          'reset',
          {'unsubscribePush': false}
        ],
        [
          'isIdentified',
          {'checkUserToken': true}
        ],
        ['getDistinctId', null],
      ]);
    });

    test('isIdentified is false when native replies null', () async {
      expect(await SuprSend.isIdentified(), isFalse);
    });
  });

  group('push messages', () {
    test('Android hands a SuprSend push to native as strings', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      replies['handlePushMessage'] = true;

      final shown = await SuprSend.push.handleMessage(
          {'supr_send_n_pl': '{"id":"n1"}', 'count': 2, 'x': null});

      expect(shown, isTrue);
      expect(calls.single.method, 'handlePushMessage');
      expect(calls.single.arguments, {
        'data': {'supr_send_n_pl': '{"id":"n1"}', 'count': '2'}
      });
    });

    test('a push that is not from SuprSend is not sent to native', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(await SuprSend.push.handleMessage({'title': 'other'}), isFalse);
      expect(calls, isEmpty);
    });

    test('iOS does nothing', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(
          await SuprSend.push.handleMessage({'supr_send_n_pl': '{}'}), isFalse);
      expect(calls, isEmpty);
    });

    test('isSuprSendMessage recognises Android and iOS pushes', () {
      expect(SuprSend.push.isSuprSendMessage({'supr_send_n_pl': '{}'}), isTrue);
      expect(SuprSend.push.isSuprSendMessage({'via_suprsend': true}), isTrue);
      expect(SuprSend.push.isSuprSendMessage({'title': 'other'}), isFalse);
    });
  });

  group('push tokens', () {
    test('iOS uses the APNs methods', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await SuprSend.user.addPush('apns');
      await SuprSend.user.removePush('apns');

      expect(calls.map((c) => [c.method, c.arguments]).toList(), [
        [
          'addiOSPush',
          {'token': 'apns'}
        ],
        [
          'removeiOSPush',
          {'token': 'apns'}
        ],
      ]);
    });

    test('Android uses the FCM methods', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await SuprSend.user.addPush('fcm');
      await SuprSend.user.removePush('fcm');

      expect(calls.map((c) => [c.method, c.arguments]).toList(), [
        [
          'setAndroidFcmPush',
          {'token': 'fcm'}
        ],
        [
          'removeAndroidFcmPush',
          {'token': 'fcm'}
        ],
      ]);
    });
  });
}
