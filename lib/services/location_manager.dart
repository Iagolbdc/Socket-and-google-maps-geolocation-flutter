import 'dart:async';

import 'package:geolocator/geolocator.dart';

class LocationManager {
  StreamSubscription<Position>? _positionSubscription;
  bool _isListening = false;

  Stream<Position> get positionStream => Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 1,
    ),
  );

  Future<bool> checkPermissions() async {
    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  Future<bool> checkLocationService() async {
    return await Geolocator.isLocationServiceEnabled();
  }

  void startListening(
    Function(Position) onPosition, {
    Function(Object)? onError,
  }) {
    if (_isListening) return;

    _positionSubscription = positionStream.listen(
      onPosition,
      onError: onError,
      cancelOnError: false,
    );

    _isListening = true;
  }

  Future<void> stopListening() async {
    await _positionSubscription?.cancel();
    _isListening = false;
  }

  void dispose() {
    stopListening();
  }
}
