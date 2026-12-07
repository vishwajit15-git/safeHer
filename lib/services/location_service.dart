import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// Immutable GPS coordinate snapshot with formatted Google Maps link.
class LocationSnapshot {
  const LocationSnapshot({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.isLastKnown,
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final bool isLastKnown;

  String get mapsUrl => 'https://maps.google.com/?q=$latitude,$longitude';

  String get formattedCoordinates =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
}

/// Possible states returned when requesting the device's current location.
enum LocationStatus {
  ready,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  unavailable,
}

/// Result wrapper for [LocationService.getCurrentLocation].
class LocationResult {
  const LocationResult({
    required this.status,
    this.snapshot,
    this.message,
  });

  final LocationStatus status;
  final LocationSnapshot? snapshot;
  final String? message;

  bool get hasLocation => snapshot != null;
}

/// Handles runtime location permissions and GPS acquisition with a 4-second
/// fallback to the last known position.
class LocationService {
  static const Duration _gpsTimeout = Duration(seconds: 4);

  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  Future<LocationResult> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return const LocationResult(
        status: LocationStatus.serviceDisabled,
        message: 'Location services are turned off.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return const LocationResult(
          status: LocationStatus.permissionDenied,
          message: 'Location permission denied.',
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return const LocationResult(
        status: LocationStatus.permissionDeniedForever,
        message: 'Location permission permanently denied in settings.',
      );
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).timeout(_gpsTimeout);

      return LocationResult(
        status: LocationStatus.ready,
        snapshot: _toSnapshot(position, isLastKnown: false),
      );
    } on TimeoutException {
      return _fallbackToLastKnown();
    } catch (_) {
      return _fallbackToLastKnown();
    }
  }

  Future<LocationResult> _fallbackToLastKnown() async {
    try {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        return LocationResult(
          status: LocationStatus.ready,
          snapshot: _toSnapshot(lastKnown, isLastKnown: true),
        );
      }
    } catch (_) {
      // Ignore and fall through to unavailable state.
    }

    return const LocationResult(
      status: LocationStatus.unavailable,
      message: 'Unable to acquire GPS lock.',
    );
  }

  LocationSnapshot _toSnapshot(
    Position position, {
    required bool isLastKnown,
  }) {
    return LocationSnapshot(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracy,
      isLastKnown: isLastKnown,
    );
  }
}
