// services/location_service.dart
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:test_geolocator/config/location_config.dart';
import 'package:test_geolocator/services/location_manager.dart';
import 'package:test_geolocator/services/socket_manager.dart';
import 'package:test_geolocator/main.dart';

class LocationService {
  final LocationManager _locationManager = LocationManager();
  final SocketManager _socketManager = SocketManager();

  Future<void> initialize() async {
    await _initializeForegroundTask();
    await _checkPermissions();
    await _socketManager.connect(); // Conecta o socket ao inicializar
  }

  Future<void> _initializeForegroundTask() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: NotificationConfig.channelId,
        channelName: NotificationConfig.channelName,
        channelDescription: NotificationConfig.channelDescription,
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.DEFAULT,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(2000),
        autoRunOnBoot: false,
        allowWakeLock: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
      ),
    );
  }

  Future<void> _checkPermissions() async {
    final hasPermission = await _locationManager.checkPermissions();
    final isServiceEnabled = await _locationManager.checkLocationService();

    if (!hasPermission || !isServiceEnabled) {
      throw Exception('Permissões de localização necessárias');
    }
  }

  Future<void> start() async {
    await FlutterForegroundTask.startService(
      serviceId: 100,
      notificationTitle: 'Rastreamento ativo',
      notificationText: 'Enviando dados em tempo real...',
      callback: startCallback,
    );
  }

  Future<void> stop() async {
    await FlutterForegroundTask.stopService();
  }

  SocketManager get socketManager => _socketManager;

  void dispose() {
    _locationManager.dispose();
    _socketManager.dispose();
  }
}
