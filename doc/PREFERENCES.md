# Preferences

Read and update which notifications a user receives: per category, per channel inside a category, and per channel overall. All methods live on `SuprSend.user.preferences` and return a response with the usual `status`, `statusCode`, `errorType` and `errorMessage`, plus a typed `body`.

**Platform support**

| Platform | Preferences |
| --- | --- |
| Android | Supported. |
| iOS, app builds with Swift Package Manager | Supported. |
| iOS, app builds with CocoaPods | Not supported. Every method returns an `UNSUPPORTED_ACTION` error, because CocoaPods only provides `SuprSendSwift` 2.0.0. See [iOS installation](../README.md#ios) to switch to Swift Package Manager. |

Call these methods after `SuprSend.identify`.

## Get preferences

```dart
final response = await SuprSend.user.preferences.getPreferences();
if (response.isSuccess) {
  final PreferenceData data = response.body!;
}
```

`getPreferences` loads all preferences and keeps them in the native SDK. The update methods below change this loaded data, so call `getPreferences` first. Without it they return a `VALIDATION_ERROR`.

Optional arguments, passed as `PreferenceArgs`:

| Argument | Description |
| --- | --- |
| `tenantId` | Tenant whose preferences to load. Defaults to the active tenant (from `identify` or `changeTenant`). |
| `showOptOutChannels` | Whether channels the user opted out of are included. Defaults to `true`. |
| `tags` | Filter categories by tags: a `String`, or a `Map<String, dynamic>` sent as JSON. |
| `locale` | Locale for category and section names and descriptions. |

```dart
await SuprSend.user.preferences.getPreferences(
  const PreferenceArgs(tenantId: 'acme', locale: 'fr'),
);
```

Later updates reuse the arguments of the last `getPreferences` call. They go to the tenant the preferences were loaded for, even after `changeTenant`. Call `getPreferences` again to edit another tenant's preferences.

### Preference data

```text
PreferenceData
├── sections: List<PreferenceSection>
│   ├── name, description
│   └── subcategories: List<PreferenceCategory>
│       ├── name, category (slug), description
│       ├── preference: PreferenceOptions (optIn / optOut)
│       ├── isEditable
│       ├── channels: List<CategoryChannel>  (channel, preference, isEditable)
│       ├── digestScheduleOptions: List<CategoryDigestSchedule>
│       └── properties: List<CategoryProperty>
└── channelPreferences: List<ChannelPreference>  (channel, isRestricted)
```

`data.findCategory('newsletter')` finds a category by its slug in any section.

## Update preferences

These three methods change the loaded data at once and return it, so the UI can update immediately. The request is sent about 1 second later, and only the last change to the same category, or the same overall channel, is sent. The server's result arrives as an event (see [Listen for updates](#listen-for-updates)).

```dart
final prefs = SuprSend.user.preferences;

// Opt the user in or out of a category.
await prefs.updateCategoryPreference('newsletter', PreferenceOptions.optOut);

// Opt in or out of one channel in a category. Opting in also opts the category in.
await prefs.updateChannelPreferenceInCategory(
  'email',
  PreferenceOptions.optIn,
  'newsletter',
);

// Allow all notifications on a channel, or only required ones.
await prefs.updateOverallChannelPreference(
  'sms',
  ChannelLevelPreferenceOptions.required,
);
```

The response's `body` is the updated data. A category or channel the user can't change (`isEditable: false`) returns a `VALIDATION_ERROR` and changes nothing.

## Listen for updates

```dart
final updated = SuprSend.emitter.on(SSEmitterEvent.preferencesUpdated, (response) {
  // response.body is the full, current preference data.
});
final failed = SuprSend.emitter.on(SSEmitterEvent.preferencesError, (response) {
  // response.errorType / response.errorMessage say why.
});

// When the screen closes:
updated.cancel();
failed.cancel();
```

`SuprSend.emitter.stream(event)` returns the same events as a `Stream`, for example to use with `StreamBuilder`.

## Digest schedules

When a category has a digest, `digestScheduleOptions` lists the schedules the user can choose from. The active one has `isUserSelected`. If the user hasn't chosen one, it's the one with `isDefault`. Each schedule has `id`, `label`, `frequency`, `interval`, and `time`, `dtstart`, `weekdays` and `monthdays` fields. Each field has an `editPolicy` (`locked` or `editable`), a `defaultValue` and the user's `value`.

Choose a schedule, and optionally change its editable fields:

```dart
final response = await SuprSend.user.preferences.updateDigestScheduleInCategory(
  'newsletter',
  const UpdateCategoryDigestSchedulePayload(
    id: 'weekly',
    time: '09:00',
    weekdays: [WeekDay.monday, WeekDay.thursday],
  ),
);
```

This is sent immediately and returns the server's updated category as `body`. That category is also merged into the loaded data, and a `preferencesUpdated` event follows.

On iOS the native SDK reports only the active digest schedule, so `digestScheduleOptions` holds at most one entry there.

## Category properties

`properties` lists the custom properties configured on a category, with the user's `value`. Take `key`, `valueType` and `choices` from there. Values are a `String`, a `num` or a `List<String>`.

```dart
await SuprSend.user.preferences.updatePropertiesInCategory('newsletter', [
  UpdateCategoryPropertyPayload(key: 'region', value: 'us'),
]);
```

This is sent immediately, like the digest schedule update. On iOS the native SDK reports at most one property per category.

## Other reads

These don't change the loaded data.

```dart
final prefs = SuprSend.user.preferences;

// A page of categories.
final page = await prefs.getCategories(const CategoryArgs(limit: 20, offset: 0));
final categories = page.body?.results;

// One category.
final category = (await prefs.getCategory('newsletter')).body;

// Overall channel preferences only. Of the arguments, only tenantId is used.
final channels = (await prefs.getOverallChannelPreferences()).body?.channelPreferences;
```

## Logout

`SuprSend.reset()` clears the loaded preferences and drops any update that hasn't been sent yet.
