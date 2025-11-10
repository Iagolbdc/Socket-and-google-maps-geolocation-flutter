// services/socket_manager.dart
import 'package:flutter/material.dart';
import 'package:test_geolocator/config/location_config.dart';
import 'package:test_geolocator/models/position_data.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

class SocketManager {
  IO.Socket? _socket;
  bool _isConnected = false;
  final ValueNotifier<SocketStatus> _statusNotifier = ValueNotifier(
    SocketStatus.disconnected,
  );
  final ValueNotifier<int> _sentCountNotifier = ValueNotifier(0);

  bool get isConnected => _isConnected;
  ValueNotifier<SocketStatus> get statusNotifier => _statusNotifier;
  ValueNotifier<int> get sentCountNotifier => _sentCountNotifier;

  Future<void> connect() async {
    _updateStatus(SocketStatus.connecting);

    _socket = IO.io(
      LocationConfig.socketUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .enableReconnection()
          .enableForceNew()
          .setReconnectionDelay(2000)
          .build(),
    );

    _setupEventHandlers();
  }

  void _setupEventHandlers() {
    _socket!
      ..onConnect((_) {
        _isConnected = true;
        _updateStatus(SocketStatus.connected);
        _joinDriverRoom();
      })
      ..onDisconnect((_) {
        _isConnected = false;
        _updateStatus(SocketStatus.disconnected);
      })
      ..onConnectError((error) {
        _updateStatus(SocketStatus.error);
        debugPrint('Socket error: $error');
      })
      ..onReconnect((_) => _updateStatus(SocketStatus.connected))
      ..on(LocationConfig.sendLocationEvent, _handleLocationBroadcast);
  }

  void _updateStatus(SocketStatus status) {
    if (_statusNotifier.value != status) {
      _statusNotifier.value = status;
    }
  }

  void _joinDriverRoom() {
    _socket!.emitWithAck(
      LocationConfig.driverRoomEvent,
      {'minuteDriverId': LocationConfig.driverInfo['minuteDriverId']},
      ack: (response) => debugPrint('Joined room: $response'),
    );
  }

  void _handleLocationBroadcast(dynamic data) {
    _sentCountNotifier.value = _sentCountNotifier.value + 1;
    debugPrint('Received broadcast: $data');
  }

  void sendLocation(PositionData position) {
    if (!_isConnected) return;

    _sentCountNotifier.value = _sentCountNotifier.value + 1;

    _socket!.emitWithAck(
      LocationConfig.sendLocationEvent,
      position.toPayload(),
      ack: (response) {
        debugPrint('Location sent: $response');
        _sentCountNotifier.value = _sentCountNotifier.value + 1;
      },
    );
  }

  void leaveDriverRoom() {
    _socket!.emitWithAck(
      LocationConfig.leaveRoomEvent,
      {'minuteDriverId': LocationConfig.driverInfo['minuteDriverId']},
      ack: (response) => debugPrint('Left room: $response'),
    );
  }

  Future<void> disconnect() async {
    _updateStatus(SocketStatus.disconnecting);
    leaveDriverRoom();
    await Future.delayed(const Duration(milliseconds: 500));
    _socket?.disconnect();
    _isConnected = false;
    _updateStatus(SocketStatus.disconnected);
  }

  void dispose() {
    disconnect();
    _statusNotifier.dispose();
    _sentCountNotifier.dispose();
  }
}

enum SocketStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
  disconnecting,
  error,
}

extension SocketStatusExtension on SocketStatus {
  String get description {
    switch (this) {
      case SocketStatus.disconnected:
        return 'Desconectado';
      case SocketStatus.connecting:
        return 'Conectando...';
      case SocketStatus.connected:
        return 'Conectado';
      case SocketStatus.reconnecting:
        return 'Reconectando...';
      case SocketStatus.disconnecting:
        return 'Desconectando...';
      case SocketStatus.error:
        return 'Erro de Conexão';
    }
  }

  Color get color {
    switch (this) {
      case SocketStatus.connected:
        return Colors.green;
      case SocketStatus.connecting:
      case SocketStatus.reconnecting:
        return Colors.orange;
      case SocketStatus.disconnected:
      case SocketStatus.disconnecting:
        return Colors.grey;
      case SocketStatus.error:
        return Colors.red;
    }
  }

  IconData get icon {
    switch (this) {
      case SocketStatus.connected:
        return Icons.cloud_done;
      case SocketStatus.connecting:
      case SocketStatus.reconnecting:
        return Icons.cloud_sync;
      case SocketStatus.disconnected:
        return Icons.cloud_off;
      case SocketStatus.disconnecting:
        return Icons.cloud_upload;
      case SocketStatus.error:
        return Icons.error_outline;
    }
  }
}
