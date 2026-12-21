import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:suprsend_flutter_sdk/suprsend_flutter_sdk.dart';

// Why the device's location couldn't be read; message is shown to the user.
class DeviceLocationException implements Exception {
  const DeviceLocationException(this.message);

  final String message;

  @override
  String toString() => message;
}

// Reads the device's location for the "Set location" button. The SuprSend SDK
// doesn't read the location or ask for the permission itself; the app does
// both (here with the geolocator package) and passes the result to
// SuprSend.user.setLocation.
class DeviceLocation {
  const DeviceLocation._();

  static const Duration _maxAge = Duration(minutes: 2);
  static const Duration _fixTimeout = Duration(seconds: 15);

  // Asks for the location permission if needed, then returns the current
  // location with the permission state and the precision the user granted.
  // Throws a DeviceLocationException when the location can't be read.
  static Future<UserLocation> current() async {
    if (!await geo.Geolocator.isLocationServiceEnabled()) {
      throw const DeviceLocationException('Location is turned off');
    }

    var permission = await geo.Geolocator.checkPermission();
    if (permission == geo.LocationPermission.denied) {
      permission = await geo.Geolocator.requestPermission();
    }
    final LocationPermission granted;
    switch (permission) {
      case geo.LocationPermission.always:
        granted = LocationPermission.always;
      case geo.LocationPermission.whileInUse:
        granted = LocationPermission.whileUsing;
      case geo.LocationPermission.denied:
      case geo.LocationPermission.deniedForever:
      case geo.LocationPermission.unableToDetermine:
        throw const DeviceLocationException('Location permission denied');
    }

    final position = await _position();
    if (position == null) {
      throw const DeviceLocationException('No location available yet');
    }

    return UserLocation(
      lat: position.latitude,
      lng: position.longitude,
      accuracyMeters: position.accuracy,
      recordedAt: position.timestamp,
      permission: granted,
      precision: await _precision(),
    );
  }

  // The last known fix if it's under 2 minutes old, else a new fix (waiting up
  // to 15 s), else the last known fix however old.
  static Future<geo.Position?> _position() async {
    final lastKnown = await geo.Geolocator.getLastKnownPosition();
    if (lastKnown != null &&
        DateTime.now().difference(lastKnown.timestamp) < _maxAge) {
      return lastKnown;
    }
    try {
      return await geo.Geolocator.getCurrentPosition(timeLimit: _fixTimeout);
    } on TimeoutException {
      return lastKnown;
    } on geo.LocationServiceDisabledException {
      return lastKnown;
    }
  }

  // The precision the user granted, in the words each OS uses for it.
  static Future<String?> _precision() async {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    switch (await geo.Geolocator.getLocationAccuracy()) {
      case geo.LocationAccuracyStatus.precise:
        return isIOS ? 'fullAccuracy' : 'fine';
      case geo.LocationAccuracyStatus.reduced:
        return isIOS ? 'reducedAccuracy' : 'coarse';
      case geo.LocationAccuracyStatus.unknown:
        return null;
    }
  }
}
