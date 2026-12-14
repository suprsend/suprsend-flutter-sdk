package com.suprsend.suprsend_flutter_sdk

import app.suprsend.user.preference.CategoriesData
import app.suprsend.user.preference.Category
import app.suprsend.user.preference.CategoryChannel
import app.suprsend.user.preference.CategoryDigestSchedule
import app.suprsend.user.preference.CategoryProperties
import app.suprsend.user.preference.ChannelPreference
import app.suprsend.user.preference.DigestScheduleField
import app.suprsend.user.preference.MonthDay
import app.suprsend.user.preference.PreferenceData
import app.suprsend.user.preference.PropertyValue
import app.suprsend.user.preference.Section
import app.suprsend.user.preference.WeekDay
import org.json.JSONArray
import org.json.JSONObject

/**
 * Serialises the native preference models for Dart, in the server's snake_case shape that
 * `lib/src/preference_models.dart` parses (iOS sends the same shape from SuprSendSwift's Codable models).
 * Enums are written as their wire values. Null fields are left out.
 */
internal object PreferenceJson {

  fun data(data: PreferenceData): JSONObject = JSONObject().apply {
    putOpt("sections", data.sections?.let { array(it, ::section) })
    putOpt("channel_preferences", data.channelPreferences?.let { array(it, ::channelPreference) })
  }

  fun categories(data: CategoriesData): JSONObject = JSONObject().apply {
    data.meta?.let { meta ->
      put("meta", JSONObject().apply {
        putOpt("count", meta.count)
        putOpt("limit", meta.limit)
        putOpt("offset", meta.offset)
      })
    }
    put("results", array(data.results, ::category))
  }

  fun category(category: Category): JSONObject = JSONObject().apply {
    put("name", category.name)
    put("category", category.category)
    putOpt("description", category.description)
    put("preference", category.preference.wireValue)
    put("is_editable", category.isEditable)
    putOpt("channels", category.channels?.let { array(it, ::categoryChannel) })
    putOpt("digest_schedule_options", category.digestScheduleOptions?.let { array(it, ::digestSchedule) })
    putOpt("properties", category.properties?.let { array(it, ::property) })
  }

  private fun section(section: Section): JSONObject = JSONObject().apply {
    putOpt("name", section.name)
    putOpt("description", section.description)
    putOpt("subcategories", section.subcategories?.let { array(it, ::category) })
  }

  private fun categoryChannel(channel: CategoryChannel): JSONObject = JSONObject().apply {
    put("channel", channel.channel)
    put("preference", channel.preference.wireValue)
    put("is_editable", channel.isEditable)
  }

  private fun channelPreference(preference: ChannelPreference): JSONObject = JSONObject().apply {
    put("channel", preference.channel)
    put("is_restricted", preference.isRestricted)
  }

  private fun digestSchedule(schedule: CategoryDigestSchedule): JSONObject = JSONObject().apply {
    put("id", schedule.id)
    put("label", schedule.label)
    put("frequency", schedule.frequency.wireValue)
    putOpt("interval", schedule.interval)
    putOpt("weekdays", schedule.weekdays?.let { field(it, ::weekDays) })
    putOpt("monthdays", schedule.monthdays?.let { field(it) { days -> array(days, ::monthDay) } })
    putOpt("time", schedule.time?.let { field(it) { value -> value } })
    putOpt("dtstart", schedule.dtstart?.let { field(it) { value -> value } })
    put("is_default", schedule.isDefault)
    put("is_user_selected", schedule.isUserSelected)
  }

  private fun <T> field(field: DigestScheduleField<T>, write: (T) -> Any): JSONObject = JSONObject().apply {
    putOpt("edit_policy", field.editPolicy?.wireValue)
    putOpt("default_value", field.defaultValue?.let(write))
    putOpt("value", field.value?.let(write))
  }

  private fun monthDay(day: MonthDay): JSONObject = JSONObject().apply {
    put("pos", day.pos)
    putOpt("day", day.day?.let(::weekDays))
  }

  private fun weekDays(days: List<WeekDay>): JSONArray = JSONArray(days.map { it.wireValue })

  private fun property(property: CategoryProperties): JSONObject = JSONObject().apply {
    put("key", property.key)
    putOpt("value", property.value?.let(::propertyValue))
    put("label", property.label)
    put("edit_policy", property.editPolicy.wireValue)
    put("is_optional", property.isOptional)
    put("is_overridden", property.isOverridden)
    put("value_type", property.valueType.wireValue)
    putOpt("dynamic_choices_key", property.dynamicChoicesKey)
    put("default_value", propertyValue(property.defaultValue))
    putOpt("choices", property.choices?.let { choices ->
      array(choices) { choice -> JSONObject().put("label", choice.label).put("value", propertyValue(choice.value)) }
    })
  }

  private fun propertyValue(value: PropertyValue): Any = when (value) {
    is PropertyValue.StringValue -> value.value
    is PropertyValue.NumberValue -> value.value
    is PropertyValue.ListValue -> JSONArray(value.value)
  }

  private fun <T> array(items: List<T>, write: (T) -> Any): JSONArray =
    JSONArray().apply { items.forEach { put(write(it)) } }
}
