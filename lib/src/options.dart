/// Optional arguments for `SuprSend.track`.
class TrackOptions {
  /// Creates track options.
  const TrackOptions({this.tenantId});

  /// Attributes this one event to a tenant; the active tenant doesn't change.
  final String? tenantId;
}

/// What `SuprSend.changeTenant` does with this device's push token.
enum PushTokenAction {
  /// Leave the token on the current tenant; only the tenant changes.
  none,

  /// Attach the token to the new tenant as well, keeping it on the current one.
  copy,

  /// Detach the token from the current tenant, then attach it to the new one.
  move,
}
