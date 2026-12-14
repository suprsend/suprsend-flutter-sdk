// Preference models, parsed from the snake_case JSON both native plugins send
// (the shape of SuprSend's preference API). Parsing is lenient like the native
// SDKs: unknown enum values become `null` (or `optOut` for preferences) and a
// malformed digest schedule or property is skipped instead of failing the whole
// response.

/// Opt-in state of a category, or of a channel inside a category.
enum PreferenceOptions {
  optIn('opt_in'),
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

  final String wireValue;
}

enum DigestFrequency {
  instantly('instantly'),
  minutely('minutely'),
  hourly('hourly'),
  daily('daily'),
  weekly('weekly'),
  monthly('monthly'),
  weeklyMondayToFriday('weekly_mo2fr');

  const DigestFrequency(this.wireValue);

  final String wireValue;

  static DigestFrequency? fromWire(Object? value) =>
      _fromWire(values, (e) => e.wireValue, value);
}

enum WeekDay {
  sunday('su'),
  monday('mo'),
  tuesday('tu'),
  wednesday('we'),
  thursday('th'),
  friday('fr'),
  saturday('sa');

  const WeekDay(this.wireValue);

  final String wireValue;

  static WeekDay? fromWire(Object? value) =>
      _fromWire(values, (e) => e.wireValue, value);
}

/// Whether the user may change a digest schedule field or a category property.
enum EditPolicy {
  locked('locked'),
  editable('editable');

  const EditPolicy(this.wireValue);

  final String wireValue;

  static EditPolicy? fromWire(Object? value) =>
      _fromWire(values, (e) => e.wireValue, value);
}

enum PropertyValueType {
  integer('integer'),
  string('string'),
  stringChoice('string_choice'),
  listChoice('list_choice'),
  stringDynamic('string_dynamic'),
  listDynamic('list_dynamic');

  const PropertyValueType(this.wireValue);

  final String wireValue;

  static PropertyValueType? fromWire(Object? value) =>
      _fromWire(values, (e) => e.wireValue, value);
}

/// All of the user's preferences, as returned by `getPreferences`.
class PreferenceData {
  const PreferenceData({this.sections, this.channelPreferences});

  /// Sections of categories.
  final List<PreferenceSection>? sections;

  /// Overall channel preferences.
  final List<ChannelPreference>? channelPreferences;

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
  const PreferenceSection({this.name, this.description, this.subcategories});

  final String? name;
  final String? description;

  /// Categories in this section.
  final List<PreferenceCategory>? subcategories;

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
  const CategoryChannel({
    required this.channel,
    required this.preference,
    required this.isEditable,
  });

  /// Channel name, e.g. `email`.
  final String channel;
  final PreferenceOptions preference;
  final bool isEditable;

  factory CategoryChannel.fromJson(Map<String, dynamic> json) =>
      CategoryChannel(
        channel: json['channel'] as String? ?? '',
        preference: PreferenceOptions.fromWire(json['preference']),
        isEditable: json['is_editable'] as bool? ?? false,
      );
}

/// Overall preference for a channel across all categories.
class ChannelPreference {
  const ChannelPreference({required this.channel, required this.isRestricted});

  final String channel;

  /// `true` when only required notifications are allowed on this channel.
  final bool isRestricted;

  factory ChannelPreference.fromJson(Map<String, dynamic> json) =>
      ChannelPreference(
        channel: json['channel'] as String? ?? '',
        isRestricted: json['is_restricted'] as bool? ?? false,
      );
}

/// Pagination details of a page of categories.
class CategoriesMeta {
  const CategoriesMeta({this.count, this.limit, this.offset});

  final int? count;
  final int? limit;
  final int? offset;

  factory CategoriesMeta.fromJson(Map<String, dynamic> json) => CategoriesMeta(
        count: (json['count'] as num?)?.toInt(),
        limit: (json['limit'] as num?)?.toInt(),
        offset: (json['offset'] as num?)?.toInt(),
      );
}

/// A page of categories, as returned by `getCategories`.
class CategoriesData {
  const CategoriesData({this.meta, required this.results});

  final CategoriesMeta? meta;
  final List<PreferenceCategory> results;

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
  const MonthDay({required this.pos, this.day});

  /// 1-based position in the month; negative counts from the end.
  final int pos;

  /// Weekdays the position applies to.
  final List<WeekDay>? day;

  factory MonthDay.fromJson(Map<String, dynamic> json) => MonthDay(
        pos: (json['pos'] as num).toInt(),
        day: _weekDays(json['day']),
      );

  Map<String, dynamic> toMap() => {
        'pos': pos,
        if (day != null) 'day': day!.map((d) => d.wireValue).toList(),
      };
}

/// One field of a digest schedule: its default, the user's value (`null` when
/// not set) and whether it can be changed.
class DigestScheduleField<T> {
  const DigestScheduleField({this.editPolicy, this.defaultValue, this.value});

  final EditPolicy? editPolicy;
  final T? defaultValue;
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

  final String id;
  final String label;
  final DigestFrequency? frequency;

  /// Repeat interval in [frequency] units; `null` for
  /// [DigestFrequency.instantly].
  final int? interval;
  final DigestScheduleField<List<WeekDay>>? weekdays;
  final DigestScheduleField<List<MonthDay>>? monthdays;
  final DigestScheduleField<String>? time;
  final DigestScheduleField<String>? dtstart;
  final bool isDefault;
  final bool isUserSelected;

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
  const ChoiceItem({required this.label, required this.value});

  final String label;

  /// A `String`, `num` or `List<String>`.
  final Object? value;

  factory ChoiceItem.fromJson(Map<String, dynamic> json) => ChoiceItem(
        label: json['label'] as String? ?? '',
        value: _propertyValue(json['value']),
      );
}

/// One custom property of a category. Property values are a `String`, a `num`
/// or a `List<String>`.
class CategoryProperty {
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

  /// Pass it to `updatePropertiesInCategory`.
  final String key;

  /// The user's value.
  final Object? value;
  final String label;
  final EditPolicy? editPolicy;
  final bool isOptional;
  final bool isOverridden;
  final PropertyValueType? valueType;
  final String? dynamicChoicesKey;
  final Object? defaultValue;
  final List<ChoiceItem>? choices;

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

  Map<String, dynamic> toMap() => {
        'tenantId': tenantId,
        'showOptOutChannels': showOptOutChannels,
        'tags': tags,
        'locale': locale,
      };
}

/// Optional arguments for `getCategories`.
class CategoryArgs extends PreferenceArgs {
  const CategoryArgs({
    super.tenantId,
    super.showOptOutChannels,
    super.tags,
    super.locale,
    this.limit,
    this.offset,
  });

  final int? limit;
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
  const UpdateCategoryDigestSchedulePayload({
    required this.id,
    this.time,
    this.dtstart,
    this.weekdays,
    this.monthdays,
  });

  /// [CategoryDigestSchedule.id] of the schedule to choose.
  final String id;
  final String? time;
  final String? dtstart;
  final List<WeekDay>? weekdays;
  final List<MonthDay>? monthdays;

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
  /// [value] must be a `String`, a `num` or a `List<String>`.
  UpdateCategoryPropertyPayload({required this.key, required this.value}) {
    final v = value;
    if (v is! String &&
        v is! num &&
        !(v is List && v.every((e) => e is String))) {
      throw ArgumentError.value(
          value, 'value', 'must be a String, num or List<String>');
    }
  }

  final String key;
  final Object value;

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
    (value as Map).map((k, v) => MapEntry(k.toString(), v));

List<T>? _list<T>(Object? value, T Function(Map<String, dynamic>) parse) {
  if (value is! List) return null;
  return value.whereType<Map>().map((e) => parse(_map(e))).toList();
}

// Accepts a list or a single object, and skips entries that can't be parsed.
List<T>? _lenientList<T>(
    Object? value, T Function(Map<String, dynamic>) parse) {
  final items = value is Map ? [value] : value;
  if (items is! List) return null;
  final out = <T>[];
  for (final item in items.whereType<Map>()) {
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
