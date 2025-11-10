import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

const double MIN_DISTANCE_METERS = 5; // só envia se mover pelo menos 10 metros
const int MIN_INTERVAL_MS = 5000; // no máximo um envio a cada 5 segundos
const int MAX_INTERVAL_MS = 30000; // força envio a cada 30s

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
  Position? _lastSentPosition;
  DateTime? _lastSentTime;

  StreamSubscription<Position>? _positionSub;
  IO.Socket? _socket;
  bool _shouldRun = true;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    debugPrint('🚀 Serviço de rastreamento iniciado');
    await _connectSocketIO();
    _startLocationStream();
  }

  Future<void> _connectSocketIO() async {
    _socket = IO.io(
      'https://checkbus-send-location-service.amluanspersonalizados.com',
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .enableReconnection()
          .enableForceNew()
          .setReconnectionDelay(2000)
          .build(),
    );

    _socket!.onConnect((_) {
      debugPrint('✅ Conectado ao Socket.IO');
      _joinDriverRoom();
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

    // Listener para eventos broadcast do servidor
    _socket!.on('checkbus-driver-location:send', (data) {
      debugPrint('📡 Recebido broadcast do servidor: $data');
    });
  }

  /// Entrar na sala do motorista
  void _joinDriverRoom() {
    final data = {'minuteDriverId': '37cb8233-48cc-4887-8cfa-8b6aeb14df63'};
    _socket!.emitWithAck(
      'checkbus-driver-location:join',
      data,
      ack: (res) {
        debugPrint('📡 Entrou na sala: $res');
      },
    );
  }

  /// Sair da sala do motorista
  void _leaveDriverRoom() {
    final data = {'minuteDriverId': '37cb8233-48cc-4887-8cfa-8b6aeb14df63'};
    _socket!.emitWithAck(
      'checkbus-driver-location:leave',
      data,
      ack: (res) {
        debugPrint('👋 Saiu da sala: $res');
      },
    );
  }

  void _startLocationStream() {
    const baseAccuracy = LocationAccuracy.bestForNavigation;

    final settings = const LocationSettings(
      accuracy: baseAccuracy,
      distanceFilter: 1, // captura tudo, mas filtramos manualmente
    );

    _positionSub = Geolocator.getPositionStream(locationSettings: settings)
        .listen((pos) {
          final now = DateTime.now();

          if (_lastSentPosition == null) {
            _sendLocation(pos);
            _lastSentPosition = pos;
            _lastSentTime = now;
            return;
          }

          final distance = Geolocator.distanceBetween(
            _lastSentPosition!.latitude,
            _lastSentPosition!.longitude,
            pos.latitude,
            pos.longitude,
          );

          final elapsed = now.difference(_lastSentTime!).inMilliseconds;
          final headingChange = (pos.heading - _lastSentPosition!.heading)
              .abs();

          // Calcula intervalo dinâmico baseado na velocidade
          final dynamicInterval = _calculateDynamicInterval(pos.speed);
          const int maxInterval = 30000; // 30s de fallback máximo

          final shouldSend =
              distance > 8 || // movimento real
              elapsed > maxInterval || // sempre envia a cada 30s
              headingChange > 25; // mudou de direção significativamente

          final minIntervalReached = elapsed > dynamicInterval;

          if (shouldSend && minIntervalReached) {
            _sendLocation(pos);
            _lastSentPosition = pos;
            _lastSentTime = now;
          }
        });
  }

  /// Ajusta o intervalo de envio dinamicamente baseado na velocidade (m/s)
  int _calculateDynamicInterval(double speed) {
    // Converte m/s para km/h para facilitar leitura
    final kmh = speed * 3.6;

    if (kmh < 1) {
      // parado ou quase parado → envia raramente
      return 15000; // 15s
    } else if (kmh < 10) {
      // andando devagar
      return 7000; // 7s
    } else if (kmh < 40) {
      // tráfego urbano
      return 4000; // 4s
    } else {
      // estrada, movimento rápido
      return 2000; // 2s
    }
  }

  /// Função centralizada de envio
  void _sendLocation(Position pos) {
    final payload = {
      'accountId': 'd453e9ec-9057-415c-aeb1-3399cb617303',
      'minuteDriverId': '37cb8233-48cc-4887-8cfa-8b6aeb14df63',
      'sort': DateTime.now().millisecondsSinceEpoch,
      'latitude': pos.latitude,
      'longitude': pos.longitude,
      'accuracy': pos.accuracy,
      'altitude': pos.altitude,
      'heading': pos.heading,
      'speed': pos.speed,
      'speedAccuracy': pos.speedAccuracy,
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
      _socket!.emitWithAck(
        'checkbus-driver-location:send',
        payload,
        ack: (res) {
          debugPrint('📍 Localização enviada: $res');
        },
      );
    }

    debugPrint(
      '🚀 Localização enviada: '
      'Velocidade ${(pos.speed * 3.6).toStringAsFixed(1)} km/h, '
      'próximo envio em ~${_calculateDynamicInterval(pos.speed) / 1000}s',
    );
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    debugPrint('🧹 Encerrando serviço...');
    _shouldRun = false;

    await _positionSub?.cancel();
    if (_socket != null && _socket!.connected) {
      _leaveDriverRoom();
      await Future.delayed(const Duration(milliseconds: 500));
      _socket?.disconnect();
    }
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
