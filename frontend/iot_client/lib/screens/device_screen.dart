import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_gauges/gauges.dart';
import '../models/device.dart';
import '../models/sensor_data.dart';
import '../providers/app_state.dart';
import '../services/api_service.dart';
import '../widgets/sensor_trend_chart.dart';

class DeviceScreen extends StatefulWidget {
  const DeviceScreen({super.key});

  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen> {
  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final devices = state.devices;
    final onlineCount = devices.where((d) => d.isOnline).length;

    return RefreshIndicator(
      onRefresh: () => state.loadDevices(),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4CAF50).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle,
                          color: Color(0xFF4CAF50), size: 16),
                      const SizedBox(width: 4),
                      Text('在线: $onlineCount',
                          style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF4CAF50))),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('总计: ${devices.length}',
                      style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: Colors.grey[700])),
                ),
              ],
            ),
          ),
          Expanded(
            child: devices.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.devices_other,
                            size: 64, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text('暂无设备',
                            style: TextStyle(
                                color: Colors.grey[600], fontSize: 16)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: devices.length,
                    itemBuilder: (context, index) {
                      final device = devices[index];
                      return _DeviceCard(device: device);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  final Device device;

  const _DeviceCard({required this.device});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Stack(
          children: [
            Icon(device.icon,
                size: 32, color: Theme.of(context).colorScheme.primary),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color:
                      device.isOnline ? const Color(0xFF4CAF50) : Colors.grey,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
          ],
        ),
        title: Text(device.deviceName,
            style: const TextStyle(fontWeight: FontWeight.w500)),
        subtitle: Text(
            '${device.deviceId} · ${device.location ?? "未指定位置"}',
            style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        trailing: PopupMenuButton(
          itemBuilder: (context) => [
            const PopupMenuItem(value: 'diagnose', child: Text('故障诊断')),
            const PopupMenuItem(value: 'simulate', child: Text('模拟数据')),
          ],
          onSelected: (value) {
            final state = context.read<AppState>();
            if (value == 'diagnose') {
              state.diagnoseDevice(device.deviceId);
              _showDiagnosis(context);
            } else if (value == 'simulate') {
              state.simulateData(device.deviceId);
            }
          },
        ),
      ),
    );
  }

  void _showDiagnosis(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          builder: (_, scrollController) {
            return Consumer<AppState>(
              builder: (_, state, __) {
                final diag = state.diagnosisResult;
                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(24),
                  children: [
                    const Text('设备诊断',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    if (diag != null) ...[
                      Text('设备: ${diag['device_name'] ?? '-'}'),
                      Text(
                          '状态: ${diag['actual_online'] == true ? "在线" : "离线"} (上报: ${diag['reported_status'] ?? '-'})'),
                      Text('最后在线: ${diag['last_online'] ?? '-'}'),
                      if (diag['recent_data_available'] == true)
                        Text('最近数据: 有'),
                      if ((diag['issues'] as List?)?.isNotEmpty == true) ...[
                        const SizedBox(height: 12),
                        const Text('问题:',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: Colors.red)),
                        ...((diag['issues'] as List?) ?? [])
                            .map((i) => Text('\u2022 $i')),
                      ],
                      if ((diag['suggestions'] as List?)?.isNotEmpty == true) ...[
                        const SizedBox(height: 12),
                        const Text('建议:',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: Colors.blue)),
                        ...((diag['suggestions'] as List?) ?? [])
                            .map((s) => Text('\u2022 $s')),
                      ],
                    ] else
                      const Center(child: CircularProgressIndicator()),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}

// ============ 设备详情页 (路由 /device-detail) ============
class DeviceDetailScreen extends StatefulWidget {
  final String deviceId;
  const DeviceDetailScreen({super.key, required this.deviceId});

  @override
  State<DeviceDetailScreen> createState() => _DeviceDetailScreenState();
}

class _DeviceDetailScreenState extends State<DeviceDetailScreen> {
  Device? _device;
  List<SensorData> _sensorData = [];
  bool _loading = true;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadData();
    _refreshTimer =
        Timer.periodic(const Duration(seconds: 10), (_) => _loadSensorData());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    final deviceResult = await ApiService.getDevice(widget.deviceId);
    if (mounted) {
      setState(() {
        if (deviceResult['success'] == true && deviceResult['data'] != null) {
          _device = Device.fromJson(deviceResult['data']);
        }
        _loading = false;
      });
    }
    _loadSensorData();
  }

  Future<void> _loadSensorData() async {
    final sensorResult =
        await ApiService.getSensorData(widget.deviceId, limit: 50);
    if (mounted) {
      setState(() {
        if (sensorResult['success'] == true) {
          _sensorData = (sensorResult['data'] as List? ?? [])
              .map((e) => SensorData.fromJson(e))
              .toList();
        }
      });
    }
  }

  Map<String, double> _getLatestValues() {
    final vals = <String, double>{};
    final seen = <String>{};
    for (var item in _sensorData.reversed) {
      if (!seen.contains(item.dataType)) {
        seen.add(item.dataType);
        vals[item.dataType] = item.value;
      }
    }
    return vals;
  }

  Widget _buildGaugeRack() {
    final vals = _getLatestValues();
    final hasTemp = vals.containsKey('temperature');
    final hasHum = vals.containsKey('humidity');
    if (!hasTemp && !hasHum) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.speed, size: 18, color: Color(0xFF1565C0)),
                SizedBox(width: 6),
                Text('实时仪表',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (hasTemp)
                  Expanded(
                    child: _buildRadialGauge(
                      '温度', vals['temperature']!, '\u00b0C', 0, 50,
                      const Color(0xFFFF5722)),
                  ),
                if (hasHum)
                  Expanded(
                    child: _buildRadialGauge(
                      '湿度', vals['humidity']!, '%RH', 0, 100,
                      const Color(0xFF2196F3)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRadialGauge(String label, double value, String unit,
      double min, double max, Color color) {
    return SizedBox(
      height: 160,
      child: SfRadialGauge(
        axes: <RadialAxis>[
          RadialAxis(
            minimum: min,
            maximum: max,
            ranges: <GaugeRange>[
              GaugeRange(
                  startValue: min,
                  endValue: value,
                  color: color,
                  startWidth: 8,
                  endWidth: 8),
            ],
            pointers: <GaugePointer>[
              NeedlePointer(
                value: value,
                needleColor: color,
                knobStyle: const KnobStyle(color: Colors.white),
              ),
            ],
            annotations: <GaugeAnnotation>[
              GaugeAnnotation(
                widget: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(value.toStringAsFixed(1),
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: color)),
                    Text(unit,
                        style:
                            TextStyle(fontSize: 12, color: Colors.grey[600])),
                  ],
                ),
                angle: 90,
                positionFactor: 0.1,
              ),
            ],
            axisLabelStyle: const GaugeTextStyle(fontSize: 9),
            axisLineStyle: AxisLineStyle(
                thickness: 8,
                color: color.withOpacity(0.15)),
            showFirstLabel: false,
            showLastLabel: false,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSensorList() {
    final labels = {
      'temperature': '温度', 'humidity': '湿度', 'light': '光照',
      'distance': '距离', 'motion': '运动检测', 'motion_count': '人流计数',
      'tilt': '倾斜状态', 'led_state': 'LED',
      'led_brightness': 'LED亮度', 'relay_state': '继电器',
    };
    final unitLabels = {
      'temperature': '\u00b0C', 'humidity': '%RH', 'light': 'lux',
      'distance': 'cm', 'motion': '', 'motion_count': '次',
      'tilt': '', 'led_state': '',
      'led_brightness': 'PWM', 'relay_state': '',
    };
    final icons = {
      'temperature': Icons.thermostat, 'humidity': Icons.water_drop,
      'light': Icons.brightness_6, 'distance': Icons.straighten,
      'motion': Icons.directions_walk, 'motion_count': Icons.groups,
      'tilt': Icons.touch_app,
      'led_state': Icons.lightbulb, 'led_brightness': Icons.light_mode,
      'relay_state': Icons.power,
    };
    final seen = <String>{};
    final latest = <SensorData>[];
    for (var item in _sensorData) {
      if (!seen.contains(item.dataType)) {
        seen.add(item.dataType);
        latest.add(item);
      }
    }
    return latest.map((item) {
      final label = labels[item.dataType] ?? item.dataType;
      final unit = item.unit ?? unitLabels[item.dataType] ?? '';
      final displayVal = item.value == item.value.roundToDouble()
          ? item.value.toInt().toString()
          : item.value.toStringAsFixed(1);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(icons[item.dataType] ?? Icons.sensors,
                size: 20, color: Colors.blueGrey),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(fontSize: 14)),
            const Spacer(),
            Text('$displayVal $unit',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }).toList();
  }

  List<Widget> _buildTrendCharts() {
    const chartableTypes = {
      'temperature': '温度', 'humidity': '湿度', 'light': '光照',
      'distance': '距离', 'motion_count': '人流',
    };
    const typeColors = {
      'temperature': Color(0xFFFF5722),
      'humidity': Color(0xFF2196F3),
      'light': Color(0xFFFFC107),
      'distance': Color(0xFF9C27B0),
      'motion_count': Color(0xFF4CAF50),
    };
    const typeUnits = {
      'temperature': '\u00b0C', 'humidity': '%RH', 'light': 'lux',
      'distance': 'cm', 'motion_count': '次',
    };

    final seen = <String>{};
    final chartDataTypes = <String>[];
    for (var item in _sensorData) {
      if (!seen.contains(item.dataType) &&
          chartableTypes.containsKey(item.dataType)) {
        seen.add(item.dataType);
        chartDataTypes.add(item.dataType);
      }
    }

    if (chartDataTypes.isEmpty) return [];

    return [
      const Text('历史趋势',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      ...chartDataTypes.map((dt) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SensorTrendChart(
              deviceId: widget.deviceId,
              dataType: dt,
              title: chartableTypes[dt],
              unit: typeUnits[dt],
              height: 150,
              hours: 6,
              intervalSec: 600,
              lineColor: typeColors[dt] ?? const Color(0xFF4CAF50),
            ),
          )),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('设备详情: ${widget.deviceId}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _device == null
              ? const Center(child: Text('设备信息加载失败'))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_device!.deviceName,
                                style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),
                            Text('ID: ${_device!.deviceId}'),
                            Text(
                                '类型: ${_device!.deviceCategory ?? "-"}'),
                            Text('状态: ${_device!.statusText}'),
                          ],
                        ),
                      ),
                    ),
                    if (_sensorData.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _buildGaugeRack(),
                      const SizedBox(height: 8),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('实时传感器数据',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 12),
                              ..._buildSensorList(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._buildTrendCharts(),
                    ],
                  ],
                ),
    );
  }
}
