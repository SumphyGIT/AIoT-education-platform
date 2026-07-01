import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/alert.dart';
import '../providers/app_state.dart';

class AlertScreen extends StatefulWidget {
  const AlertScreen({super.key});
  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> {
  Timer? _pollTimer;
  String _filterSeverity = 'all';  // 新增：筛选状态

  @override
  void initState() {
    super.initState();
    // 首次加载 + 每10秒轮询
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadAlerts();
    });
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) context.read<AppState>().loadAlerts();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('告警中心'),
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null,
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final state = context.watch<AppState>();
    final alerts = state.alerts;

    // 统计未解决告警总数（不受筛选影响）
    final allUnresolved = alerts.where((a) => !a.resolved).toList();
    final totalUnresolved = allUnresolved.length;
    final criticalUnresolved = allUnresolved.where((a) => a.severity == 'critical').length;
    final warningUnresolved = allUnresolved.where((a) => a.severity == 'warning').length;
    final infoUnresolved = allUnresolved.where((a) => a.severity == 'info').length;

    // 筛选逻辑用于列表分组
    final filtered = _filterSeverity == 'all'
        ? alerts
        : alerts.where((a) => a.severity == _filterSeverity).toList();
    final unresolved = filtered.where((a) => !a.resolved).toList();
    final resolved = filtered.where((a) => a.resolved).toList();

    return RefreshIndicator(
      onRefresh: () => state.loadAlerts(),
      child: alerts.isEmpty
          ? ListView(children: [
              SizedBox(
                height: MediaQuery.of(context).size.height * 0.5,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.notifications_none, size: 64, color: Colors.grey[400]),
                      const SizedBox(height: 16),
                      Text('暂无告警信息',
                          style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                      Text('系统运行正常',
                          style: TextStyle(fontSize: 13, color: Colors.grey[500])),
                    ],
                  ),
                ),
              ),
            ])
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    _FilterChip(
                      label: '全部',
                      count: totalUnresolved,
                      value: 'all',
                      groupValue: _filterSeverity,
                      onSelected: (v) => setState(() => _filterSeverity = v),
                    ),
                    const SizedBox(width: 6),
                    _FilterChip(
                      label: '严重',
                      count: criticalUnresolved,
                      value: 'critical',
                      groupValue: _filterSeverity,
                      onSelected: (v) => setState(() => _filterSeverity = v),
                      color: const Color(0xFFE53935),
                    ),
                    const SizedBox(width: 6),
                    _FilterChip(
                      label: '警告',
                      count: warningUnresolved,
                      value: 'warning',
                      groupValue: _filterSeverity,
                      onSelected: (v) => setState(() => _filterSeverity = v),
                      color: const Color(0xFFFF9800),
                    ),
                    const SizedBox(width: 6),
                    _FilterChip(
                      label: '提示',
                      count: infoUnresolved,
                      value: 'info',
                      groupValue: _filterSeverity,
                      onSelected: (v) => setState(() => _filterSeverity = v),
                      color: const Color(0xFF2196F3),
                    ),
                    const Spacer(),
                    if (unresolved.isNotEmpty)
                      TextButton.icon(
                        icon: const Icon(Icons.done_all, size: 18),
                        label: const Text('全部解决', style: TextStyle(fontSize: 13)),
                        onPressed: () async {
                          state.clearAlerts();
                          for (final a in unresolved) {
                            await state.resolveAlert(a.id);
                          }
                          // 10 秒后轮询会拉取新告警
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                if (unresolved.isNotEmpty) ...[
                  Row(children: [
                    const Icon(Icons.warning_amber, color: Color(0xFFE53935), size: 20),
                    const SizedBox(width: 8),
                    Text('未解决告警 (${unresolved.length})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ]),
                  const SizedBox(height: 8),
                  ...unresolved.map((alert) => _AlertCard(
                    alert: alert,
                    onResolve: () => state.resolveAlert(alert.id),
                  )),
                ],

                if (resolved.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Row(children: [
                    const Icon(Icons.check_circle, color: Color(0xFF4CAF50), size: 20),
                    const SizedBox(width: 8),
                    Text('已解决告警 (${resolved.length})',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Colors.grey[600])),
                  ]),
                  const SizedBox(height: 8),
                  ...resolved.map((alert) => _AlertCard(alert: alert)),
                ],
              ],
            ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final String value;
  final String groupValue;
  final void Function(String) onSelected;
  final Color? color;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.value,
    required this.groupValue,
    required this.onSelected,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = value == groupValue;
    final fgColor = isSelected ? Colors.white : (color ?? Colors.grey[700]);
    final bgColor = isSelected
        ? (color ?? const Color(0xFF1565C0))
        : Colors.grey[200];

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => onSelected(value),
        child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? (color ?? const Color(0xFF1565C0)) : Colors.grey[300]!,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: fgColor,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: fgColor,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
}

class _AlertCard extends StatelessWidget {
  final AlertLog alert;
  final VoidCallback? onResolve;
  const _AlertCard({required this.alert, this.onResolve});

  @override
  Widget build(BuildContext context) {
    final isResolved = alert.resolved;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isResolved ? Colors.grey[100] : alert.severityColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            alert.severityIcon,
            color: isResolved ? Colors.grey[400] : alert.severityColor,
            size: 24,
          ),
        ),
        title: Text(alert.message,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500,
                color: isResolved ? Colors.grey[500] : null)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              '${alert.deviceId ?? "系统"} · ${alert.severityLabel} · ${alert.formattedTime}',
              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
            ),
          ],
        ),
        trailing: isResolved
            ? const Icon(Icons.check_circle, color: Color(0xFF4CAF50))
            : TextButton.icon(
                onPressed: onResolve,
                icon: const Icon(Icons.done, size: 16),
                label: const Text('处理', style: TextStyle(fontSize: 12)),
              ),
        isThreeLine: false,
      ),
    );
  }
}
