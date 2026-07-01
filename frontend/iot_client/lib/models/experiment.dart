import 'package:flutter/material.dart';

class Experiment {
  final int id;
  final String experimentCode;
  final String experimentName;
  final String category;
  final String description;
  final String? objectives;
  final String? instruments;
  final List<ExperimentStep>? steps;
  final String? referenceResult;
  final int? durationMinutes;
  final String difficulty;

  Experiment({
    required this.id,
    required this.experimentCode,
    required this.experimentName,
    required this.category,
    required this.description,
    this.objectives,
    this.instruments,
    this.steps,
    this.referenceResult,
    this.durationMinutes,
    required this.difficulty,
  });

  factory Experiment.fromJson(Map<String, dynamic> json) {
    List<ExperimentStep>? steps;
    if (json['steps'] != null) {
      if (json['steps'] is String) {
        // JSON string, already decoded
      } else {
        steps = (json['steps'] as List)
            .map((s) => ExperimentStep.fromJson(s))
            .toList();
      }
    }
    return Experiment(
      id: json['id'],
      experimentCode: json['experimentCode'] ?? '',
      experimentName: json['experimentName'] ?? '',
      category: json['category'] ?? '',
      description: json['description'] ?? '',
      objectives: json['objectives'],
      instruments: json['instruments'],
      steps: steps,
      referenceResult: json['referenceResult'],
      durationMinutes: json['durationMinutes'],
      difficulty: json['difficulty'] ?? 'easy',
    );
  }

  String get categoryLabel {
    switch (category) {
      case 'environment': return '环境监测';
      case 'lighting': return '智能照明';
      case 'facility': return '设施监测';
      case 'people': return '人流统计';
      case 'collaborative': return '多设备联动';
      default: return category;
    }
  }

  IconData get categoryIcon {
    switch (category) {
      case 'environment': return Icons.thermostat;
      case 'lighting': return Icons.lightbulb;
      case 'facility': return Icons.location_city;
      case 'people': return Icons.people;
      case 'collaborative': return Icons.hub;
      default: return Icons.science;
    }
  }

  Color get categoryColor {
    switch (category) {
      case 'environment': return const Color(0xFF4CAF50);
      case 'lighting': return const Color(0xFFFF9800);
      case 'facility': return const Color(0xFF2196F3);
      case 'people': return const Color(0xFF9C27B0);
      case 'collaborative': return const Color(0xFFE91E63);
      default: return const Color(0xFF607D8B);
    }
  }
}

class ExperimentStep {
  final int step;
  final String title;
  final String description;

  ExperimentStep({
    required this.step,
    required this.title,
    required this.description,
  });

  factory ExperimentStep.fromJson(Map<String, dynamic> json) {
    return ExperimentStep(
      step: json['step'] ?? 0,
      title: json['title'] ?? '',
      description: json['description'] ?? '',
    );
  }
}
