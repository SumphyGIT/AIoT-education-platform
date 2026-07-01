import 'package:flutter/material.dart';

class Device {
  final int id;
  final String deviceId;
  final String deviceName;
  final String deviceType;
  final String? deviceCategory;
  final String status;
  final String? location;

  Device({
    required this.id,
    required this.deviceId,
    required this.deviceName,
    required this.deviceType,
    this.deviceCategory,
    required this.status,
    this.location,
  });

  factory Device.fromJson(Map<String, dynamic> json) {
    return Device(
      id: json['id'] ?? 0,
      deviceId: json['deviceId'] ?? '',
      deviceName: json['deviceName'] ?? '',
      deviceType: json['deviceType'] ?? '',
      deviceCategory: json['deviceCategory'],
      status: json['status'] ?? 'offline',
      location: json['location'],
    );
  }

  bool get isOnline => status == 'online';
  bool get isOffline => status == 'offline';
  bool get isError => status == 'error';

  Color get statusColor {
    switch (status) {
      case 'online': return const Color(0xFF4CAF50);
      case 'error':  return const Color(0xFFE53935);
      default:       return Colors.grey;
    }
  }

  String get statusText {
    switch (status) {
      case 'online':  return '在线';
      case 'offline': return '离线';
      case 'error':   return '异常';
      default:       return status;
    }
  }

  IconData get icon {
    switch (deviceCategory) {
      case 'dht11':         return Icons.device_thermostat;
      case 'photoresistor':  return Icons.brightness_6;
      case 'pir':           return Icons.sensors;
      case 'ultrasonic':    return Icons.settings_input_antenna;
      case 'tilt':          return Icons.touch_app;
      case 'led':           return Icons.lightbulb;
      case 'relay':         return Icons.power;
      case 'esp32':         return Icons.developer_board;
      default:              return Icons.devices_other;
    }
  }
}
