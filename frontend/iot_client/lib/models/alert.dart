import 'package:flutter/material.dart';

class AlertLog {
  final int id;
  final String? deviceId;
  final String alertType;
  final String severity;
  final String message;
  final bool resolved;
  final DateTime createdAt;
  final DateTime? resolvedAt;

  AlertLog({
    required this.id,
    this.deviceId,
    required this.alertType,
    required this.severity,
    required this.message,
    required this.resolved,
    required this.createdAt,
    this.resolvedAt,
  });

  factory AlertLog.fromJson(Map<String, dynamic> json) {
    return AlertLog(
      id: json['id'] ?? 0,
      deviceId: json['deviceId'] ?? json['device_id'],
      alertType: json['alertType'] ?? json['alert_type'] ?? '',
      severity: json['severity'] ?? 'warning',
      message: json['message'] ?? '',
      resolved: (json['resolved'] ?? 0) == 1,
      createdAt: DateTime.tryParse(json['createdAt'] ?? json['created_at'] ?? '') ?? DateTime.now(),
      resolvedAt: json['resolvedAt'] ?? json['resolved_at'] != null
          ? DateTime.tryParse((json['resolvedAt'] ?? json['resolved_at']).toString())
          : null,
    );
  }

  Color get severityColor {
    switch (severity) {
      case 'critical': return const Color(0xFFE53935);
      case 'warning':  return const Color(0xFFFF9800);
      default:         return const Color(0xFF2196F3);
    }
  }

  IconData get severityIcon {
    switch (severity) {
      case 'critical': return Icons.error;
      case 'warning':  return Icons.warning_amber;
      default:         return Icons.info_outline;
    }
  }

  String get severityLabel {
    switch (severity) {
      case 'critical': return '严重';
      case 'warning':  return '警告';
      default:         return '提示';
    }
  }

  String get formattedTime {
    final now = DateTime.now();
    final diff = now.difference(createdAt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 7) return '${diff.inDays}天前';
    return '${createdAt.month}/${createdAt.day} ${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
  }
}
