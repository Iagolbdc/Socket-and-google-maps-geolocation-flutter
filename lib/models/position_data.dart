import 'package:geolocator/geolocator.dart';
import 'package:test_geolocator/config/location_config.dart';

class PositionData {
  final double latitude;
  final double longitude;
  final double accuracy;
  final double altitude;
  final double heading;
  final double speed;
  final double speedAccuracy;
  final DateTime timestamp;

  PositionData({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.altitude,
    required this.heading,
    required this.speed,
    required this.speedAccuracy,
    required this.timestamp,
  });

  factory PositionData.fromPosition(Position position) => PositionData(
    latitude: position.latitude,
    longitude: position.longitude,
    accuracy: position.accuracy,
    altitude: position.altitude,
    heading: position.heading,
    speed: position.speed,
    speedAccuracy: position.speedAccuracy,
    timestamp: position.timestamp,
  );

  Map<String, dynamic> toPayload() => {
    ...LocationConfig.driverInfo,
    'sort': timestamp.millisecondsSinceEpoch,
    'latitude': latitude,
    'longitude': longitude,
    'accuracy': accuracy,
    'altitude': altitude,
    'heading': heading,
    'speed': speed,
    'speedAccuracy': speedAccuracy,
  };
}
