// location_map_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:test_geolocator/services/location_service.dart';
import 'package:test_geolocator/services/socket_manager.dart';

class LocationMapPage extends StatefulWidget {
  const LocationMapPage({super.key});

  @override
  State<LocationMapPage> createState() => _LocationMapPageState();
}

class _LocationMapPageState extends State<LocationMapPage> {
  final LocationService _locationService = LocationService();
  final SocketManager _socketManager = SocketManager();
  GoogleMapController? _mapController;
  LatLng? _currentLocation;
  final MarkerId _markerId = const MarkerId('current_location');
  Set<Marker> _markers = {};
  bool _isMapReady = false;
  DateTime? _lastUpdateTime;

  // Debounce para evitar updates muito rápidos
  Timer? _updateTimer;
  static const Duration _updateDelay = Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    _initializeService();
  }

  Future<void> _initializeService() async {
    FlutterForegroundTask.addTaskDataCallback(_handleLocationData);

    // Inicializa o socket manager
    await _socketManager.connect();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _locationService.initialize();
    });
  }

  void _handleLocationData(dynamic data) {
    if (data is Map && mounted) {
      final lat = data['lat'] as double;
      final lng = data['lng'] as double;
      final newLocation = LatLng(lat, lng);

      // Debounce para evitar updates muito frequentes
      _updateTimer?.cancel();
      _updateTimer = Timer(_updateDelay, () {
        if (mounted) {
          setState(() {
            _lastUpdateTime = DateTime.now();
          });
          _updateLocation(newLocation);
        }
      });
    }
  }

  void _updateLocation(LatLng newLocation) {
    setState(() {
      _currentLocation = newLocation;
      _updateMarkers(newLocation);
    });

    _updateCameraSmoothly(newLocation);
  }

  void _updateMarkers(LatLng location) {
    _markers = {
      Marker(
        markerId: _markerId,
        position: location,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        flat: true,
      ),
    };
  }

  void _updateCameraSmoothly(LatLng location) {
    if (_mapController != null && _isMapReady) {
      _mapController!.animateCamera(CameraUpdate.newLatLng(location));
    }
  }

  @override
  Widget build(BuildContext context) {
    return WithForegroundTask(
      child: Scaffold(
        appBar: _buildAppBar(),
        body: _buildMap(),
        floatingActionButton: _buildLocationButton(),
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      title: const Text('Rastreamento em Tempo Real'),
      actions: [
        IconButton(
          icon: const Icon(Icons.play_arrow),
          onPressed: _locationService.start,
          tooltip: 'Iniciar rastreamento',
        ),
        IconButton(
          icon: const Icon(Icons.stop),
          onPressed: _locationService.stop,
          tooltip: 'Parar rastreamento',
        ),
      ],
    );
  }

  Widget _buildMap() {
    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: const CameraPosition(
            target: LatLng(-23.5505, -46.6333),
            zoom: 12,
          ),
          onMapCreated: (controller) {
            _mapController = controller;
            _isMapReady = true;

            if (_currentLocation != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _mapController!.animateCamera(
                  CameraUpdate.newLatLng(_currentLocation!),
                );
              });
            }
          },
          markers: _markers,
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          buildingsEnabled: false,
          rotateGesturesEnabled: true,
          scrollGesturesEnabled: true,
          tiltGesturesEnabled: false,
          zoomGesturesEnabled: true,
          trafficEnabled: false,
          indoorViewEnabled: false,
          compassEnabled: true,
          mapToolbarEnabled: false,
        ),

        // Indicador de status do socket
        _buildSocketStatusIndicator(),

        // Loading inicial
        if (_currentLocation == null)
          const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Aguardando localização...'),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSocketStatusIndicator() {
    return Positioned(
      top: 16,
      left: 16,
      right: 16,
      child: Column(
        children: [
          // Status do Socket
          ValueListenableBuilder<SocketStatus>(
            valueListenable: _socketManager.statusNotifier,
            builder: (context, status, _) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: status.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      status.description,
                      style: TextStyle(
                        color: Colors.black87,
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(status.icon, size: 16, color: status.color),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 8),

          // Contador de envios e última atualização
          ValueListenableBuilder<int>(
            valueListenable: _socketManager.sentCountNotifier,
            builder: (context, sentCount, _) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.send, size: 14, color: Colors.blue),
                    const SizedBox(width: 4),
                    Text(
                      'Enviados: $sentCount',
                      style: TextStyle(
                        color: Colors.black87,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (_lastUpdateTime != null) ...[
                      const SizedBox(width: 12),
                      Icon(Icons.access_time, size: 12, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(
                        _getTimeAgo(_lastUpdateTime!),
                        style: TextStyle(color: Colors.grey[700], fontSize: 11),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  String _getTimeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inSeconds < 60) {
      return 'Agora';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}min atrás';
    } else {
      return '${difference.inHours}h atrás';
    }
  }

  Widget? _buildLocationButton() {
    if (_currentLocation == null) return null;

    return FloatingActionButton(
      onPressed: _centerMapOnLocation,
      child: const Icon(Icons.my_location),
      mini: true,
      backgroundColor: Colors.blue,
    );
  }

  void _centerMapOnLocation() {
    if (_mapController != null && _currentLocation != null) {
      _mapController!.animateCamera(CameraUpdate.newLatLng(_currentLocation!));
    }
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    _locationService.dispose();
    _socketManager.dispose();
    super.dispose();
  }
}
