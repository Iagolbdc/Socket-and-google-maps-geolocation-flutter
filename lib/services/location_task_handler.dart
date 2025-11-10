// services/location_task_handler.dart
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:test_geolocator/models/position_data.dart';
import 'package:test_geolocator/services/location_manager.dart';
import 'package:test_geolocator/services/location_send_strategy.dart';
import 'package:test_geolocator/services/socket_manager.dart';
import 'package:test_geolocator/utils/location_logger.dart';

class LocationTaskHandler extends TaskHandler {
  final LocationManager _locationManager = LocationManager();
  final SocketManager _socketManager = SocketManager();
  final LocationSendStrategy _sendStrategy = LocationSendStrategy();
  final _logger = LocationLogger();

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    _logger.info('🚀 Serviço de rastreamento iniciado');

    await _socketManager.connect();
    _startLocationTracking();
  }

  void _startLocationTracking() {
    _locationManager.startListening(
      _handleNewPosition,
      onError: (error) => _logger.error('Erro na localização: $error'),
    );
  }

  void _handleNewPosition(Position position) {
    final positionData = PositionData.fromPosition(position);

    if (_sendStrategy.shouldSendLocation(positionData)) {
      _sendLocation(positionData);
      _sendStrategy.updateLastSent(positionData);
    }
  }

  void _sendLocation(PositionData position) {
    _updateForegroundNotification(position);
    _sendDataToMain(position);
    _socketManager.sendLocation(position);

    _logger.info(
      '📍 Localização enviada - '
      'Velocidade: ${(position.speed * 3.6).toStringAsFixed(1)} km/h',
    );
  }

  void _updateForegroundNotification(PositionData position) {
    FlutterForegroundTask.updateService(
      notificationTitle: 'Rastreamento ativo',
      notificationText:
          'Lat: ${position.latitude.toStringAsFixed(5)}, '
          'Lng: ${position.longitude.toStringAsFixed(5)}',
    );
  }

  void _sendDataToMain(PositionData position) {
    FlutterForegroundTask.sendDataToMain({
      'lat': position.latitude,
      'lng': position.longitude,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _logger.info('🧹 Encerrando serviço...');

    await _locationManager.stopListening();
    await _socketManager.disconnect();
    _sendStrategy.reset();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {}
}
