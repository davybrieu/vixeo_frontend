import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

// The device's position, for the cinemas near the person (« Sorties », developer's request,
// 30/11/2026: « si disponible utilise la localisation exacte »). Behind a provider so that the
// tests give a position (or a refusal) without the system.
//
// Flutter: geolocator talks to the location service of each system (Android, iOS, Windows, the
// browser); the system asks the person the first time (« Autoriser Vixeo à accéder à la position
// de cet appareil ? »).

/// Why there is no position.
enum LocationProblem {
  /// The location service of the device is off.
  serviceOff,

  /// The person said no (asked again next time).
  denied,

  /// The person said no for good: only the system's settings can change it.
  deniedForever,

  /// No position: no location on this device (a TV), too long to find, an error.
  unavailable,
}

class LocationFailure implements Exception {
  const LocationFailure(this.problem);

  final LocationProblem problem;

  @override
  String toString() => 'LocationFailure($problem)';
}

typedef GeoPoint = ({double lat, double lng});

abstract class DeviceLocator {
  /// The device's position, as exact as the device gives it (asks the permission when needed).
  /// Throws a [LocationFailure].
  Future<GeoPoint> locate();

  /// The system's settings that fix [problem]: the location service, or the app's permissions.
  /// False when nothing opened.
  Future<bool> openSettings(LocationProblem problem);

  /// The device's position **without asking anything**: only when the person already allowed it
  /// and the location service is on (the « Au cinéma près de chez vous » row of the home and the
  /// « Au cinéma » section of a film, developer's request, 09/12/2026); null otherwise.
  Future<GeoPoint?> locateIfAllowed();
}

class GeolocatorLocator implements DeviceLocator {
  const GeolocatorLocator();

  @override
  Future<GeoPoint> locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw const LocationFailure(LocationProblem.serviceOff);
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) throw const LocationFailure(LocationProblem.denied);
      if (permission == LocationPermission.deniedForever) throw const LocationFailure(LocationProblem.deniedForever);
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 20)),
      );
      return (lat: position.latitude, lng: position.longitude);
    } on LocationFailure {
      rethrow;
    } catch (_) {
      // Too long, or no location on this device: the last position known, if any.
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) return (lat: last.latitude, lng: last.longitude);
      } catch (_) {
        // Not on this platform (the web).
      }
      throw const LocationFailure(LocationProblem.unavailable);
    }
  }

  @override
  Future<GeoPoint?> locateIfAllowed() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) return null;
      return await locate();
    } catch (_) {
      // No location on this device (a TV), not on this platform, too long.
      return null;
    }
  }

  @override
  Future<bool> openSettings(LocationProblem problem) async {
    try {
      return problem == LocationProblem.serviceOff
          ? await Geolocator.openLocationSettings()
          : await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }
}

final deviceLocatorProvider = Provider<DeviceLocator>((ref) => const GeolocatorLocator());
