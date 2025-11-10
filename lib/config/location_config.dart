class LocationConfig {
  static const double minDistanceMeters = 2.0;
  static const int maxIntervalMs = 5000;
  static const double headingChangeThreshold = 25.0;

  static const String socketUrl =
      'https://checkbus-send-location-service.amluanspersonalizados.com';
  static const String driverRoomEvent = 'checkbus-driver-location:join';
  static const String leaveRoomEvent = 'checkbus-driver-location:leave';
  static const String sendLocationEvent = 'checkbus-driver-location:send';

  static const Map<String, String> driverInfo = {
    'accountId': 'd453e9ec-9057-415c-aeb1-3399cb617303',
    'minuteDriverId': '37cb8233-48cc-4887-8cfa-8b6aeb14df63',
  };
}

class NotificationConfig {
  static const String channelId = 'location_service';
  static const String channelName = 'Serviço de Rastreamento';
  static const String channelDescription =
      'Atualização de localização em tempo real';
}
