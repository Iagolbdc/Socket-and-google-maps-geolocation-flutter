import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

void main() {
  FlutterForegroundTask.initCommunicationPort();
  runApp(const MyApp());
}

/// Callback para iniciar o serviço em segundo plano
@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(LocationTaskHandler());
}

/// TaskHandler: captura e envia localização em tempo real via Socket.IO
class LocationTaskHandler extends TaskHandler {
  StreamSubscription<Position>? _positionSub;
  IO.Socket? _socket;
  bool _shouldRun = true;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    debugPrint('🚀 Serviço de rastreamento iniciado');
    await _connectSocketIO();
    _startLocationStream();
  }

  void _startLocationStream() {
    final settings = const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );

    _positionSub = Geolocator.getPositionStream(locationSettings: settings).listen((
      pos,
    ) {
      final data = {
        'lat': pos.latitude,
        'lon': pos.longitude,
        'speed': pos.speed,
        'accuracy': pos.accuracy,
        'alt': pos.altitude,
        'heading': pos.heading,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };

      FlutterForegroundTask.updateService(
        notificationTitle: 'Rastreamento ativo',
        notificationText:
            'Lat: ${pos.latitude.toStringAsFixed(5)}, Lng: ${pos.longitude.toStringAsFixed(5)}',
      );

      FlutterForegroundTask.sendDataToMain({
        'lat': pos.latitude,
        'lng': pos.longitude,
      });

      if (_socket != null && _socket!.connected) {
        _socket!.emit('location_update', data);
      }
    });
  }

  Future<void> _connectSocketIO() async {
    _socket = IO.io(
      'https://checkbus-send-location-service.amluanspersonalizados.com',
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'role': 'sender'})
          .enableReconnection()
          .enableForceNew()
          .setReconnectionDelay(2000)
          .build(),
    );

    _socket!.onConnect((_) {
      debugPrint('✅ Conectado ao Socket.IO');
    });

    _socket!.onDisconnect((_) {
      debugPrint('❌ Desconectado do servidor');
    });

    _socket!.onConnectError((e) {
      debugPrint('⚠️ Erro de conexão: $e');
    });

    _socket!.onReconnectAttempt((_) {
      debugPrint('🔁 Tentando reconectar...');
    });
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    debugPrint('🧹 Encerrando serviço...');
    _shouldRun = false;
    await _positionSub?.cancel();
    _socket?.disconnect();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {}
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: LocationMapPage(),
    );
  }
}

class LocationMapPage extends StatefulWidget {
  const LocationMapPage({super.key});
  @override
  State<LocationMapPage> createState() => _LocationMapPageState();
}

class _LocationMapPageState extends State<LocationMapPage> {
  GoogleMapController? _mapController;
  final _locationNotifier = ValueNotifier<Map<String, double>?>(null);

  @override
  void initState() {
    super.initState();
    FlutterForegroundTask.addTaskDataCallback((data) {
      if (data is Map) {
        final lat = data['lat'] as double;
        final lng = data['lng'] as double;
        _locationNotifier.value = {'lat': lat, 'lng': lng};
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _requestPermissions();
      await _initService();
      await _startService();
    });
  }

  Future<void> _requestPermissions() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      await Geolocator.requestPermission();
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
    }
  }

  Future<void> _initService() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'location_service',
        channelName: 'Serviço de Rastreamento',
        channelDescription: 'Atualização de localização em tempo real',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.DEFAULT,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(2000),
        autoRunOnBoot: false,
        allowWakeLock: true,
      ),
      iosNotificationOptions: IOSNotificationOptions(showNotification: true),
    );
  }

  Future<void> _startService() async {
    await FlutterForegroundTask.startService(
      serviceId: 100,
      notificationTitle: 'Rastreamento ativo',
      notificationText: 'Enviando dados em tempo real...',
      callback: startCallback,
    );
  }

  Future<void> _stopService() async => FlutterForegroundTask.stopService();

  @override
  Widget build(BuildContext context) {
    return WithForegroundTask(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rastreamento em Tempo Real'),
          actions: [
            IconButton(
              icon: const Icon(Icons.play_arrow),
              onPressed: _startService,
            ),
            IconButton(icon: const Icon(Icons.stop), onPressed: _stopService),
          ],
        ),
        body: ValueListenableBuilder<Map<String, double>?>(
          valueListenable: _locationNotifier,
          builder: (context, loc, _) {
            if (loc == null) {
              return const Center(child: Text("Aguardando localização..."));
            }
            final latLng = LatLng(loc['lat']!, loc['lng']!);
            return GoogleMap(
              initialCameraPosition: CameraPosition(target: latLng, zoom: 18),
              onMapCreated: (controller) => _mapController = controller,
              markers: {
                Marker(markerId: const MarkerId("me"), position: latLng),
              },
              myLocationEnabled: true,
            );
          },
        ),
      ),
    );
  }
}
