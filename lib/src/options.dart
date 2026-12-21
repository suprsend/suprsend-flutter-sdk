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

/// The app's location permission state, sent with a [UserLocation].
enum LocationPermission {
  /// The app can use location at any time, including in the background.
  always,

  /// The app can use location only while it is in use.
  whileUsing,

  /// Location access is granted, without saying whether it covers the
  /// background.
  granted,

  /// The user denied location access.
  denied,

  /// Location access is restricted, for example by a device policy or
  /// parental controls.
  restricted,

  /// The user hasn't been asked yet.
  prompt,

  /// The permission state isn't known.
  unknown,
}

/// A user's location, sent with `SuprSend.user.setLocation`.
///
/// The SDK doesn't read the device's location or permission itself: get them
/// from your app's location package and pass them here.
class UserLocation {
  /// Creates a location.
  const UserLocation({
    required this.lat,
    required this.lng,
    required this.accuracyMeters,
    this.recordedAt,
    this.permission,
    this.precision,
  });

  /// Latitude, from -90 to 90.
  final double lat;

  /// Longitude, from -180 to 180.
  final double lng;

  /// Accuracy radius in meters, 0 or more. Locations less accurate than 500
  /// meters are accepted but dropped by SuprSend.
  final double accuracyMeters;

  /// When the location was captured. When null, the time of the
  /// `setLocation` call is sent.
  final DateTime? recordedAt;

  /// The app's location permission state, if known.
  final LocationPermission? permission;

  /// The location precision the user granted, as the OS reports it: `fine` or
  /// `coarse` on Android, `fullAccuracy` or `reducedAccuracy` on iOS. Sent as
  /// passed, with no checks.
  final String? precision;
}
