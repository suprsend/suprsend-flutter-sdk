package com.suprsend.suprsend_flutter_sdk

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.annotation.NonNull
import app.suprsend.AppInfo
import app.suprsend.ClientInfo
import app.suprsend.Emitter
import app.suprsend.PushTokenAction
import app.suprsend.RefreshUserTokenCallback
import app.suprsend.SuprSend
import app.suprsend.base.ResponseCallback
import app.suprsend.log.LogLevel
import app.suprsend.model.ApiResponse
import app.suprsend.model.ResponseError
import app.suprsend.notification.SSNotificationHelper
import app.suprsend.user.LocationPermission
import app.suprsend.user.UserLocation
import app.suprsend.user.preference.CategoriesAPIResponse
import app.suprsend.user.preference.CategoryAPIResponse
import app.suprsend.user.preference.ChannelLevelPreferenceOptions
import app.suprsend.user.preference.MonthDay
import app.suprsend.user.preference.PreferenceAPIResponse
import app.suprsend.user.preference.PreferenceOptions
import app.suprsend.user.preference.PreferenceTags
import app.suprsend.user.preference.Preferences
import app.suprsend.user.preference.PropertyValue
import app.suprsend.user.preference.UpdateCategoryDigestSchedulePayload
import app.suprsend.user.preference.UpdateCategoryPropertyPayload
import app.suprsend.user.preference.WeekDay
import com.google.firebase.messaging.RemoteMessage
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicBoolean

class SuprsendFlutterSdkPlugin : FlutterPlugin, MethodCallHandler {

  private lateinit var channel: MethodChannel
  private lateinit var context: Context

  private val mainHandler = Handler(Looper.getMainLooper())

  // Native preference listeners forwarded to Dart; removed when the engine detaches.
  private val emitterListeners = mutableListOf<Emitter.Listener>()

  companion object {
    // Max time to wait for the Dart refreshUserToken callback to return a token.
    private const val REFRESH_TOKEN_TIMEOUT_MILLIS = 30_000L

    // Key of the SuprSend notification payload in FCM data.
    private const val PUSH_PAYLOAD_KEY = "supr_send_n_pl"
  }

  override fun onAttachedToEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
    context = binding.applicationContext
    channel = MethodChannel(binding.binaryMessenger, "suprsend_flutter_sdk")
    channel.setMethodCallHandler(this)
    val emitter = SuprSend.shared.emitter
    emitterListeners += emitter.on(Emitter.Event.PREFERENCES_UPDATED) { sendPreferenceEvent("preferencesUpdated", it) }
    emitterListeners += emitter.on(Emitter.Event.PREFERENCES_ERROR) { sendPreferenceEvent("preferencesError", it) }
  }

  override fun onDetachedFromEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
    channel.setMethodCallHandler(null)
    val emitter = SuprSend.shared.emitter
    emitterListeners.forEach { emitter.off(it) }
    emitterListeners.clear()
  }

  override fun onMethodCall(@NonNull call: MethodCall, @NonNull result: Result) {
    val ss = SuprSend.shared
    val user = ss.user
    when (call.method) {
      "configure" -> configure(call, result)
      "enableLogging" -> {
        SuprSend.setLogLevel(LogLevel.VERBOSE)
        result.success(null)
      }
      "isIdentified" -> result.success(ss.isIdentified(call.argument<Boolean>("checkUserToken") ?: false))
      "getDistinctId" -> result.success(ss.getDistinctId())

      "identify" -> respond(result) { identify(call, it) }
      "reset" -> respond(result) { ss.reset(call.argument<Boolean>("unsubscribePush") ?: true, it) }
      "track" -> respond(result) {
        ss.track(
          call.argument<String>("event") ?: "",
          jsonOf(call.argument("properties")),
          SuprSend.TrackOptions(call.argument<String>("tenantId")),
          it,
        )
      }
      "changeTenant" -> respond(result) {
        ss.changeTenant(call.argument<String>("tenantId"), pushTokenAction(call.argument("pushTokenAction")), it)
      }

      "set" -> respond(result) { user.set(requireJson(call, "properties"), it) }
      "setOnce" -> respond(result) { user.setOnce(requireJson(call, "properties"), it) }
      "increment" -> respond(result) { user.increment(numberMap(call.argument("properties")), it) }
      "append" -> respond(result) { user.append(requireJson(call, "properties"), it) }
      "remove" -> respond(result) { user.remove(requireJson(call, "properties"), it) }
      "unset" -> respond(result) { user.unset(call.argument<List<String>>("keys") ?: emptyList(), it) }
      "addEmail" -> respond(result) { user.addEmail(stringValue(call), it) }
      "removeEmail" -> respond(result) { user.removeEmail(stringValue(call), it) }
      "addSms" -> respond(result) { user.addSms(stringValue(call), it) }
      "removeSms" -> respond(result) { user.removeSms(stringValue(call), it) }
      "addWhatsapp" -> respond(result) { user.addWhatsapp(stringValue(call), it) }
      "removeWhatsapp" -> respond(result) { user.removeWhatsapp(stringValue(call), it) }
      "addSlack" -> respond(result) { user.addSlack(requireJson(call, "value"), it) }
      "removeSlack" -> respond(result) { user.removeSlack(requireJson(call, "value"), it) }
      "addMSTeams" -> respond(result) { user.addMSTeams(requireJson(call, "value"), it) }
      "removeMSTeams" -> respond(result) { user.removeMSTeams(requireJson(call, "value"), it) }
      "setPreferredLanguage" -> respond(result) { user.setPreferredLanguage(stringValue(call), it) }
      "setTimezone" -> respond(result) { user.setTimezone(stringValue(call), it) }
      "setLocation" -> respond(result) { user.setLocation(userLocation(call), it) }
      "setAndroidFcmPush" -> respond(result) { user.addFcmPush(call.argument<String>("token") ?: "", it) }
      "removeAndroidFcmPush" -> respond(result) { user.removeFcmPush(call.argument<String>("token") ?: "", it) }

      "handlePushMessage" -> handlePushMessage(call, result)

      "getPreferences",
      "getCategories",
      "getCategory",
      "getOverallChannelPreferences",
      "updateCategoryPreference",
      "updateChannelPreferenceInCategory",
      "updateOverallChannelPreference",
      "updateDigestScheduleInCategory",
      "updatePropertiesInCategory" -> handlePreferences(call, result, user.preferences)

      else -> result.notImplemented()
    }
  }

  // Dart sends doubles, and recordedAt as epoch milliseconds (an Int or a Long on this side). A missing
  // number becomes NaN, which the native SDK rejects with a validation error.
  private fun userLocation(call: MethodCall) = UserLocation(
    lat = call.argument<Number>("lat")?.toDouble() ?: Double.NaN,
    lng = call.argument<Number>("lng")?.toDouble() ?: Double.NaN,
    accuracyMeters = call.argument<Number>("accuracyMeters")?.toDouble() ?: Double.NaN,
    recordedAt = call.argument<Number>("recordedAt")?.toLong(),
    permission = when (call.argument<String>("permission")) {
      "always" -> LocationPermission.ALWAYS
      "whileUsing" -> LocationPermission.WHILE_USING
      "granted" -> LocationPermission.GRANTED
      "denied" -> LocationPermission.DENIED
      "restricted" -> LocationPermission.RESTRICTED
      "prompt" -> LocationPermission.PROMPT
      "unknown" -> LocationPermission.UNKNOWN
      else -> null
    },
    precision = call.argument<String>("precision"),
  )

  // For apps that receive FCM messages in Dart (firebase_messaging) instead of SSFirebaseMessagingService.
  // Goes through showFCMNotification, as the service does: it sets the SDK up first, which a background
  // isolate started for a push needs, then shows the notification and tracks it as delivered.
  private fun handlePushMessage(call: MethodCall, result: Result) {
    val data = call.argument<Map<String, String>>("data").orEmpty()
    if (!data.containsKey(PUSH_PAYLOAD_KEY)) {
      result.success(false)
      return
    }
    try {
      // The builder needs a recipient; it isn't used for a message that is only read.
      val message = RemoteMessage.Builder("suprsend").setData(data).build()
      SSNotificationHelper.showFCMNotification(context, message)
      result.success(true)
    } catch (e: Exception) {
      result.error("push_error", e.message ?: e.javaClass.simpleName, null)
    }
  }

  private fun configure(call: MethodCall, result: Result) {
    val publicKey = call.argument<String>("publicKey")
    if (publicKey.isNullOrBlank()) {
      result.error("invalid_argument", "publicKey cannot be empty", null)
      return
    }
    val host = call.argument<String>("host")
    val appName = call.argument<String>("appName")
    val appVersion = call.argument<String>("appVersion")
    val appInfo =
      if (!appName.isNullOrBlank()) AppInfo(name = appName, version = appVersion ?: "") else null
    // Passing clientInfo makes the SDK ignore the standalone appInfo param, so nest it.
    val clientInfo = ClientInfo(
      sdk = call.argument<String>("sdkName")!!,
      sdkVersion = call.argument<String>("sdkVersion")!!,
      lang = "flutter", langVersion = "disabled", appInfo = appInfo)
    SuprSend.initialize(context = context, publicApiKey = publicKey, clientInfo = clientInfo, host = host)
    result.success(null)
  }

  private fun identify(call: MethodCall, callback: ResponseCallback<ApiResponse>) {
    val userToken = call.argument<String>("userToken")
    val tenantId = call.argument<String>("tenantId")
    val options = if (call.argument<Boolean>("hasRefreshUserToken") == true) {
      SuprSend.IdentifyOptions(userToken, tenantId, refreshUserTokenCallback())
    } else {
      SuprSend.IdentifyOptions(userToken, tenantId)
    }
    SuprSend.shared.identify(call.argument<String>("distinctId") ?: "", options, callback)
  }

  // Bridges the native refresh callback to Dart. Completes with null when Dart fails or doesn't answer in time,
  // so requests waiting on the token go out with the current one instead of hanging.
  private fun refreshUserTokenCallback(): RefreshUserTokenCallback = object : RefreshUserTokenCallback {
    override fun refresh(
      oldUserToken: String,
      tokenPayload: JSONObject,
      completion: RefreshUserTokenCallback.Completion,
    ) {
      val done = AtomicBoolean(false)
      lateinit var timeout: Runnable
      fun complete(token: String?) {
        if (!done.compareAndSet(false, true)) return
        mainHandler.removeCallbacks(timeout)
        completion.complete(token?.takeIf { it.isNotBlank() })
      }
      timeout = Runnable { complete(null) }
      mainHandler.postDelayed(timeout, REFRESH_TOKEN_TIMEOUT_MILLIS)
      mainHandler.post {
        channel.invokeMethod(
          "refreshUserToken",
          mapOf("oldUserToken" to oldUserToken),
          object : Result {
            override fun success(result: Any?) = complete(result as? String)
            override fun error(code: String, message: String?, details: Any?) = complete(null)
            override fun notImplemented() = complete(null)
          },
        )
      }
    }
  }

  private fun handlePreferences(call: MethodCall, result: Result, preferences: Preferences) {
    val category = call.argument<String>("category") ?: ""
    val channelName = call.argument<String>("channel") ?: ""
    when (call.method) {
      "getPreferences" -> respond(result, ::preferenceMap) { preferences.getPreferences(preferenceArgs(call), it) }
      "getCategories" -> respond(result, ::categoriesMap) { preferences.getCategories(categoryArgs(call), it) }
      "getCategory" -> respond(result, ::categoryMap) { preferences.getCategory(category, preferenceArgs(call), it) }
      "getOverallChannelPreferences" -> respond(result, ::preferenceMap) {
        preferences.getOverallChannelPreferences(preferenceArgs(call), it)
      }
      // Optimistic updates: return the updated local data now; the server's reply arrives as a preference event.
      "updateCategoryPreference" -> replyNow(result, ::preferenceMap) {
        preferences.updateCategoryPreference(category, preferenceOption(call), preferenceArgs(call))
      }
      "updateChannelPreferenceInCategory" -> replyNow(result, ::preferenceMap) {
        preferences.updateChannelPreferenceInCategory(channelName, preferenceOption(call), category, preferenceArgs(call))
      }
      "updateOverallChannelPreference" -> replyNow(result, ::preferenceMap) {
        preferences.updateOverallChannelPreference(channelName, channelLevelOption(call), preferenceArgs(call))
      }
      "updateDigestScheduleInCategory" -> respond(result, ::categoryMap) {
        preferences.updateDigestScheduleInCategory(
          category, digestSchedulePayload(call.argument("digestSchedule")), preferenceArgs(call), it)
      }
      "updatePropertiesInCategory" -> respond(result, ::categoryMap) {
        preferences.updatePropertiesInCategory(
          category, propertyPayloads(call.argument("properties")), preferenceArgs(call), it)
      }
    }
  }

  // region argument parsing

  private fun preferenceArgs(call: MethodCall): Preferences.Args? {
    val args = call.argument<Map<String, Any?>>("args") ?: return null
    return Preferences.Args(
      tenantId = args["tenantId"] as? String,
      showOptOutChannels = args["showOptOutChannels"] as? Boolean,
      tags = tags(args["tags"]),
      locale = args["locale"] as? String,
    )
  }

  private fun categoryArgs(call: MethodCall): Preferences.CategoryArgs? {
    val args = call.argument<Map<String, Any?>>("args") ?: return null
    return Preferences.CategoryArgs(
      tenantId = args["tenantId"] as? String,
      showOptOutChannels = args["showOptOutChannels"] as? Boolean,
      tags = tags(args["tags"]),
      locale = args["locale"] as? String,
      limit = (args["limit"] as? Number)?.toInt(),
      offset = (args["offset"] as? Number)?.toInt(),
    )
  }

  private fun tags(value: Any?): PreferenceTags? = when (value) {
    is String -> PreferenceTags.of(value)
    is Map<*, *> -> PreferenceTags.of(value.entries.associate { (k, v) -> k.toString() to v })
    else -> null
  }

  private fun preferenceOption(call: MethodCall): PreferenceOptions =
    PreferenceOptions.fromWire(call.argument<String>("preference"))

  private fun channelLevelOption(call: MethodCall): ChannelLevelPreferenceOptions {
    val wire = call.argument<String>("preference")
    return ChannelLevelPreferenceOptions.values().firstOrNull { it.wireValue == wire }
      ?: throw IllegalArgumentException("Unknown channel preference: $wire")
  }

  private fun digestSchedulePayload(map: Map<String, Any?>?): UpdateCategoryDigestSchedulePayload {
    val schedule = map ?: throw IllegalArgumentException("digestSchedule is missing")
    return UpdateCategoryDigestSchedulePayload(
      id = schedule["id"] as? String ?: "",
      time = schedule["time"] as? String,
      dtstart = schedule["dtstart"] as? String,
      weekdays = (schedule["weekdays"] as? List<*>)?.let { weekDays(it) },
      monthdays = (schedule["monthdays"] as? List<*>)?.mapNotNull { day ->
        val m = day as? Map<*, *> ?: return@mapNotNull null
        val pos = (m["pos"] as? Number)?.toInt() ?: return@mapNotNull null
        MonthDay(pos = pos, day = (m["day"] as? List<*>)?.let { weekDays(it) })
      },
    )
  }

  private fun weekDays(values: List<*>): List<WeekDay> = values.mapNotNull { WeekDay.fromWire(it as? String) }

  private fun propertyPayloads(list: List<Map<String, Any?>>?): List<UpdateCategoryPropertyPayload> =
    list.orEmpty().map { entry ->
      val key = entry["key"] as? String ?: throw IllegalArgumentException("property key is missing")
      UpdateCategoryPropertyPayload(key, propertyValue(entry["value"]))
    }

  private fun propertyValue(value: Any?): PropertyValue = when (value) {
    is String -> PropertyValue.of(value)
    is Number -> PropertyValue.of(value.toDouble())
    is List<*> -> PropertyValue.of(value.map { it.toString() })
    else -> throw IllegalArgumentException("property value must be a String, number or List<String>")
  }

  private fun pushTokenAction(value: String?): PushTokenAction = when (value) {
    "copy" -> PushTokenAction.COPY
    "move" -> PushTokenAction.MOVE
    else -> PushTokenAction.NONE
  }

  private fun stringValue(call: MethodCall): String = call.argument<String>("value") ?: ""

  private fun requireJson(call: MethodCall, key: String): JSONObject =
    jsonOf(call.argument(key)) ?: JSONObject()

  private fun jsonOf(value: Map<String, Any?>?): JSONObject? =
    if (value == null) null else JSONObject(value)

  private fun numberMap(value: Map<String, Any?>?): Map<String, Number> {
    val out = HashMap<String, Number>()
    value?.forEach { (k, v) -> if (v is Number) out[k] = v }
    return out
  }

  // endregion

  // region replies

  // Runs a native callback-form call. The callback arrives on the main thread; Flutter gets exactly one reply,
  // including when building the call's arguments throws.
  private fun respond(result: Result, block: (ResponseCallback<ApiResponse>) -> Unit) =
    respond(result, ::apiMap, block)

  private fun <T> respond(result: Result, toMap: (T) -> Map<String, Any?>, block: (ResponseCallback<T>) -> Unit) {
    val replied = AtomicBoolean(false)
    try {
      block(ResponseCallback { response -> if (replied.compareAndSet(false, true)) result.success(toMap(response)) })
    } catch (e: Exception) {
      if (replied.compareAndSet(false, true)) result.success(exceptionMap(e))
    }
  }

  private fun <T> replyNow(result: Result, toMap: (T) -> Map<String, Any?>, block: () -> T) {
    val response = try {
      block()
    } catch (e: Exception) {
      result.success(exceptionMap(e))
      return
    }
    result.success(toMap(response))
  }

  private fun sendPreferenceEvent(event: String, response: PreferenceAPIResponse) {
    // The native emitter delivers on the main thread, as invokeMethod requires.
    channel.invokeMethod("preferencesEvent", mapOf("event" to event, "response" to preferenceMap(response)))
  }

  private fun apiMap(response: ApiResponse): Map<String, Any?> =
    responseMap(response.isSuccess(), response.statusCode, response.error, response.exception, null)

  private fun preferenceMap(response: PreferenceAPIResponse): Map<String, Any?> =
    responseMap(response.isSuccess(), response.statusCode, response.error, null,
      response.body?.let { PreferenceJson.data(it).toString() })

  private fun categoryMap(response: CategoryAPIResponse): Map<String, Any?> =
    responseMap(response.isSuccess(), response.statusCode, response.error, null,
      response.body?.let { PreferenceJson.category(it).toString() })

  private fun categoriesMap(response: CategoriesAPIResponse): Map<String, Any?> =
    responseMap(response.isSuccess(), response.statusCode, response.error, null,
      response.body?.let { PreferenceJson.categories(it).toString() })

  private fun responseMap(
    success: Boolean,
    statusCode: Int?,
    error: ResponseError?,
    exception: Exception?,
    body: String?,
  ): Map<String, Any?> = mapOf(
    "status" to if (success) "success" else "error",
    "statusCode" to statusCode,
    "errorType" to error?.type?.name,
    "errorMessage" to (error?.message ?: exception?.message),
    "body" to body,
  )

  private fun exceptionMap(e: Exception): Map<String, Any?> = mapOf(
    "status" to "error",
    "errorType" to "UNKNOWN_ERROR",
    "errorMessage" to (e.message ?: e.javaClass.simpleName),
  )

  // endregion
}
