import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/api_service.dart';
import '../widgets/sensor_trend_chart.dart';
import '../models/alert.dart';
import 'alert_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  Timer? _refreshTimer;
  Map<String, dynamic>? _agentStatus;
  Map<String, dynamic>? _stats;
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) => _loadData());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final state = context.read<AppState>();
    await state.loadDevices();
    await state.loadAgentStatus();
    await state.loadAlerts();
    if (mounted) {
      final statusRes = await ApiService.getAgentStatus();
      final statsRes = await ApiService.getSystemStats();
      if (mounted) {
        setState(() {
          _agentStatus = statusRes['data'] ?? statusRes;
          _stats = (statsRes['data']?['stats'] ?? statsRes['stats'])
              as Map<String, dynamic>?;
        });
      }
    }
  }

  // ==================== BUILD ====================

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final devices = state.devices;
    final onlineCount = devices.where((d) => d.isOnline).length;
    final alerts = state.alerts;
    final unresolvedAlerts = alerts.where((a) => !a.resolved).length;

    return RefreshIndicator(
      onRefresh: _loadData,
      child: Column(
        children: [
          _buildPageHeader(),
          TabBar(
            controller: _tabController,
            tabs: const [
              Tab(icon: Icon(Icons.dashboard, size: 18), text: '概览'),
              Tab(icon: Icon(Icons.devices, size: 18), text: '设备分析'),
              Tab(icon: Icon(Icons.notifications, size: 18), text: '告警中心'),
            ],
            labelColor: const Color(0xFF1565C0),
            unselectedLabelColor: Colors.grey,
            indicatorColor: const Color(0xFF1565C0),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(state, devices, onlineCount, alerts, unresolvedAlerts),
                _buildDevicesTab(state, devices),
                _buildAlertsTab(state),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== PAGE HEADER ====================

  Widget _buildPageHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          const Icon(Icons.sensors, color: Color(0xFF1565C0), size: 28),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('IoT 平台实时状态总览',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('数据每 10 秒自动刷新',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: _loadData,
          ),
        ],
      ),
    );
  }

  // ==================== OVERVIEW TAB ====================

  Widget _buildOverviewTab(AppState state, List devices, int onlineCount,
      List alerts, int unresolvedAlerts) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildAgentCard(devices, onlineCount, alerts),
        const SizedBox(height: 16),
        _buildStatCards(state, devices, onlineCount, unresolvedAlerts),
        const SizedBox(height: 20),
        _buildTrendSection(),
      ],
    );
  }

  Widget _buildAgentCard(List devices, int onlineCount, List alerts) {
    return Card(
      color: const Color(0xFF1A237E),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.memory, color: Colors.white, size: 24),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('数据搬运工引擎',
                      style: TextStyle(color: Colors.white70, fontSize: 13)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (_agentStatus?['mqtt_connected'] == true)
                        ? const Color(0xFF4CAF50)
                        : const Color(0xFFFF9800),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    (_agentStatus?['mqtt_connected'] == true)
                        ? 'MQTT在线'
                        : 'MQTT离线',
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _agentStatus?['agent'] ?? 'DataConveyer v2.0',
              style: const TextStyle(
                  color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              '运行 ${_formatUptime(_agentStatus?['uptime_seconds'])} | '
              '在线 ${_agentStatus?['online_devices'] ?? onlineCount}/$onlineCount 台 | '
              '在线率 ${devices.isNotEmpty ? (onlineCount * 100 ~/ devices.length) : 0}%',
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              '自动发现 ${devices.length} 设备 · 自动绑定 10 条规则 · 自动加载 5 实验',
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCards(
      AppState state, List devices, int onlineCount, int unresolvedAlerts) {
    return Column(
      children: [
        Row(
          children: [
            _StatCard(
                icon: Icons.devices,
                label: '设备总数',
                value: '${devices.length}',
                sub: '在线 $onlineCount',
                color: const Color(0xFF2196F3)),
            const SizedBox(width: 12),
            _StatCard(
                icon: Icons.science,
                label: '实验模板',
                value: '${state.experiments.length}',
                sub: '5大场景',
                color: const Color(0xFF4CAF50)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _StatCard(
                icon: Icons.warning_amber,
                label: '未解决告警',
                value: '$unresolvedAlerts',
                sub: unresolvedAlerts > 0 ? '需处理' : '全部正常',
                color: unresolvedAlerts > 0
                    ? const Color(0xFFFF5722)
                    : const Color(0xFF4CAF50)),
            const SizedBox(width: 12),
            _StatCard(
                icon: Icons.storage,
                label: '数据总数',
                value: '${_stats?['total_data_points'] ?? '-'}',
                sub: '采集速率 ${_agentStatus?['data_rate_per_second'] ?? '-'} 条/秒',
                color: const Color(0xFF9C27B0)),
          ],
        ),
      ],
    );
  }

  Widget _buildTrendSection() {
    return Column(
      children: [
        const Row(
          children: [
            Icon(Icons.show_chart, size: 20, color: Color(0xFF1565C0)),
            SizedBox(width: 8),
            Expanded(
              child: Text('传感器趋势',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: SensorTrendChart(
                deviceId: 'dht11-001',
                dataType: 'temperature',
                title: '温度',
                unit: '°C',
                height: 160,
                hours: 1,
                intervalSec: 120,
                lineColor: const Color(0xFFFF5722),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SensorTrendChart(
                deviceId: 'dht11-001',
                dataType: 'humidity',
                title: '湿度',
                unit: '%RH',
                height: 160,
                hours: 1,
                intervalSec: 120,
                lineColor: const Color(0xFF2196F3),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SensorTrendChart(
          deviceId: 'photo-001',
          dataType: 'light',
          title: '光照',
          unit: 'lux',
          height: 140,
          hours: 1,
          intervalSec: 120,
          lineColor: const Color(0xFFFFC107),
        ),
      ],
    );
  }

  // ==================== DEVICES TAB ====================

  Widget _buildDevicesTab(AppState state, List devices) {
    // Build category counts for bar chart
    final catCounts = <String, int>{};
    for (var d in devices) {
      final cat = d.deviceCategory ?? d.deviceType ?? 'other';
      catCounts[cat] = (catCounts[cat] ?? 0) + 1;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Category bar chart
        if (catCounts.isNotEmpty) ...[
          const Text('设备类型分布',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SizedBox(
            height: 180,
            child: _buildCategoryBarChart(catCounts),
          ),
          const SizedBox(height: 20),
        ],
        Row(
          children: [
            const Icon(Icons.sensors, size: 20, color: Color(0xFF1565C0)),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('设备实时状态',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            TextButton.icon(
              onPressed: state.isLoading ? null : () => state.simulateAll(),
              icon: const Icon(Icons.play_circle, size: 18),
              label: const Text('一键模拟', style: TextStyle(fontSize: 13)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (state.isLoading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (devices.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(
                children: [
                  const Icon(Icons.devices_other, size: 48, color: Colors.grey),
                  const SizedBox(height: 16),
                  const Text('暂无设备数据',
                      style: TextStyle(color: Colors.grey, fontSize: 16)),
                  const SizedBox(height: 8),
                  const Text('请先启动硬件或点击模拟数据',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => state.simulateAll(),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('生成模拟数据'),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1565C0)),
                  ),
                ],
              ),
            ),
          )
        else
          ...devices.map((device) => Card(
                child: ListTile(
                  leading: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: device.statusColor,
                    ),
                  ),
                  title: Text(device.deviceName,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w500)),
                  subtitle: Text(
                      '${device.deviceId} · ${device.deviceCategory ?? device.deviceType}',
                      style: const TextStyle(fontSize: 11)),
                  trailing: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: device.statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(device.statusText,
                        style: TextStyle(
                            fontSize: 11, color: device.statusColor)),
                  ),
                  onTap: () async {
                    final state = context.read<AppState>();
                    final did = device.deviceId;
                    if (did.isNotEmpty) {
                      await state.diagnoseDevice(did);
                    }
                    if (context.mounted) {
                      Navigator.pushNamed(context, '/device-detail/$did');
                    }
                  },
                ),
              )),
      ],
    );
  }

  // ==================== ALERTS TAB ====================

  // ==================== ALERTS TAB (REFACTORED TO OVERVIEW) ====================

  Widget _buildAlertsTab(AppState state) {
    final all = state.alerts ?? [];
    final unresolved = all.where((a) => !a.resolved).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final recentAlerts = unresolved.take(5).toList();
    final criticalCount = unresolved.where((a) => a.severity == 'critical').length;

    // 如果数据为空，触发一次延迟加载
    if (all.isEmpty && !state.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        state.loadAlerts();
      });
    }

    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              const Icon(Icons.warning_amber, color: Color(0xFFE53935), size: 22),
              const SizedBox(width: 8),
              Text(
                '未解决告警 (${unresolved.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              if (criticalCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE53935).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '严重 $criticalCount',
                    style: const TextStyle(color: Color(0xFFE53935), fontSize: 12),
                  ),
                ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AlertScreen()),
                  );
                },
                icon: const Icon(Icons.arrow_forward, size: 16),
                label: const Text('查看全部', style: TextStyle(fontSize: 13)),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF1565C0),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // List
          if (recentAlerts.isEmpty)
            Center(
              heightFactor: 3,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline, size: 48, color: Colors.green[300]),
                  const SizedBox(height: 8),
                  Text('暂无未解决告警', style: TextStyle(color: Colors.grey[600])),
                ],
              ),
            )
          else
            ...recentAlerts.map((alert) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 10,
                  backgroundColor: alert.severityColor,
                  child: Icon(alert.severityIcon, size: 12, color: Colors.white),
                ),
                title: Text(
                  alert.message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
                trailing: Text(alert.formattedTime, style: TextStyle(fontSize: 11, color: Colors.grey[500])),
              ),
            )),
          if (unresolved.length > 5)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '还有 ${unresolved.length - 5} 条告警未显示，点击"查看全部"处理',
                style: TextStyle(fontSize: 11, color: Colors.grey[500]),
              ),
            ),
        ],
      ),
    );
  }

  // ==================== HELPERS ====================

  Widget _buildCategoryBarChart(Map<String, int> catCounts) {
    final cats = catCounts.entries.toList();
    final barColors = const [
      Color(0xFF2196F3), Color(0xFF4CAF50), Color(0xFFFFC107),
      Color(0xFFFF5722), Color(0xFF9C27B0), Color(0xFF00BCD4),
    ];

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: (cats.map((e) => e.value).reduce((a, b) => a > b ? a : b) + 1)
            .toDouble(),
        barGroups: List.generate(cats.length, (i) {
          return BarChartGroupData(
            x: i,
            barRods: [
              BarChartRodData(
                toY: cats[i].value.toDouble(),
                color: barColors[i % barColors.length],
                width: 28,
                borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(4), topRight: Radius.circular(4)),
              ),
            ],
          );
        }),
        titlesData: FlTitlesData(
          show: true,
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= cats.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(cats[idx].key,
                      style: const TextStyle(fontSize: 10),
                      overflow: TextOverflow.ellipsis),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: 1,
              getTitlesWidget: (value, meta) {
                if (value == value.roundToDouble() && value > 0) {
                  return Text(value.toInt().toString(),
                      style: TextStyle(fontSize: 9, color: Colors.grey[500]));
                }
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: const Border(
            bottom: BorderSide(color: Color(0x33FFFFFF), width: 0.5),
            left: BorderSide(color: Color(0x33FFFFFF), width: 0.5),
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: Colors.grey[700]!.withOpacity(0.2),
            strokeWidth: 0.5,
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              return BarTooltipItem(
                '${cats[group.x].key}\n${rod.toY.toInt()} 台',
                const TextStyle(color: Colors.white, fontSize: 11),
              );
            },
          ),
        ),
      ),
    );
  }

  String _formatUptime(dynamic seconds) {
    if (seconds == null) return '--';
    final s = (seconds is double) ? seconds.toInt() : (seconds as num).toInt();
    if (s < 60) return '${s}s';
    if (s < 3600) return '${s ~/ 60}min';
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    return '${h}h${m}min';
  }
}

// ==================== STAT CARD ====================

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(label,
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]))),
              ]),
              const SizedBox(height: 8),
              Text(value,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: color)),
              const SizedBox(height: 2),
              Text(sub, style: TextStyle(fontSize: 11, color: Colors.grey[500])),
            ],
          ),
        ),
      ),
    );
  }
}
