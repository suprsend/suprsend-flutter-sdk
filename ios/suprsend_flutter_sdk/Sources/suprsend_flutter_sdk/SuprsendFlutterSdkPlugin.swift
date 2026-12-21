import Flutter
import UIKit
import SuprSendSwift

// Two native SDK versions build this file:
// - Swift Package Manager (Package.swift) resolves SuprSendSwift 2.2.0+ and defines SUPRSEND_SPM:
//   preferences, preference events and changeTenant's pushTokenAction are available.
// - CocoaPods (the podspec) resolves SuprSendSwift 2.0.0, the newest on the read-only trunk: those
//   features reply UNSUPPORTED_ACTION. The non-SPM code must compile against 2.0.0 and 2.1.x.
public class SuprsendFlutterSdkPlugin: NSObject, FlutterPlugin {
  // Kept so the native SDK can call back into Dart (e.g. refreshUserToken, preference events).
  private var channel: FlutterMethodChannel?

  // Max time to wait for the Dart refreshUserToken callback to return a token (same as Android).
  private static let refreshTokenTimeout: TimeInterval = 30

  #if SUPRSEND_SPM
  private var emitterListeners: [Emitter.Listener] = []
  #endif

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "suprsend_flutter_sdk", binaryMessenger: registrar.messenger())
    let instance = SuprsendFlutterSdkPlugin()
    instance.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
    #if SUPRSEND_SPM
    instance.listenForPreferenceEvents()
    #endif
  }

  #if SUPRSEND_SPM
  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    let emitter = SuprSendClient.shared.emitter
    emitterListeners.forEach { emitter.off($0) }
    emitterListeners.removeAll()
  }
  #endif

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let client = SuprSendClient.shared
    let user = client.user

    switch call.method {

    case "configure":
      let publicKey = args["publicKey"] as? String ?? ""
      let host = args["host"] as? String
      let appName = args["appName"] as? String
      let appVersion = args["appVersion"] as? String
      let appInfo = (appName != nil || appVersion != nil)
        ? AppInfo(name: appName, version: appVersion) : nil
      // Report this as the Flutter SDK (not the native Swift SDK) in the user-agent.
      let clientUserAgent = ClientUserAgentConfig(
        sdk: args["sdkName"] as? String,
        sdkVersion: args["sdkVersion"] as? String,
        lang: "flutter",
        langVersion: "disabled")
      let options = Options(
        host: host, appInfo: appInfo, clientUserAgent: clientUserAgent)
      client.configure(publicKey: publicKey, options: options)
      result(nil)

    case "identify":
      let distinctID = args["distinctId"] as? String ?? ""
      let userToken = args["userToken"] as? String
      let tenantId = args["tenantId"] as? String
      let hasRefresh = args["hasRefreshUserToken"] as? Bool ?? false
      let options: AuthenticateOptions? = hasRefresh
        ? AuthenticateOptions(refreshUserToken: { [weak self] oldUserToken, _ in
            await self?.requestRefreshedToken(oldUserToken)
          })
        : nil
      Task {
        let r = await client.identify(distinctID: distinctID, userToken: userToken, tenantId: tenantId, options: options)
        self.reply(result, r)
      }

    case "changeTenant":
      // A null tenant from Dart arrives as "": "clear the tenant".
      let tenantId = args["tenantId"] as? String ?? ""
      let action = args["pushTokenAction"] as? String ?? "none"
      #if SUPRSEND_SPM
      let pushTokenAction: PushTokenAction = action == "copy" ? .copy : (action == "move" ? .move : .none)
      Task {
        // SuprSendSwift 2.2.0+ clears the tenant for "".
        self.reply(result, await client.changeTenant(tenantId: tenantId, pushTokenAction: pushTokenAction))
      }
      #else
      guard action == "none" else {
        self.replyUnsupported(result, "pushTokenAction on iOS needs Swift Package Manager (SuprSendSwift 2.1+)")
        return
      }
      // SuprSendSwift 2.0.0 would save "" as the tenant instead of clearing it.
      guard !tenantId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        self.replyUnsupported(result, "Clearing the tenant on iOS needs Swift Package Manager (SuprSendSwift 2.2.0+)")
        return
      }
      Task {
        // SuprSendSwift 2.0.0 (newest on CocoaPods trunk) has a synchronous
        // `changeTenant(tenantId:)` that returns nothing; 2.1.0+ (a Podfile pin)
        // is async and returns an APIResponse. Reply with it when there is one.
        let response: Any = await client.changeTenant(tenantId: tenantId)
        if let response = response as? APIResponse {
          self.reply(result, response)
        } else {
          self.replySuccess(result)
        }
      }
      #endif

    case "isIdentified":
      let check = args["checkUserToken"] as? Bool ?? false
      result(client.isIdentified(checkUserToken: check))

    case "getDistinctId":
      result(client.distinctID)

    case "reset":
      let unsubscribePush = args["unsubscribePush"] as? Bool ?? true
      Task {
        let r = await client.reset(options: ResetOption(unsubscribePush: unsubscribePush))
        self.reply(result, r)
      }

    case "track":
      let event = args["event"] as? String ?? ""
      let properties = self.eventProperty(args["properties"] as? [String: Any])
      let tenantId = args["tenantId"] as? String
      Task {
        let r = await client.track(event: event, properties: properties, tenantId: tenantId)
        self.reply(result, r)
      }

    case "enableLogging":
      client.enableLogging()
      result(nil)

    case "set":
      Task { self.reply(result, await user.set(properties: self.requireProps(args))) }
    case "setOnce":
      Task { self.reply(result, await user.setOnce(properties: self.requireProps(args))) }
    case "increment":
      #if SUPRSEND_SPM
      // SuprSendSwift 2.2.0+ takes any number and sends it at full precision.
      Task { self.reply(result, await user.increment(properties: self.doubleProps(args))) }
      #else
      // SuprSendSwift 2.0.0 takes only Float, which keeps about 7 significant digits.
      Task { self.reply(result, await user.increment(properties: self.floatProps(args))) }
      #endif
    case "append":
      Task { self.reply(result, await user.append(properties: self.requireProps(args))) }
    case "remove":
      Task { self.reply(result, await user.remove(properties: self.requireProps(args))) }
    case "unset":
      let keys = args["keys"] as? [String] ?? []
      Task { self.reply(result, await user.unset(keys: keys)) }

    case "addEmail":
      Task { self.reply(result, await user.addEmail(self.value(args))) }
    case "removeEmail":
      Task { self.reply(result, await user.removeEmail(self.value(args))) }
    case "addSms":
      Task { self.reply(result, await user.addSMS(self.value(args))) }
    case "removeSms":
      Task { self.reply(result, await user.removeSMS(self.value(args))) }
    case "addWhatsapp":
      Task { self.reply(result, await user.addWhatsapp(self.value(args))) }
    case "removeWhatsapp":
      Task { self.reply(result, await user.removeWhatsapp(self.value(args))) }
    case "addSlack":
      Task { self.reply(result, await user.addSlack(self.encodableMap(args))) }
    case "removeSlack":
      Task { self.reply(result, await user.removeSlack(self.encodableMap(args))) }
    case "addMSTeams":
      Task { self.reply(result, await user.addMSTeams(self.encodableMap(args))) }
    case "removeMSTeams":
      Task { self.reply(result, await user.removeMSTeams(self.encodableMap(args))) }
    case "setPreferredLanguage":
      Task { self.reply(result, await user.setPreferredLanguage(self.value(args))) }
    case "setTimezone":
      Task { self.reply(result, await user.setTimezone(self.value(args))) }

    // Android-only: no-op on iOS.
    case "setAndroidFcmPush":
      self.replySuccess(result)

    case "addiOSPush":
      let token = args["token"] as? String ?? ""
      Task { self.reply(result, await user.addiOSPush(token)) }
    case "removeiOSPush":
      let token = args["token"] as? String ?? ""
      Task { self.reply(result, await user.removeiOSPush(token)) }

    case "setLocation":
      #if SUPRSEND_SPM
      // A missing number becomes NaN, which the native SDK rejects with a validation error.
      let lat = (args["lat"] as? NSNumber)?.doubleValue ?? .nan
      let lng = (args["lng"] as? NSNumber)?.doubleValue ?? .nan
      let accuracyMeters = (args["accuracyMeters"] as? NSNumber)?.doubleValue ?? .nan
      // Epoch milliseconds from Dart; without it the time of this call is sent.
      let recordedAt = (args["recordedAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) } ?? Date()
      let permission = self.locationPermission(args["permission"] as? String)
      let precision = args["precision"] as? String
      Task {
        self.reply(result, await user.setLocation(
          lat: lat, lng: lng, accuracyMeters: accuracyMeters,
          recordedAt: recordedAt, permission: permission, precision: precision))
      }
      #else
      self.replyUnsupported(result, "setLocation on iOS needs Swift Package Manager (SuprSendSwift 2.2.0+)")
      #endif

    case "getPreferences",
         "getCategories",
         "getCategory",
         "getOverallChannelPreferences",
         "updateCategoryPreference",
         "updateChannelPreferenceInCategory",
         "updateOverallChannelPreference",
         "updateDigestScheduleInCategory",
         "updatePropertiesInCategory":
      #if SUPRSEND_SPM
      self.handlePreferences(call.method, args, result)
      #else
      self.replyUnsupported(result, "Preferences on iOS need Swift Package Manager (SuprSendSwift 2.1+)")
      #endif

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Bridges the native refreshUserToken callback to Dart; lets Dart derive the JWT payload so both platforms match.
  // Returns nil when Dart fails, returns a blank token or doesn't answer within refreshTokenTimeout, so requests
  // waiting on the token go out with the current one instead of hanging (as on Android).
  private func requestRefreshedToken(_ oldUserToken: String) async -> String? {
    await withCheckedContinuation { continuation in
      let reply = OneShotReply(continuation)
      DispatchQueue.main.async {
        guard let channel = self.channel else { return reply.finish(nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.refreshTokenTimeout) { reply.finish(nil) }
        channel.invokeMethod(
          "refreshUserToken",
          arguments: ["oldUserToken": oldUserToken]
        ) { result in
          let token = result as? String
          let isBlank = token?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
          reply.finish(isBlank ? nil : token)
        }
      }
    }
  }

  private func value(_ args: [String: Any]) -> String {
    return args["value"] as? String ?? ""
  }

  private func encodableMap(_ args: [String: Any]) -> Encodable {
    return AnyEncodableValue(args["value"] as? [String: Any] ?? [:])
  }

  private func requireProps(_ args: [String: Any]) -> [String: Encodable] {
    return eventProperty(args["properties"] as? [String: Any]) ?? [:]
  }

  private func eventProperty(_ map: [String: Any]?) -> [String: Encodable]? {
    guard let map = map else { return nil }
    var out: [String: Encodable] = [:]
    for (key, val) in map { out[key] = AnyEncodableValue(val) }
    return out
  }

  #if SUPRSEND_SPM
  // Double holds Dart ints exactly up to 2^53, and every Dart double.
  private func doubleProps(_ args: [String: Any]) -> [String: Double] {
    var out: [String: Double] = [:]
    if let map = args["properties"] as? [String: Any] {
      for (key, val) in map {
        if let number = val as? NSNumber { out[key] = number.doubleValue }
      }
    }
    return out
  }

  private func locationPermission(_ name: String?) -> LocationPermission? {
    switch name {
    case "always": return .always
    case "whileUsing": return .whileUsing
    case "granted": return .granted
    case "denied": return .denied
    case "restricted": return .restricted
    case "prompt": return .prompt
    case "unknown": return .unknown
    default: return nil
    }
  }
  #else
  private func floatProps(_ args: [String: Any]) -> [String: Float] {
    var out: [String: Float] = [:]
    if let map = args["properties"] as? [String: Any] {
      for (key, val) in map {
        if let number = val as? NSNumber { out[key] = number.floatValue }
      }
    }
    return out
  }
  #endif

  private func reply(_ result: @escaping FlutterResult, _ response: APIResponse) {
    let dict = responseDict(response.status, response.statusCode, response.error)
    DispatchQueue.main.async { result(dict) }
  }

  private func responseDict(
    _ status: ResponseStatus, _ statusCode: StatusCode?, _ error: ResponseError?
  ) -> [String: Any] {
    var dict: [String: Any] = ["status": status.rawValue]
    if let code = statusCode { dict["statusCode"] = code }
    if let type = error?.type?.rawValue { dict["errorType"] = type }
    if let message = error?.message { dict["errorMessage"] = message }
    return dict
  }

  private func replyUnsupported(_ result: @escaping FlutterResult, _ message: String) {
    DispatchQueue.main.async {
      result(["status": "error", "errorType": "UNSUPPORTED_ACTION", "errorMessage": message])
    }
  }

  private func replySuccess(_ result: @escaping FlutterResult) {
    DispatchQueue.main.async { result(["status": "success"]) }
  }
}

#if SUPRSEND_SPM
// Preferences, available only with SuprSendSwift 2.2.0+ (Swift Package Manager).
extension SuprsendFlutterSdkPlugin {
  private func listenForPreferenceEvents() {
    let emitter = SuprSendClient.shared.emitter
    emitterListeners.append(emitter.on(.preferencesUpdated) { [weak self] response in
      self?.sendPreferenceEvent("preferencesUpdated", response)
    })
    emitterListeners.append(emitter.on(.preferencesError) { [weak self] response in
      self?.sendPreferenceEvent("preferencesError", response)
    })
  }

  private func sendPreferenceEvent(_ event: String, _ response: PreferenceAPIResponse?) {
    guard let response else { return }
    let dict = bodyDict(response)
    DispatchQueue.main.async {
      self.channel?.invokeMethod("preferencesEvent", arguments: ["event": event, "response": dict])
    }
  }

  private func handlePreferences(_ method: String, _ args: [String: Any], _ result: @escaping FlutterResult) {
    let preferences = SuprSendClient.shared.user.preferences
    let category = args["category"] as? String ?? ""
    let channelName = args["channel"] as? String ?? ""
    let prefArgs = preferenceArgs(args["args"])
    let preference = args["preference"] as? String ?? ""

    switch method {
    case "getPreferences":
      Task { self.replyBody(result, await preferences.getPreferences(args: prefArgs)) }
    case "getCategories":
      let pageArgs = self.categoryArgs(args["args"])
      Task { self.replyBody(result, await preferences.getCategories(args: pageArgs)) }
    case "getCategory":
      Task { self.replyBody(result, await preferences.getCategory(category: category, args: prefArgs)) }
    case "getOverallChannelPreferences":
      Task { self.replyBody(result, await preferences.getOverallChannelPreferences(args: prefArgs)) }

    // Optimistic updates: return the updated local data now; the server's reply arrives as a preference event.
    case "updateCategoryPreference":
      guard let option = PreferenceOptions(rawValue: preference) else {
        return replyInvalid(result, "Unknown preference: \(preference)")
      }
      replyBody(result, preferences.updateCategoryPreference(category: category, preference: option, args: prefArgs))
    case "updateChannelPreferenceInCategory":
      guard let option = PreferenceOptions(rawValue: preference) else {
        return replyInvalid(result, "Unknown preference: \(preference)")
      }
      replyBody(
        result,
        preferences.updateChannelPreferenceInCategory(
          channel: channelName, preference: option, category: category, args: prefArgs))
    case "updateOverallChannelPreference":
      guard let option = ChannelLevelPreferenceOptions(rawValue: preference) else {
        return replyInvalid(result, "Unknown channel preference: \(preference)")
      }
      replyBody(
        result, preferences.updateOverallChannelPreference(channel: channelName, preference: option, args: prefArgs))

    case "updateDigestScheduleInCategory":
      guard let schedule = digestSchedulePayload(args["digestSchedule"]) else {
        return replyInvalid(result, "digestSchedule is missing or has no id")
      }
      Task {
        self.replyBody(
          result,
          await preferences.updateDigestScheduleInCategory(category: category, digestSchedule: schedule, args: prefArgs))
      }
    case "updatePropertiesInCategory":
      guard let properties = propertyPayloads(args["properties"]) else {
        return replyInvalid(result, "properties must be a list of {key, value} with String, num or List<String> values")
      }
      Task {
        self.replyBody(
          result,
          await preferences.updatePropertiesInCategory(category: category, properties: properties, args: prefArgs))
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Adds the body as a JSON string; SuprSendSwift's Codable models encode in the snake_case shape Dart parses.
  private func bodyDict<R: Response>(_ response: R) -> [String: Any] where R.Body: Encodable {
    var dict = responseDict(response.status, response.statusCode, response.error)
    if let body = response.body,
       let data = try? JSONEncoder().encode(body),
       let json = String(data: data, encoding: .utf8) {
      dict["body"] = json
    }
    return dict
  }

  private func replyBody<R: Response>(_ result: @escaping FlutterResult, _ response: R) where R.Body: Encodable {
    let dict = bodyDict(response)
    DispatchQueue.main.async { result(dict) }
  }

  private func replyInvalid(_ result: @escaping FlutterResult, _ message: String) {
    DispatchQueue.main.async {
      result(["status": "error", "errorType": "VALIDATION_ERROR", "errorMessage": message])
    }
  }

  // Dart nulls arrive as NSNull, which these casts turn into nil.
  private func preferenceArgs(_ raw: Any?) -> Preferences.Args? {
    guard let map = raw as? [String: Any] else { return nil }
    return Preferences.Args(
      tenantId: map["tenantId"] as? String,
      showOptOutChannels: map["showOptOutChannels"] as? Bool,
      tags: tags(map["tags"]),
      locale: map["locale"] as? String)
  }

  private func categoryArgs(_ raw: Any?) -> Preferences.CategoryArgs? {
    guard let map = raw as? [String: Any] else { return nil }
    return Preferences.CategoryArgs(
      tenantId: map["tenantId"] as? String,
      showOptOutChannels: map["showOptOutChannels"] as? Bool,
      tags: tags(map["tags"]),
      locale: map["locale"] as? String,
      limit: (map["limit"] as? NSNumber)?.intValue,
      offset: (map["offset"] as? NSNumber)?.intValue)
  }

  private func tags(_ raw: Any?) -> PreferenceTags? {
    if let value = raw as? String { return .string(value) }
    if let value = raw as? [String: Any] { return .dictionary(value) }
    return nil
  }

  private func digestSchedulePayload(_ raw: Any?) -> UpdateCategoryDigestSchedulePayload? {
    guard let map = raw as? [String: Any], let id = map["id"] as? String else { return nil }
    let monthdays = (map["monthdays"] as? [Any])?.compactMap { item -> MonthDay? in
      guard let day = item as? [String: Any], let pos = (day["pos"] as? NSNumber)?.intValue else { return nil }
      return MonthDay(pos: pos, day: self.weekDays(day["day"]))
    }
    return UpdateCategoryDigestSchedulePayload(
      id: id,
      time: map["time"] as? String,
      dtstart: map["dtstart"] as? String,
      weekdays: weekDays(map["weekdays"]),
      monthdays: monthdays)
  }

  private func weekDays(_ raw: Any?) -> [WeekDay]? {
    return (raw as? [Any])?.compactMap { ($0 as? String).flatMap(WeekDay.init(rawValue:)) }
  }

  private func propertyPayloads(_ raw: Any?) -> [UpdateCategoryPropertyPayload]? {
    guard let list = raw as? [Any] else { return nil }
    var out: [UpdateCategoryPropertyPayload] = []
    for item in list {
      guard let entry = item as? [String: Any],
            let key = entry["key"] as? String,
            let value = propertyValue(entry["value"]) else { return nil }
      out.append(UpdateCategoryPropertyPayload(key: key, value: value))
    }
    return out
  }

  private func propertyValue(_ raw: Any?) -> PropertyValue? {
    if let value = raw as? String { return .string(value) }
    if let value = raw as? [Any] { return .list(value.map { "\($0)" }) }
    if let value = raw as? NSNumber { return .number(value.doubleValue) }
    return nil
  }
}
#endif

// Resumes a continuation once, with whichever of the Dart reply or the timeout comes first.
private final class OneShotReply: @unchecked Sendable {
  private let lock = NSLock()
  private var continuation: CheckedContinuation<String?, Never>?

  init(_ continuation: CheckedContinuation<String?, Never>) {
    self.continuation = continuation
  }

  func finish(_ token: String?) {
    lock.lock()
    let pending = continuation
    continuation = nil
    lock.unlock()
    pending?.resume(returning: token)
  }
}

private struct AnyEncodableValue: Encodable {
  let value: Any
  init(_ value: Any) { self.value = value }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch value {
    case let bool as Bool where isBool(value):
      try container.encode(bool)
    case let int as Int:
      try container.encode(int)
    case let double as Double:
      try container.encode(double)
    case let number as NSNumber:
      try container.encode(number.doubleValue)
    case let string as String:
      try container.encode(string)
    case let array as [Any]:
      try container.encode(array.map { AnyEncodableValue($0) })
    case let dict as [String: Any]:
      try container.encode(dict.mapValues { AnyEncodableValue($0) })
    case is NSNull:
      try container.encodeNil()
    default:
      try container.encodeNil()
    }
  }

  private func isBool(_ value: Any) -> Bool {
    return (value as? NSNumber)?.objCType.pointee == 0x63 // 'c' == CFBoolean
  }
}
