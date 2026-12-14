// Preference models, parsed from the snake_case JSON both native plugins send
// (the shape of SuprSend's preference API). Parsing is lenient like the native
// SDKs: unknown enum values become `null` (or `optOut` for preferences) and a
// malformed digest schedule or property is skipped instead of failing the whole
// response.

/// Opt-in state of a category, or of a channel inside a category.
enum PreferenceOptions {
  /// The user receives these notifications.
  optIn('opt_in'),

  /// The user doesn't receive these notifications.
  optOut('opt_out');

  const PreferenceOptions(this.wireValue);

  /// The value sent to and received from SuprSend.
  final String wireValue;

  /// Unknown values map to [optOut], like the native SDKs.
  static PreferenceOptions fromWire(Object? value) =>
      value is String && value.toLowerCase() == optIn.wireValue
          ? optIn
          : optOut;
}

/// Overall (channel-level) preference.
enum ChannelLevelPreferenceOptions {
  /// All notifications on this channel.
  all('all'),

  /// Only notifications marked as required.
  required('required');

  const ChannelLevelPreferenceOptions(this.wireValue);

  /// The value sent to SuprSend.
  final String wireValue;
}

/// How often a digest is sent.
enum DigestFrequency {
  /// As soon as each notification arrives; no digest.
  instantly('instantly'),

  /// Every [CategoryDigestSchedule.interval] minutes.
  minutely('minutely'),

  /// Every [CategoryDigestSchedule.interval] hours.
  hourly('hourly'),

  /// Every [CategoryDigestSchedule.interval] days.
  daily('daily'),

  /// Every [CategoryDigestSchedule.interval] weeks.
  weekly('weekly'),

  /// Every [CategoryDigestSchedule.interval] months.
  monthly('monthly'),

  /// On weekdays, Monday to Friday.
  weeklyMondayToFriday('weekly_mo2fr');

  const DigestFrequency(this.wireValue);

  /// The value sent to and received from SuprSend.
  final String wireValue;

  /// The frequency for [value], or `null` when it's unknown.
  static DigestFrequency? fromWire(Object? value) =>
      _fromWire(values, (e) => e.wireValue, value);
}

/// A day of the week.
enum WeekDay {
  /// Sunday.
  sunday('su'),

  /// Monday.
  monday('mo'),

  /// Tuesday.
  tuesday('tu'),

  /// Wednesday.
  wednesday('we'),

  /// Thursday.
  thursday('th'),

  /// Friday.
  friday('fr'),

  /// Saturday.
  saturday('sa');

  const WeekDay(this.wireValue);

  /// The value sent to and received from SuprSend.
  final String wireValue;

  /// The day for [value], or `null` when it's unknown.
  static WeekDay? fromWire(Object? value) =>
      _fromWire(values, (e) => e.wireValue, value);
}

/// Whether the user may change a digest schedule field or a category property.
enum EditPolicy {
  /// The user can't change it.
  locked('locked'),

  /// The user can change it.
  editable('editable');

  const EditPolicy(this.wireValue);

  /// The value received from SuprSend.
  final String wireValue;

  /// The policy for [value], or `null` when it's unknown.
  static EditPolicy? fromWire(Object? value) =>
      _fromWire(values, (e) => e.wireValue, value);
}

/// The kind of value a [CategoryProperty] holds.
enum PropertyValueType {
  /// A number.
  integer('integer'),

  /// Free text.
  string('string'),

  /// One value from [CategoryProperty.choices].
  stringChoice('string_choice'),

  /// Several values from [CategoryProperty.choices].
  listChoice('list_choice'),

  /// One value from a dynamic list of choices; see
  /// [CategoryProperty.dynamicChoicesKey].
  stringDynamic('string_dynamic'),

  /// Several values from a dynamic list of choices; see
  /// [CategoryProperty.dynamicChoicesKey].
  listDynamic('list_dynamic');

  const PropertyValueType(this.wireValue);

  /// The value received from SuprSend.
  final String wireValue;

  /// The type for [value], or `null` when it's unknown.
  static PropertyValueType? fromWire(Object? value) =>
      _fromWire(values, (e) => e.wireValue, value);
}

/// All of the user's preferences, as returned by `getPreferences`.
class PreferenceData {
  /// Creates preference data.
  const PreferenceData({this.sections, this.channelPreferences});

  /// Sections of categories.
  final List<PreferenceSection>? sections;

  /// Overall channel preferences.
  final List<ChannelPreference>? channelPreferences;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory PreferenceData.fromJson(Map<String, dynamic> json) => PreferenceData(
        sections: _list(json['sections'], PreferenceSection.fromJson),
        channelPreferences:
            _list(json['channel_preferences'], ChannelPreference.fromJson),
      );

  /// Finds a category by its slug in any section.
  PreferenceCategory? findCategory(String category) {
    for (final section in sections ?? const <PreferenceSection>[]) {
      for (final item
          in section.subcategories ?? const <PreferenceCategory>[]) {
        if (item.category == category) return item;
      }
    }
    return null;
  }
}

/// A group of categories.
class PreferenceSection {
  /// Creates a section.
  const PreferenceSection({this.name, this.description, this.subcategories});

  /// Display name.
  final String? name;

  /// Display description.
  final String? description;

  /// Categories in this section.
  final List<PreferenceCategory>? subcategories;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory PreferenceSection.fromJson(Map<String, dynamic> json) =>
      PreferenceSection(
        name: json['name'] as String?,
        description: json['description'] as String?,
        subcategories:
            _list(json['subcategories'], PreferenceCategory.fromJson),
      );
}

/// A notification category and the user's preference for it.
class PreferenceCategory {
  /// Creates a category.
  const PreferenceCategory({
    required this.name,
    required this.category,
    this.description,
    required this.preference,
    required this.isEditable,
    this.channels,
    this.digestScheduleOptions,
    this.properties,
  });

  /// Display name.
  final String name;

  /// Category slug; pass it to the update methods.
  final String category;

  /// Display description.
  final String? description;

  /// The user's preference for this category.
  final PreferenceOptions preference;

  /// Whether the user can change it.
  final bool isEditable;

  /// Per-channel preferences in this category.
  final List<CategoryChannel>? channels;

  /// The digest schedules the user can choose for this category; `null` when
  /// the category has no digest. The active one has
  /// [CategoryDigestSchedule.isUserSelected], else
  /// [CategoryDigestSchedule.isDefault].
  ///
  /// On iOS the native SDK reports only the active schedule, so this holds at
  /// most one entry there.
  final List<CategoryDigestSchedule>? digestScheduleOptions;

  /// Custom properties of this category, one entry per property; `null` when
  /// there are none.
  final List<CategoryProperty>? properties;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory PreferenceCategory.fromJson(Map<String, dynamic> json) {
    // Android sends `digest_schedule_options` (a list); iOS sends the active
    // `digest_schedule` and a single `properties` object.
    final schedules =
        json['digest_schedule_options'] ?? json['digest_schedule'];
    return PreferenceCategory(
      name: json['name'] as String? ?? '',
      category: json['category'] as String? ?? '',
      description: json['description'] as String?,
      preference: PreferenceOptions.fromWire(json['preference']),
      isEditable: json['is_editable'] as bool? ?? false,
      channels: _list(json['channels'], CategoryChannel.fromJson),
      digestScheduleOptions:
          _lenientList(schedules, CategoryDigestSchedule.fromJson),
      properties: _lenientList(json['properties'], CategoryProperty.fromJson),
    );
  }
}

/// The user's preference for one channel inside a category.
class CategoryChannel {
  /// Creates a channel preference.
  const CategoryChannel({
    required this.channel,
    required this.preference,
    required this.isEditable,
  });

  /// Channel name, e.g. `email`.
  final String channel;

  /// The user's preference for this channel in the category.
  final PreferenceOptions preference;

  /// Whether the user can change it.
  final bool isEditable;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory CategoryChannel.fromJson(Map<String, dynamic> json) =>
      CategoryChannel(
        channel: json['channel'] as String? ?? '',
        preference: PreferenceOptions.fromWire(json['preference']),
        isEditable: json['is_editable'] as bool? ?? false,
      );
}

/// Overall preference for a channel across all categories.
class ChannelPreference {
  /// Creates an overall channel preference.
  const ChannelPreference({required this.channel, required this.isRestricted});

  /// Channel name, e.g. `email`.
  final String channel;

  /// `true` when only required notifications are allowed on this channel.
  final bool isRestricted;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory ChannelPreference.fromJson(Map<String, dynamic> json) =>
      ChannelPreference(
        channel: json['channel'] as String? ?? '',
        isRestricted: json['is_restricted'] as bool? ?? false,
      );
}

/// Pagination details of a page of categories.
class CategoriesMeta {
  /// Creates pagination details.
  const CategoriesMeta({this.count, this.limit, this.offset});

  /// Total number of categories.
  final int? count;

  /// Page size.
  final int? limit;

  /// Index of the page's first category.
  final int? offset;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory CategoriesMeta.fromJson(Map<String, dynamic> json) => CategoriesMeta(
        count: (json['count'] as num?)?.toInt(),
        limit: (json['limit'] as num?)?.toInt(),
        offset: (json['offset'] as num?)?.toInt(),
      );
}

/// A page of categories, as returned by `getCategories`.
class CategoriesData {
  /// Creates a page of categories.
  const CategoriesData({this.meta, required this.results});

  /// Pagination details.
  final CategoriesMeta? meta;

  /// The categories on this page.
  final List<PreferenceCategory> results;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory CategoriesData.fromJson(Map<String, dynamic> json) => CategoriesData(
        meta: json['meta'] is Map
            ? CategoriesMeta.fromJson(_map(json['meta']))
            : null,
        results: _list(json['results'], PreferenceCategory.fromJson) ??
            const <PreferenceCategory>[],
      );
}

/// A day of the month for a monthly digest.
class MonthDay {
  /// Creates a day of the month.
  const MonthDay({required this.pos, this.day});

  /// 1-based position in the month; negative counts from the end.
  final int pos;

  /// Weekdays the position applies to.
  final List<WeekDay>? day;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory MonthDay.fromJson(Map<String, dynamic> json) => MonthDay(
        pos: (json['pos'] as num).toInt(),
        day: _weekDays(json['day']),
      );

  /// The map sent to the native SDK.
  Map<String, dynamic> toMap() => {
        'pos': pos,
        if (day != null) 'day': day!.map((d) => d.wireValue).toList(),
      };
}

/// One field of a digest schedule: its default, the user's value (`null` when
/// not set) and whether it can be changed.
class DigestScheduleField<T> {
  /// Creates a digest schedule field.
  const DigestScheduleField({this.editPolicy, this.defaultValue, this.value});

  /// Whether the user can change this field.
  final EditPolicy? editPolicy;

  /// The value used when the user hasn't set one.
  final T? defaultValue;

  /// The user's value; `null` when not set.
  final T? value;

  static DigestScheduleField<T>? _fromJson<T>(
      Object? json, T? Function(Object? raw) read) {
    if (json is! Map) return null;
    final rawValue = json['value'];
    return DigestScheduleField<T>(
      editPolicy: EditPolicy.fromWire(json['edit_policy']),
      defaultValue: read(json['default_value']),
      // The server sends "" for a value the user hasn't set.
      value: rawValue == '' ? null : read(rawValue),
    );
  }
}

/// One digest schedule of a category. Pass its [id] to
/// `updateDigestScheduleInCategory` to choose it.
class CategoryDigestSchedule {
  /// Creates a digest schedule.
  const CategoryDigestSchedule({
    required this.id,
    required this.label,
    this.frequency,
    this.interval,
    this.weekdays,
    this.monthdays,
    this.time,
    this.dtstart,
    required this.isDefault,
    required this.isUserSelected,
  });

  /// Schedule id.
  final String id;

  /// Display label.
  final String label;

  /// How often the digest is sent; `null` when the value is unknown.
  final DigestFrequency? frequency;

  /// Repeat interval in [frequency] units; `null` for
  /// [DigestFrequency.instantly].
  final int? interval;

  /// Days of the week the digest is sent on.
  final DigestScheduleField<List<WeekDay>>? weekdays;

  /// Days of the month the digest is sent on.
  final DigestScheduleField<List<MonthDay>>? monthdays;

  /// Time of day the digest is sent, e.g. `09:00`.
  final DigestScheduleField<String>? time;

  /// Start of the schedule, as the server sends it.
  final DigestScheduleField<String>? dtstart;

  /// Whether this is the category's default schedule.
  final bool isDefault;

  /// Whether the user chose this schedule.
  final bool isUserSelected;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory CategoryDigestSchedule.fromJson(Map<String, dynamic> json) =>
      CategoryDigestSchedule(
        id: json['id'] as String,
        label: json['label'] as String? ?? '',
        frequency: DigestFrequency.fromWire(json['frequency']),
        interval: (json['interval'] as num?)?.toInt(),
        weekdays: DigestScheduleField._fromJson(json['weekdays'], _weekDays),
        monthdays: DigestScheduleField._fromJson(
            json['monthdays'], (raw) => _list(raw, MonthDay.fromJson)),
        time: DigestScheduleField._fromJson(
            json['time'], (raw) => raw as String?),
        dtstart: DigestScheduleField._fromJson(
            json['dtstart'], (raw) => raw as String?),
        isDefault: json['is_default'] as bool? ?? false,
        isUserSelected: json['is_user_selected'] as bool? ?? false,
      );
}

/// A choice of a choice-type [CategoryProperty].
class ChoiceItem {
  /// Creates a choice.
  const ChoiceItem({required this.label, required this.value});

  /// Display label.
  final String label;

  /// A `String`, `num` or `List<String>`.
  final Object? value;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory ChoiceItem.fromJson(Map<String, dynamic> json) => ChoiceItem(
        label: json['label'] as String? ?? '',
        value: _propertyValue(json['value']),
      );
}

/// One custom property of a category. Property values are a `String`, a `num`
/// or a `List<String>`.
class CategoryProperty {
  /// Creates a category property.
  const CategoryProperty({
    required this.key,
    this.value,
    required this.label,
    this.editPolicy,
    required this.isOptional,
    required this.isOverridden,
    this.valueType,
    this.dynamicChoicesKey,
    this.defaultValue,
    this.choices,
  });

  /// Property key; pass it to `updatePropertiesInCategory`.
  final String key;

  /// The user's value.
  final Object? value;

  /// Display label.
  final String label;

  /// Whether the user can change this property.
  final EditPolicy? editPolicy;

  /// Whether the property is optional.
  final bool isOptional;

  /// Whether the user has overridden [defaultValue].
  final bool isOverridden;

  /// The kind of value this property holds; `null` when it's unknown.
  final PropertyValueType? valueType;

  /// Key of the dynamic list of choices, for
  /// [PropertyValueType.stringDynamic] and [PropertyValueType.listDynamic].
  final String? dynamicChoicesKey;

  /// The value used when the user hasn't set one.
  final Object? defaultValue;

  /// The allowed values, for [PropertyValueType.stringChoice] and
  /// [PropertyValueType.listChoice].
  final List<ChoiceItem>? choices;

  /// Parses the snake_case JSON of SuprSend's preference API.
  factory CategoryProperty.fromJson(Map<String, dynamic> json) =>
      CategoryProperty(
        key: json['key'] as String,
        value: _propertyValue(json['value']),
        label: json['label'] as String? ?? '',
        editPolicy: EditPolicy.fromWire(json['edit_policy']),
        isOptional: json['is_optional'] as bool? ?? false,
        isOverridden: json['is_overridden'] as bool? ?? false,
        valueType: PropertyValueType.fromWire(json['value_type']),
        dynamicChoicesKey: json['dynamic_choices_key'] as String?,
        defaultValue: _propertyValue(json['default_value']),
        choices: _list(json['choices'], ChoiceItem.fromJson),
      );
}

/// Optional arguments for getting and updating preferences.
class PreferenceArgs {
  /// Creates preference arguments. [tags] must be a `String` or a
  /// `Map<String, dynamic>`.
  const PreferenceArgs({
    this.tenantId,
    this.showOptOutChannels,
    this.tags,
    this.locale,
  }) : assert(tags == null || tags is String || tags is Map<String, dynamic>,
            'tags must be a String or a Map<String, dynamic>');

  /// Tenant to read or update; defaults to the active tenant.
  final String? tenantId;

  /// Whether opted-out channels are included. `null` reuses the value from the
  /// last `getPreferences` call, or `true`.
  final bool? showOptOutChannels;

  /// Tags filter: a `String`, or a `Map<String, dynamic>` sent as JSON.
  final Object? tags;

  /// Locale for category and section text.
  final String? locale;

  /// The map sent to the native SDK.
  Map<String, dynamic> toMap() => {
        'tenantId': tenantId,
        'showOptOutChannels': showOptOutChannels,
        'tags': tags,
        'locale': locale,
      };
}

/// Optional arguments for `getCategories`.
class CategoryArgs extends PreferenceArgs {
  /// Creates category page arguments.
  const CategoryArgs({
    super.tenantId,
    super.showOptOutChannels,
    super.tags,
    super.locale,
    this.limit,
    this.offset,
  });

  /// Page size.
  final int? limit;

  /// Index of the first category to return.
  final int? offset;

  @override
  Map<String, dynamic> toMap() => {
        ...super.toMap(),
        'limit': limit,
        'offset': offset,
      };
}

/// Digest schedule fields to update; `null` fields are left unchanged.
class UpdateCategoryDigestSchedulePayload {
  /// Creates a digest schedule update.
  const UpdateCategoryDigestSchedulePayload({
    required this.id,
    this.time,
    this.dtstart,
    this.weekdays,
    this.monthdays,
  });

  /// [CategoryDigestSchedule.id] of the schedule to choose.
  final String id;

  /// New [CategoryDigestSchedule.time], e.g. `09:00`.
  final String? time;

  /// New [CategoryDigestSchedule.dtstart].
  final String? dtstart;

  /// New [CategoryDigestSchedule.weekdays].
  final List<WeekDay>? weekdays;

  /// New [CategoryDigestSchedule.monthdays].
  final List<MonthDay>? monthdays;

  /// The map sent to the native SDK.
  Map<String, dynamic> toMap() => {
        'id': id,
        'time': time,
        'dtstart': dtstart,
        'weekdays': weekdays?.map((d) => d.wireValue).toList(),
        'monthdays': monthdays?.map((d) => d.toMap()).toList(),
      };
}

/// A category property value to update, keyed by [CategoryProperty.key].
class UpdateCategoryPropertyPayload {
  /// Creates a property update. [value] must be a `String`, a `num` or a
  /// `List<String>`; anything else throws an [ArgumentError].
  UpdateCategoryPropertyPayload({required this.key, required this.value}) {
    final v = value;
    if (v is! String &&
        v is! num &&
        !(v is List && v.every((e) => e is String))) {
      throw ArgumentError.value(
          value, 'value', 'must be a String, num or List<String>');
    }
  }

  /// [CategoryProperty.key] of the property to update.
  final String key;

  /// The new value.
  final Object value;

  /// The map sent to the native SDK.
  Map<String, dynamic> toMap() => {'key': key, 'value': value};
}

// region parsing helpers

T? _fromWire<T>(List<T> values, String Function(T) wire, Object? value) {
  for (final v in values) {
    if (wire(v) == value) return v;
  }
  return null;
}

Map<String, dynamic> _map(Object? value) =>
    (value as Map<dynamic, dynamic>).map((k, v) => MapEntry(k.toString(), v));

List<T>? _list<T>(Object? value, T Function(Map<String, dynamic>) parse) {
  if (value is! List) return null;
  return value
      .whereType<Map<dynamic, dynamic>>()
      .map((e) => parse(_map(e)))
      .toList();
}

// Accepts a list or a single object, and skips entries that can't be parsed.
List<T>? _lenientList<T>(
    Object? value, T Function(Map<String, dynamic>) parse) {
  final items = value is Map ? [value] : value;
  if (items is! List) return null;
  final out = <T>[];
  for (final item in items.whereType<Map<dynamic, dynamic>>()) {
    try {
      out.add(parse(_map(item)));
    } catch (_) {
      // Skip malformed entries, like the native SDKs.
    }
  }
  return out;
}

List<WeekDay>? _weekDays(Object? value) {
  if (value is! List) return null;
  return value.map(WeekDay.fromWire).whereType<WeekDay>().toList();
}

Object? _propertyValue(Object? value) {
  if (value is String || value is num) return value;
  if (value is List) return value.map((e) => e.toString()).toList();
  return null;
}

// endregion
