import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suprsend_flutter_sdk/suprsend_flutter_sdk.dart';

const _channel = MethodChannel('suprsend_flutter_sdk');

// A category as Android sends it: digest schedule options and properties are lists.
const _androidCategory = {
  'name': 'Newsletter',
  'category': 'newsletter',
  'description': 'Weekly news',
  'preference': 'opt_in',
  'is_editable': true,
  'channels': [
    {'channel': 'email', 'preference': 'opt_out', 'is_editable': true},
  ],
  'digest_schedule_options': [
    {
      'id': 'daily',
      'label': 'Daily',
      'frequency': 'daily',
      'interval': 1,
      'time': {
        'edit_policy': 'editable',
        'default_value': '09:00',
        'value': ''
      },
      'weekdays': {
        'edit_policy': 'locked',
        'default_value': ['mo', 'tu'],
      },
      'monthdays': {
        'default_value': [
          {
            'pos': -1,
            'day': ['fr']
          },
        ],
      },
      'is_default': true,
      'is_user_selected': false,
    },
    {
      'id': 'instant',
      'label': 'Instantly',
      'frequency': 'instantly',
      'is_default': false,
      'is_user_selected': true,
    },
    {'label': 'malformed: no id'},
  ],
  'properties': [
    {
      'key': 'region',
      'value': ['us', 'eu'],
      'label': 'Region',
      'edit_policy': 'editable',
      'is_optional': false,
      'is_overridden': true,
      'value_type': 'list_choice',
      'default_value': ['us'],
      'choices': [
        {'label': 'US', 'value': 'us'},
      ],
    },
  ],
};

Map<String, dynamic> _preferenceJson(Map<String, dynamic> category) => {
      'sections': [
        {
          'name': 'Marketing',
          'subcategories': [category],
        },
      ],
      'channel_preferences': [
        {'channel': 'email', 'is_restricted': true},
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  Object? reply;

  setUp(() {
    calls.clear();
    reply = null;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return reply;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  group('channel arguments', () {
    test('preference methods', () async {
      final prefs = SuprSend.user.preferences;
      await prefs.getPreferences(const PreferenceArgs(
          tenantId: 't1',
          showOptOutChannels: false,
          tags: 'news',
          locale: 'en'));
      await prefs.getCategories(const CategoryArgs(limit: 10, offset: 20));
      await prefs.getCategory('newsletter');
      await prefs.getOverallChannelPreferences();
      await prefs.updateCategoryPreference(
          'newsletter', PreferenceOptions.optOut);
      await prefs.updateChannelPreferenceInCategory(
          'email', PreferenceOptions.optIn, 'newsletter');
      await prefs.updateOverallChannelPreference(
          'sms', ChannelLevelPreferenceOptions.required);
      await prefs.updateDigestScheduleInCategory(
        'newsletter',
        const UpdateCategoryDigestSchedulePayload(
          id: 'weekly',
          time: '10:00',
          weekdays: [WeekDay.monday],
          monthdays: [
            MonthDay(pos: 1, day: [WeekDay.friday])
          ],
        ),
      );
      await prefs.updatePropertiesInCategory('newsletter', [
        UpdateCategoryPropertyPayload(key: 'region', value: 'us'),
        UpdateCategoryPropertyPayload(key: 'count', value: 3),
        UpdateCategoryPropertyPayload(key: 'tags', value: ['a', 'b']),
      ]);

      expect(calls.map((c) => [c.method, c.arguments]).toList(), [
        [
          'getPreferences',
          {
            'args': {
              'tenantId': 't1',
              'showOptOutChannels': false,
              'tags': 'news',
              'locale': 'en',
            },
          },
        ],
        [
          'getCategories',
          {
            'args': {
              'tenantId': null,
              'showOptOutChannels': null,
              'tags': null,
              'locale': null,
              'limit': 10,
              'offset': 20,
            },
          },
        ],
        [
          'getCategory',
          {'category': 'newsletter', 'args': null},
        ],
        [
          'getOverallChannelPreferences',
          {'args': null},
        ],
        [
          'updateCategoryPreference',
          {'category': 'newsletter', 'preference': 'opt_out', 'args': null},
        ],
        [
          'updateChannelPreferenceInCategory',
          {
            'channel': 'email',
            'preference': 'opt_in',
            'category': 'newsletter',
            'args': null,
          },
        ],
        [
          'updateOverallChannelPreference',
          {'channel': 'sms', 'preference': 'required', 'args': null},
        ],
        [
          'updateDigestScheduleInCategory',
          {
            'category': 'newsletter',
            'digestSchedule': {
              'id': 'weekly',
              'time': '10:00',
              'dtstart': null,
              'weekdays': ['mo'],
              'monthdays': [
                {
                  'pos': 1,
                  'day': ['fr']
                },
              ],
            },
            'args': null,
          },
        ],
        [
          'updatePropertiesInCategory',
          {
            'category': 'newsletter',
            'properties': [
              {'key': 'region', 'value': 'us'},
              {'key': 'count', 'value': 3},
              {
                'key': 'tags',
                'value': ['a', 'b']
              },
            ],
            'args': null,
          },
        ],
      ]);
    });

    test('track, changeTenant, Slack and MS Teams', () async {
      await SuprSend.track('e', {'k': 1}, const TrackOptions(tenantId: 't2'));
      await SuprSend.track('plain');
      await SuprSend.changeTenant('t3', pushTokenAction: PushTokenAction.move);
      await SuprSend.changeTenant('t4');
      await SuprSend.changeTenant(null);
      final slack = {'email': 'a@b.com', 'access_token': 'xoxb'};
      await SuprSend.user.addSlack(slack);
      await SuprSend.user.removeSlack(slack);
      await SuprSend.user.addMSTeams({
        'incoming_webhook': {'url': 'u'}
      });
      await SuprSend.user.removeMSTeams({
        'incoming_webhook': {'url': 'u'}
      });

      expect(calls.map((c) => [c.method, c.arguments]).toList(), [
        [
          'track',
          {
            'event': 'e',
            'properties': {'k': 1},
            'tenantId': 't2'
          },
        ],
        [
          'track',
          {'event': 'plain', 'properties': null, 'tenantId': null},
        ],
        [
          'changeTenant',
          {'tenantId': 't3', 'pushTokenAction': 'move'},
        ],
        [
          'changeTenant',
          {'tenantId': 't4', 'pushTokenAction': 'none'},
        ],
        [
          'changeTenant',
          {'tenantId': null, 'pushTokenAction': 'none'},
        ],
        [
          'addSlack',
          {'value': slack}
        ],
        [
          'removeSlack',
          {'value': slack}
        ],
        [
          'addMSTeams',
          {
            'value': {
              'incoming_webhook': {'url': 'u'}
            }
          },
        ],
        [
          'removeMSTeams',
          {
            'value': {
              'incoming_webhook': {'url': 'u'}
            }
          },
        ],
      ]);
    });

    test('changeTenant returns the native response', () async {
      reply = {
        'status': 'error',
        'errorType': 'UNSUPPORTED_ACTION',
        'errorMessage': 'not supported',
      };
      final res = await SuprSend.changeTenant('t',
          pushTokenAction: PushTokenAction.copy);
      expect(res.isSuccess, isFalse);
      expect(res.errorType, 'UNSUPPORTED_ACTION');
    });

    test('invalid property values throw', () {
      expect(() => UpdateCategoryPropertyPayload(key: 'k', value: true),
          throwsArgumentError);
      expect(() => UpdateCategoryPropertyPayload(key: 'k', value: [1]),
          throwsArgumentError);
    });
  });

  group('parsing', () {
    test('Android-shaped preference data', () async {
      reply = {
        'status': 'success',
        'statusCode': 200,
        'body': json.encode(_preferenceJson(_androidCategory)),
      };
      final res = await SuprSend.user.preferences.getPreferences();
      expect(res.isSuccess, isTrue);
      expect(res.statusCode, 200);

      final data = res.body!;
      expect(data.sections!.single.name, 'Marketing');
      expect(data.channelPreferences!.single.isRestricted, isTrue);

      final category = data.findCategory('newsletter')!;
      expect(category.name, 'Newsletter');
      expect(category.preference, PreferenceOptions.optIn);
      expect(category.isEditable, isTrue);
      expect(category.channels!.single.preference, PreferenceOptions.optOut);

      // The malformed option (no id) is skipped.
      final schedules = category.digestScheduleOptions!;
      expect(schedules.map((s) => s.id), ['daily', 'instant']);
      final daily = schedules.first;
      expect(daily.frequency, DigestFrequency.daily);
      expect(daily.interval, 1);
      expect(daily.time!.editPolicy, EditPolicy.editable);
      expect(daily.time!.defaultValue, '09:00');
      expect(daily.time!.value, isNull, reason: '"" means not set');
      expect(daily.weekdays!.defaultValue, [WeekDay.monday, WeekDay.tuesday]);
      expect(daily.monthdays!.defaultValue!.single.pos, -1);
      expect(daily.monthdays!.defaultValue!.single.day, [WeekDay.friday]);
      expect(schedules.last.interval, isNull);
      expect(schedules.last.isUserSelected, isTrue);

      final property = category.properties!.single;
      expect(property.key, 'region');
      expect(property.value, ['us', 'eu']);
      expect(property.valueType, PropertyValueType.listChoice);
      expect(property.isOverridden, isTrue);
      expect(property.choices!.single.value, 'us');
    });

    test('Swift-shaped category: single digest_schedule and properties', () {
      final swiftCategory = Map<String, dynamic>.of(_androidCategory)
        ..remove('digest_schedule_options')
        ..['digest_schedule'] =
            (_androidCategory['digest_schedule_options'] as List).first
        ..['properties'] = (_androidCategory['properties'] as List).first;

      final category = PreferenceCategory.fromJson(swiftCategory);
      expect(category.digestScheduleOptions!.single.id, 'daily');
      expect(category.properties!.single.key, 'region');
    });

    test('unknown enum values are lenient', () {
      final category = PreferenceCategory.fromJson({
        'name': 'x',
        'category': 'x',
        'preference': 'something_new',
        'is_editable': true,
        'digest_schedule_options': [
          {
            'id': 'a',
            'label': 'A',
            'frequency': 'yearly',
            'is_default': true,
            'is_user_selected': false,
          },
        ],
      });
      expect(category.preference, PreferenceOptions.optOut);
      expect(category.digestScheduleOptions!.single.frequency, isNull);
    });

    test('categories page', () async {
      reply = {
        'status': 'success',
        'body': json.encode({
          'meta': {'count': 1, 'limit': 10, 'offset': 0},
          'results': [_androidCategory],
        }),
      };
      final res = await SuprSend.user.preferences.getCategories();
      expect(res.body!.meta!.count, 1);
      expect(res.body!.results.single.category, 'newsletter');
    });

    test('single category', () async {
      reply = {'status': 'success', 'body': json.encode(_androidCategory)};
      final res = await SuprSend.user.preferences.getCategory('newsletter');
      expect(res.body!.category, 'newsletter');
    });

    test('error response has no body', () async {
      reply = {
        'status': 'error',
        'errorType': 'VALIDATION_ERROR',
        'errorMessage': 'Call getPreferences method before performing action',
      };
      final res = await SuprSend.user.preferences
          .updateCategoryPreference('newsletter', PreferenceOptions.optIn);
      expect(res.isSuccess, isFalse);
      expect(res.errorType, 'VALIDATION_ERROR');
      expect(res.body, isNull);
    });

    test('a body that cannot be parsed becomes an error', () {
      final res = PreferenceResponse.fromMap({
        'status': 'success',
        'statusCode': 200,
        'body':
            '{"sections": "not a list", "channel_preferences": [{"channel": 1}]}',
      });
      expect(res.isSuccess, isFalse);
      expect(res.errorType, 'UNKNOWN_ERROR');
      expect(res.statusCode, 200);
    });
  });

  group('emitter', () {
    Future<void> sendFromNative(String event, Map<String, dynamic> response) {
      final completer = Completer<void>();
      messenger.handlePlatformMessage(
        _channel.name,
        _channel.codec.encodeMethodCall(MethodCall(
            'preferencesEvent', {'event': event, 'response': response})),
        (_) => completer.complete(),
      );
      return completer.future;
    }

    test('delivers native preference events to listeners', () async {
      final updated = <PreferenceResponse>[];
      final errors = <PreferenceResponse>[];
      final s1 =
          SuprSend.emitter.on(SSEmitterEvent.preferencesUpdated, updated.add);
      final s2 =
          SuprSend.emitter.on(SSEmitterEvent.preferencesError, errors.add);

      await sendFromNative('preferencesUpdated', {
        'status': 'success',
        'statusCode': 200,
        'body': json.encode(_preferenceJson(_androidCategory)),
      });
      await sendFromNative('preferencesError', {
        'status': 'error',
        'errorType': 'NETWORK_ERROR',
      });
      await pumpEventQueue();

      expect(updated.single.body!.findCategory('newsletter'), isNotNull);
      expect(errors.single.errorType, 'NETWORK_ERROR');

      await s1.cancel();
      await sendFromNative('preferencesUpdated', {'status': 'success'});
      await pumpEventQueue();
      expect(updated, hasLength(1));
      await s2.cancel();
    });
  });
}
