import 'package:geolocator/geolocator.dart';
import 'package:test_geolocator/config/location_config.dart';
import 'package:test_geolocator/models/position_data.dart';

class LocationSendStrategy {
  PositionData? _lastSentPosition;
  DateTime? _lastSentTime;

  bool shouldSendLocation(PositionData newPosition) {
    final now = DateTime.now();

    if (_lastSentPosition == null) return true;

    final distance = _calculateDistance(newPosition);
    final elapsedMs = now.difference(_lastSentTime!).inMilliseconds;
    final headingChange = _calculateHeadingChange(newPosition);
    final dynamicInterval = _calculateDynamicInterval(newPosition.speed);

    return distance > LocationConfig.minDistanceMeters ||
        elapsedMs > LocationConfig.maxIntervalMs ||
        headingChange > LocationConfig.headingChangeThreshold ||
        elapsedMs > dynamicInterval;
  }

  double _calculateDistance(PositionData newPosition) {
    return Geolocator.distanceBetween(
      _lastSentPosition!.latitude,
      _lastSentPosition!.longitude,
      newPosition.latitude,
      newPosition.longitude,
    );
  }

  double _calculateHeadingChange(PositionData newPosition) {
    return (newPosition.heading - _lastSentPosition!.heading).abs();
  }

  int _calculateDynamicInterval(double speed) {
    final kmh = speed * 3.6;

    if (kmh < 1) return 15000;
    if (kmh < 10) return 7000;
    if (kmh < 40) return 4000;
    return 2000;
  }

  void updateLastSent(PositionData position) {
    _lastSentPosition = position;
    _lastSentTime = DateTime.now();
  }

  void reset() {
    _lastSentPosition = null;
    _lastSentTime = null;
  }
}
