class SensorData {
  final int id;
  final String deviceId;
  final String dataType;
  final double value;
  final String? unit;
  final DateTime timestamp;

  SensorData({
    required this.id,
    required this.deviceId,
    required this.dataType,
    required this.value,
    this.unit,
    required this.timestamp,
  });

  factory SensorData.fromJson(Map<String, dynamic> json) {
    return SensorData(
      id: json['id'],
      deviceId: json['deviceId'] ?? '',
      dataType: json['dataType'] ?? '',
      value: (json['value'] ?? 0).toDouble(),
      unit: json['unit'],
      timestamp: DateTime.parse(json['timestamp'] ?? DateTime.now().toIso8601String()),
    );
  }
}

class RealtimeData {
  final String deviceId;
  final double? temperature;
  final double? humidity;
  final int? light;
  final bool? motion;
  final int? motionCount;
  final double? distance;
  final bool? tilt;
  final bool? ledState;
  final int? ledBrightness;
  final bool? relayState;

  RealtimeData({
    required this.deviceId,
    this.temperature,
    this.humidity,
    this.light,
    this.motion,
    this.motionCount,
    this.distance,
    this.tilt,
    this.ledState,
    this.ledBrightness,
    this.relayState,
  });

  factory RealtimeData.fromJson(Map<String, dynamic> json) {
    final data = json['data'] ?? json;
    return RealtimeData(
      deviceId: json['device_id'] ?? '',
      temperature: data['temperature']?.toDouble(),
      humidity: data['humidity']?.toDouble(),
      light: data['light'],
      motion: data['motion'],
      motionCount: data['motion_count'],
      distance: data['distance']?.toDouble(),
      tilt: data['tilt'],
      ledState: data['led_state'],
      ledBrightness: data['led_brightness'],
      relayState: data['relay_state'],
    );
  }
}
