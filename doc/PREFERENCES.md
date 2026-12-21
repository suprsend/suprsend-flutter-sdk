# Preferences

Build a notification preference center in your Flutter app: fetch, display and update which notifications a user receives, per category and per channel.

### Pre-Requisites

- Integration of the [Flutter SDK](../README.md#integration-steps), with the user identified
- [Configure preference categories](https://docs.suprsend.com/docs/user-preferences#setting-up-preference-categories) on SuprSend dashboard
- On iOS, an app that builds with Swift Package Manager:

| Platform | Preferences |
| :--- | :--- |
| Android | Supported. |
| iOS, app builds with Swift Package Manager | Supported. |
| iOS, app builds with CocoaPods | Not supported. Every method returns an `UNSUPPORTED_ACTION` error, because CocoaPods only provides `SuprSendSwift` 2.0.0. See [iOS installation](../README.md#ios) to switch to Swift Package Manager. |

## Understanding preference structure

This is how a typical preference page will look like:

![Preference structure](https://mintcdn.com/suprsend/ysJyO3LOXwZ5L098/images/docs/full-pref-structure.png?fit=max&auto=format&n=ysJyO3LOXwZ5L098&q=85&s=46051ca09456c491a19ae6ddb0c45c4b)

Preference Page contains 2 sections:

1. Category-level preference settings (Sections)

   - [Sections](#11-sections)
   - [Categories](#12-categories-sections---sub-categories)
   - [Category Channel](#13-category-channels-sections---sub-categories---channels)

   ![Category level preferences](https://mintcdn.com/suprsend/ysJyO3LOXwZ5L098/images/docs/mobile-preferences-1.png?fit=max&auto=format&n=ysJyO3LOXwZ5L098&q=85&s=bafabe25e611cd63e3a3b3ccce751f92)

2. [Overall Channel-level preference](#2-overall-channel-preferences)

![Overall channel level preferences](https://mintcdn.com/suprsend/ysJyO3LOXwZ5L098/images/docs/mobile-preferences-2.png?fit=max&auto=format&n=ysJyO3LOXwZ5L098&q=85&s=fd37373b6f2f1d5ed5cd42500bc2e53d)

### Preferences data structure

All models are plain Dart classes, exported from `package:suprsend_flutter_sdk/suprsend_flutter_sdk.dart`.

```dart
class PreferenceData {
  final List<PreferenceSection>? sections;
  final List<ChannelPreference>? channelPreferences;
}

class ChannelPreference {
  final String channel;
  final bool isRestricted;
}

class PreferenceSection {
  final String? name;
  final String? description;
  final List<PreferenceCategory>? subcategories;
}

class PreferenceCategory {
  final String name;
  final String category;
  final String? description;
  final PreferenceOptions preference;
  final bool isEditable;
  final List<CategoryChannel>? channels;
  final List<CategoryDigestSchedule>? digestScheduleOptions;
  final List<CategoryProperty>? properties;
}

class CategoryChannel {
  final String channel;
  final PreferenceOptions preference;
  final bool isEditable;
}

enum PreferenceOptions { optIn, optOut }

enum ChannelLevelPreferenceOptions { all, required }
```

`data.findCategory('newsletter')` finds a category by its `category` id in any section, or returns `null`.

Example, as JSON from the server (the SDK maps `is_editable` to `isEditable`, `channel_preferences` to `channelPreferences`, and so on):

```json
{
  "sections": [
    {
      "name": null,
      "subcategories": [
        {
          "name": "Payment and History",
          "category": "payment-and-history",
          "description": "Send updates related to my payment history.",
          "preference": "opt_in",
          "is_editable": false,
          "channels": [
            { "channel": "androidpush", "preference": "opt_in", "is_editable": true },
            { "channel": "email", "preference": "opt_in", "is_editable": false }
          ]
        }
      ]
    },
    {
      "name": "Product Updates",
      "description": "Non-marketing notifications related to authentication, activity updates, reminders etc.",
      "subcategories": [
        {
          "name": "Newsletter",
          "category": "newsletter",
          "description": "Send updates on new feature in the product",
          "preference": "opt_in",
          "is_editable": true,
          "channels": [
            { "channel": "androidpush", "preference": "opt_in", "is_editable": true },
            { "channel": "email", "preference": "opt_out", "is_editable": false }
          ]
        }
      ]
    }
  ],
  "channel_preferences": [
    { "channel": "androidpush", "is_restricted": false },
    { "channel": "email", "is_restricted": true }
  ]
}
```

### 1.1 Sections

This contains the name, description, and subcategories. Loop through the sections list, and for every section item show the heading if there is a name and description, then loop through its subcategories list and show all subcategories under that section heading.

Subcategories can exist without sections as the section is an optional field. In that case, the section's name will not be available. For sections where the name is not present, you can directly show its subcategories list without showing Heading for the section in UI.

![Sections](https://mintcdn.com/suprsend/ysJyO3LOXwZ5L098/images/docs/mobile-sections.png?fit=max&auto=format&n=ysJyO3LOXwZ5L098&q=85&s=ed2462d6b94cea40d797de056896509a)

| Property      | Description                                               |
| :------------ | :-------------------------------------------------------- |
| name          | name of the section                                       |
| description   | description of the section                                |
| subcategories | data of all sub-categories to be shown inside the section |

### 1.2 Categories (sections -> sub-categories)

This is the place where the user sets their category-level preferences. While looping through the subcategories list, show the name and description of every subcategory item in the UI.

![Categories](https://mintcdn.com/suprsend/ysJyO3LOXwZ5L098/images/docs/mobile-category.png?fit=max&auto=format&n=ysJyO3LOXwZ5L098&q=85&s=286bb93a230fccaa45ab9d9f0acd5eb8)

| Property              | Description                                                                                                                                       |
| :-------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------ |
| category              | This key is the id of the category which is used while updating the preference.                                                                   |
| name                  | name of the category to be shown on the UI                                                                                                        |
| description           | description of the category to be shown on the UI                                                                                                 |
| preference            | This key indicates if the category's preference switch is on or off: **optIn** when the switch is on and **optOut** when the switch is off         |
| isEditable            | Indicates if the preference switch button is disabled or not. If its value is false then the preference setting for that category can't be edited |
| channels              | data of all category channels to be shown below the sub-category. Loop through it to show checkboxes under every subcategory item.                |
| digestScheduleOptions | The digest schedules the user can choose for this category; null when the category has no digest. See [Digest schedules](#digest-schedules).      |
| properties            | Custom properties for this category, one entry per property; null when there are none. See [Category properties](#category-properties).           |

### 1.3 Category channels (sections -> sub-categories -> channels)

This contains a list of channels, channel preference status and whether it's editable or not. While looping through the subcategory list, loop through every subcategory item's channels list and show a checkbox for every channel.

![Category channels](https://mintcdn.com/suprsend/ysJyO3LOXwZ5L098/images/docs/mobile-category-channels.png?fit=max&auto=format&n=ysJyO3LOXwZ5L098&q=85&s=489568f7581a820518898ee90300df01)

| Property   | Description                                                                                                                                  |
| :--------- | :------------------------------------------------------------------------------------------------------------------------------------------- |
| channel    | name of the channel to be shown on UI. The same key will be used as id of the channel while updating the preference.                         |
| preference | This key indicates if the channel's preference switch is on or off: optIn when the switch is on and optOut when the switch is off            |
| isEditable | Indicates if the preference checkbox is disabled or not. If its value is false then the preference setting for that channel can't be edited |

### 2. Overall channel preferences

It's a list of all channel-level preferences. Loop through the list and for each item, show the UI as given in the below image.

![Overall channel preferences](https://mintcdn.com/suprsend/ysJyO3LOXwZ5L098/images/docs/mobile-preferences-2.png?fit=max&auto=format&n=ysJyO3LOXwZ5L098&q=85&s=fd37373b6f2f1d5ed5cd42500bc2e53d)

| Property     | Description                                                                                                                                                                                                                                                                                    |
| :----------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| channel      | name of the channel to be shown on UI. The same key will be used as id of the channel while updating the preference.                                                                                                                                                                           |
| isRestricted | This key indicates the restriction level of channel. If restricted, notification will only be sent in the category where this channel is added as mandatory in preference category settings. **True** means Required radio button is selected. **False** means All radio button is selected. |

### Digest schedules

When a category has a digest, `digestScheduleOptions` lists the schedules the user can choose. The active one has `isUserSelected`; when the user hasn't chosen one, it's the one with `isDefault`.

```dart
class CategoryDigestSchedule {
  final String id;                  // pass it to updateDigestScheduleInCategory to choose this schedule
  final String label;
  final DigestFrequency? frequency; // instantly, minutely, hourly, daily, weekly, monthly, weeklyMondayToFriday
  final int? interval;              // repeat interval in frequency units; null for instantly
  final DigestScheduleField<List<WeekDay>>? weekdays;
  final DigestScheduleField<List<MonthDay>>? monthdays;
  final DigestScheduleField<String>? time;
  final DigestScheduleField<String>? dtstart;
  final bool isDefault;
  final bool isUserSelected;
}

// The field's default, the user's value (null when not set), and whether the user can change it.
class DigestScheduleField<T> {
  final EditPolicy? editPolicy; // locked or editable
  final T? defaultValue;
  final T? value;
}

class MonthDay {
  final int pos;             // 1-based position in the month; negative counts from the end
  final List<WeekDay>? day;
}
```

On iOS the native SDK reports only the active digest schedule, so `digestScheduleOptions` holds at most one entry there.

### Category properties

`properties` lists the custom properties configured on the category, with the user's value. Values are a `String`, a `num` or a `List<String>`.

```dart
class CategoryProperty {
  final String key;                    // pass it to updatePropertiesInCategory
  final Object? value;                 // the user's value
  final String label;
  final EditPolicy? editPolicy;
  final bool isOptional;
  final bool isOverridden;
  final PropertyValueType? valueType;  // integer, string, stringChoice, listChoice, stringDynamic, listDynamic
  final String? dynamicChoicesKey;
  final Object? defaultValue;
  final List<ChoiceItem>? choices;     // label and value of each choice, for the choice types
}
```

On iOS the native SDK reports at most one property per category.

## Integration

```dart
final preferences = SuprSend.user.preferences;
```

Every method returns a `Future`. The responses extend [`SSResponse`](../README.md#api-response), so they have the usual `isSuccess`, `statusCode`, `errorType` and `errorMessage`, plus a typed `body` that is `null` when the call failed.

### Get preferences data

Use this method to get preferences data and create the preferences UI by following the above sections. This method should be called first before any update preference methods.

```dart
Future<PreferenceResponse> getPreferences([PreferenceArgs? args])
```

```dart
final response = await preferences.getPreferences(
  const PreferenceArgs(tenantId: 'tenant', locale: 'es'),
);
if (response.isSuccess) {
  final PreferenceData data = response.body!;
  // render the preference page from data
} else {
  print('${response.errorType}: ${response.errorMessage}');
}
```

| Argument (optional)  | Description |
| :------------------- | :---------- |
| `tenantId`           | Tenant identifier for loading per-tenant preferences. Defaults to the active tenant set in [identify](../README.md#step-2-authenticate-user) or [changeTenant](../README.md#change-active-tenant). Passing it explicitly overrides the active tenant for that call. |
| `showOptOutChannels` | Whether to include channels the user has opted out of. Defaults to `true`. |
| `tags`               | Filter categories by tags. Used to filter preference categories based on user's roles, department or teams (see [Tags](https://docs.suprsend.com/docs/notification-category#tags)). Pass a `String`, or a `Map<String, dynamic>` which is sent as JSON. |
| `locale`             | Locale code (for example, `es`, `fr`, `de`, `es-AR`) to fetch preference translations in user's locale. When provided, category names and descriptions will be returned in the specified locale. If a translation is missing for the requested locale, the system automatically falls back in this order: `locale-region` (for example, `es-AR`) → `locale` (for example, `es`) → `en` (English - always available). |

The arguments are saved, and later update calls reuse them. The data is kept in the native SDK too: the update methods below change it and return it.

If you are passing `tenantId` in preference methods, make sure it matches `scope.tenant_id` passed while creating [userToken](https://docs.suprsend.com/docs/client-authentication#enhanced-security-mode-with-signed-user-token) else error will be thrown due to scope mismatching.

**Returns:** `Future<PreferenceResponse>`, whose `body` is the `PreferenceData`

### Update category preference

This is the category-level switch: it opts the user in or out of a whole category. Call it when the user toggles the category's switch. Show the switch as on when the category's `preference` is `optIn`, and disable it when `isEditable` is false.

```dart
Future<PreferenceResponse> updateCategoryPreference(
  String category,
  PreferenceOptions preference, [
  PreferenceArgs? args,
])
```

```dart
SwitchListTile(
  title: Text(category.name),
  value: category.preference == PreferenceOptions.optIn,
  onChanged: category.isEditable
      ? (on) async {
          final response = await preferences.updateCategoryPreference(
            category.category,
            on ? PreferenceOptions.optIn : PreferenceOptions.optOut,
          );
          if (response.isSuccess) setState(() => data = response.body);
        }
      : null,
)
```

**Returns:** `Future<PreferenceResponse>` with the updated local data

### Update channel preference in category

Calling this method will opt-in/opt-out users from that category-level channel. When the category's channel checkbox is editable and the user clicks on the checkbox you can call this method. Opting in to a channel also opts in its category.

```dart
Future<PreferenceResponse> updateChannelPreferenceInCategory(
  String channel,
  PreferenceOptions preference,
  String category, [
  PreferenceArgs? args,
])
```

```dart
final response = await preferences.updateChannelPreferenceInCategory(
  'email',
  PreferenceOptions.optIn,
  'newsletter',
);
```

**Returns:** `Future<PreferenceResponse>` with the updated local data

![Update channel preference in category](https://mintcdn.com/suprsend/ysJyO3LOXwZ5L098/images/docs/mobile-update-channel-preference-in-category.png?fit=max&auto=format&n=ysJyO3LOXwZ5L098&q=85&s=29a092367c0a467a152bc6fd6bb0421e)

### Update overall channel preference

This method updates the channel-level preference of the user: `all` allows every notification on the channel, `required` allows only the ones in categories where the channel is mandatory.

```dart
Future<PreferenceResponse> updateOverallChannelPreference(
  String channel,
  ChannelLevelPreferenceOptions preference, [
  PreferenceArgs? args,
])
```

```dart
final response = await preferences.updateOverallChannelPreference(
  'email',
  ChannelLevelPreferenceOptions.required,
);
```

**Returns:** `Future<PreferenceResponse>` with the updated local data

![Update overall channel preference](https://mintcdn.com/suprsend/ysJyO3LOXwZ5L098/images/docs/mobile-overall-update-channels.png?fit=max&auto=format&n=ysJyO3LOXwZ5L098&q=85&s=43fae7ed01bbb0ddde7ca1ae7fe425f4)

#### How these three updates work

They are optimistic: the method changes the loaded data at once and returns it, so update the UI with the returned `body`. The request is sent about 1 second later in the background, and only the last change to the same category, or the same overall channel, is sent. The server's result arrives through the [event listeners](#event-listeners).

They return a `VALIDATION_ERROR` and change nothing when:

| Case                                                 | `errorMessage`                                         |
| :--------------------------------------------------- | :----------------------------------------------------- |
| `getPreferences` hasn't succeeded yet                | "Call getPreferences method before performing action"  |
| The category isn't in the data                       | "Category not found"                                   |
| The category isn't editable                          | "Category preference is not editable"                  |
| The channel isn't in the category                    | "Category's channel not found"                         |
| The channel isn't editable                           | "Channel preference is not editable"                   |
| The channel isn't in the overall channel preferences | "Channel data not found"                               |

### Update digest schedule in category

Changes how often the user receives a digest for a category. Pass the `id` of one of the category's `digestScheduleOptions` and only the fields you want to change; a field can be changed when its `editPolicy` is `editable`. Unlike the preference toggles above, this call is not debounced: the request is sent immediately and the method waits for it. On success the returned response's `body` is the server's updated `PreferenceCategory`. That category is also merged into the loaded data, and `preferencesUpdated` fires with the full data. On failure the returned response carries the error and `preferencesError` fires.

```dart
Future<CategoryResponse> updateDigestScheduleInCategory(
  String category,
  UpdateCategoryDigestSchedulePayload digestSchedule, [
  PreferenceArgs? args,
])
```

```dart
final response = await preferences.updateDigestScheduleInCategory(
  'newsletter',
  const UpdateCategoryDigestSchedulePayload(
    id: 'schedule_id',
    time: '09:00',
    weekdays: [WeekDay.monday, WeekDay.friday],
  ),
);
```

`UpdateCategoryDigestSchedulePayload` takes `id` and the optional `time`, `dtstart`, `weekdays` and `monthdays`; fields left null are unchanged.

**Returns:** `Future<CategoryResponse>`, whose `body` is the `PreferenceCategory`

### Update properties in category

Sets the user's value for a custom property on a category. Take `key`, `valueType` and `choices` from the category's `properties`. Values are a `String`, a `num` or a `List<String>`; any other value makes `UpdateCategoryPropertyPayload` throw an `ArgumentError`. Like the digest schedule call, this is sent immediately, not debounced.

```dart
Future<CategoryResponse> updatePropertiesInCategory(
  String category,
  List<UpdateCategoryPropertyPayload> properties, [
  PreferenceArgs? args,
])
```

```dart
final response = await preferences.updatePropertiesInCategory('newsletter', [
  UpdateCategoryPropertyPayload(key: 'region', value: 'us'),
]);
```

**Returns:** `Future<CategoryResponse>`, whose `body` is the `PreferenceCategory`

### Event listeners

All preference update APIs are optimistic updates. The actual API call happens in the background with a 1 second debounce, so the SDK provides event listeners to get the updated preference data based on the API call's status. Listen to these events and update the UI accordingly.

`on` returns a `StreamSubscription`. Listeners are not removed automatically, so cancel the subscription when the screen goes away. Events are not replayed to listeners registered later.

```dart
// e.g. in initState()
final updated = SuprSend.emitter.on(SSEmitterEvent.preferencesUpdated, (response) {
  // update your state so that the UI shows the latest data
  setState(() => data = response.body);
});
final failed = SuprSend.emitter.on(SSEmitterEvent.preferencesError, (response) {
  // show an error toast to the user
  showError(response.errorMessage);
});

// e.g. in dispose()
updated.cancel();
failed.cancel();
```

| Event                | Payload                                                                               |
| :------------------- | :------------------------------------------------------------------------------------ |
| `preferencesUpdated` | A `PreferenceResponse` whose `body` is the full, current data                         |
| `preferencesError`   | A `PreferenceResponse` whose `errorType` and `errorMessage` say why the update failed |

`SuprSend.emitter.stream(event)` returns the same events as a `Stream`, for example to use with `StreamBuilder`.

### Other read methods

These don't change the loaded data.

```dart
// A page of categories.
final page = await preferences.getCategories(const CategoryArgs(limit: 20, offset: 0));
final List<PreferenceCategory>? categories = page.body?.results;

// One category.
final PreferenceCategory? category = (await preferences.getCategory('newsletter')).body;

// Overall channel preferences only. Of the arguments, only tenantId is used.
final List<ChannelPreference>? channels =
    (await preferences.getOverallChannelPreferences()).body?.channelPreferences;
```

`CategoryArgs` takes the same arguments as `PreferenceArgs`, plus `limit` and `offset`. `page.body?.meta` has the total `count`.

### Tenants and logout

- Updates go to the tenant the preferences were loaded for, even after `changeTenant`. Call `getPreferences` again after `changeTenant` to load and edit the new tenant's preferences.
- Logging out with `SuprSend.reset()` clears the loaded preferences and drops any update that hasn't been sent yet.

## Example

For a complete preferences screen, see the example app's [preferences_screen.dart](../example/lib/screens/preferences_screen.dart).
