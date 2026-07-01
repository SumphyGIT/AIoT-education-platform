import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/api_service.dart';

/// Reusable sensor trend line chart.
/// Responsive: x-axis label count adapts to available width via LayoutBuilder.
class SensorTrendChart extends StatefulWidget {
  final String deviceId;
  final String dataType;
  final String? title;
  final String? unit;
  final double height;
  final int hours;
  final int intervalSec;
  final Color lineColor;

  const SensorTrendChart({
    super.key,
    required this.deviceId,
    required this.dataType,
    this.title,
    this.unit,
    this.height = 180,
    this.hours = 1,
    this.intervalSec = 300,
    this.lineColor = const Color(0xFF4CAF50),
  });

  @override
  State<SensorTrendChart> createState() => _SensorTrendChartState();
}

class _SensorTrendChartState extends State<SensorTrendChart> {
  List<Map<String, dynamic>> _data = [];
  List<DateTime> _times = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SensorTrendChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deviceId != widget.deviceId ||
        oldWidget.dataType != widget.dataType ||
        oldWidget.hours != widget.hours) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    // Try with given parameters; if too few data points, retry with wider range
    int tryHours = widget.hours;
    List<Map<String, dynamic>>? raw;
    for (int attempt = 0; attempt < 3; attempt++) {
      final res = await ApiService.getSensorTrend(
        widget.deviceId,
        widget.dataType,
        hours: tryHours,
        intervalSec: widget.intervalSec,
      );
      if (res['success'] == true && res['data'] != null) {
        raw = List<Map<String, dynamic>>.from(res['data']);
        if (raw!.length >= 2 || attempt == 2) break;
        tryHours *= 4; // widen: 1h→4h→16h or 6h→24h→96h
      } else {
        break; // API error, don't retry
      }
    }

    if (!mounted) return;
    if (raw != null && raw.isNotEmpty) {
      final times = <DateTime>[];
      for (var r in raw) {
        try {
          times.add(DateTime.parse(r['time_bucket'] as String));
        } catch (_) {
          times.add(DateTime.now());
        }
      }
      setState(() {
        _data = raw!;
        _times = times;
        _loading = false;
      });
    } else {
      setState(() {
        _error = '暂无数据';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title ?? widget.dataType;

    return SizedBox(
      height: widget.height,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.show_chart, size: 16,
                      color: widget.lineColor.withOpacity(0.8)),
                  const SizedBox(width: 6),
                  Text(title,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                  if (widget.unit != null) ...[
                    const SizedBox(width: 4),
                    Text('(${widget.unit})',
                        style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Expanded(child: _buildChart()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChart() {
    if (_loading) {
      return const Center(
          child: SizedBox(
              width: 20, height: 20,
              child: CircularProgressIndicator(strokeWidth: 2)));
    }
    if (_error != null) {
      return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(_error!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: Colors.grey[500])),
          ));
    }
    if (_data.isEmpty) {
      return Center(
          child: Text('暂无数据',
              style: TextStyle(fontSize: 12, color: Colors.grey[400])));
    }

    // Parse data into spots and time labels
    final spots = <FlSpot>[];
    double minVal = double.infinity;
    double maxVal = double.negativeInfinity;

    for (int i = 0; i < _data.length; i++) {
      final v = (_data[i]['avg_val'] as num?)?.toDouble() ?? 0;
      spots.add(FlSpot(i.toDouble(), v));
      if (v < minVal) minVal = v;
      if (v > maxVal) maxVal = v;
    }

    // Guard: need at least 2 points for a line
    if (spots.length < 2) {
      return Center(
          child: Text('数据点不足（${spots.length}个），无法绘制趋势',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.grey[500])));
    }

    // Y-axis range with sensible padding
    final range = (maxVal - minVal).abs();
    final yPadding = range > 0.01 ? range * 0.3 : 1.0;
    final bottom = minVal - yPadding;
    final top = maxVal + yPadding;

    // Time labels for x-axis
    String _fmtTime(DateTime t) {
      final diff = DateTime.now().difference(t);
      if (diff.inHours < 24 && t.day == DateTime.now().day) {
        return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      } else if (diff.inDays < 7) {
        return '${t.month}/${t.day} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      } else {
        return '${t.month}/${t.day}';
      }
    }
    final timeLabels = _times.map(_fmtTime).toList();

    debugPrint('[Chart] ${widget.deviceId}/${widget.dataType}: spots=${spots.length} '
        'min=$minVal max=$maxVal bottom=$bottom top=$top');

    return LayoutBuilder(
      builder: (context, constraints) {
        // Target ~6 x-axis labels; scale based on available width
        final availWidth = constraints.maxWidth - 50;
        const labelCharWidth = 8.0;
        final timeStrLen = timeLabels.isNotEmpty ? timeLabels[0].length.toDouble() : 5.0;
        final fitLabels = (availWidth / (timeStrLen * labelCharWidth + 8)).floor().clamp(2, _data.length);
        final desiredCount = 6.clamp(2, _data.length);
        final targetCount = fitLabels.clamp(2, desiredCount);
        final rawInterval = _data.length / targetCount;
        final xInterval = rawInterval.ceil().clamp(1, _data.length);

        return LineChart(
          LineChartData(
            minX: 0,
            maxX: (spots.length - 1).toDouble(),
            minY: bottom,
            maxY: top,
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              getDrawingHorizontalLine: (value) => FlLine(
                color: Colors.grey[700]!.withOpacity(0.2),
                strokeWidth: 0.5,
              ),
            ),
            titlesData: FlTitlesData(
              show: true,
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  interval: xInterval.toDouble(),
                  getTitlesWidget: (value, meta) {
                    final idx = value.toInt();
                    if (idx < 0 || idx >= timeLabels.length) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        timeLabels[idx],
                        style: const TextStyle(fontSize: 10, color: Colors.white54),
                      ),
                    );
                  },
                ),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 42,
                  getTitlesWidget: (value, meta) {
                    // Only show a few clean labels: min, max, and midpoints
                    final eps = (top - bottom) * 0.05;
                    final isEdge = (value - bottom).abs() < eps ||
                        (value - top).abs() < eps;
                    if (isEdge) return const Text('');
                    final s = value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);
                    return Text(s,
                        style: TextStyle(fontSize: 9, color: Colors.grey[500]));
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
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: spots.length > 3,
                preventCurveOverShooting: true,
                color: widget.lineColor,
                barWidth: 2.5,
                dotData: FlDotData(
                  show: spots.length <= 12,
                  getDotPainter: (spot, percent, barData, index) =>
                      FlDotCirclePainter(
                    radius: 2.5,
                    color: widget.lineColor,
                    strokeWidth: 0,
                  ),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  color: widget.lineColor.withOpacity(0.12),
                ),
              ),
            ],
            lineTouchData: LineTouchData(
              enabled: true,
              touchTooltipData: LineTouchTooltipData(
                getTooltipItems: (touchedSpots) {
                  return touchedSpots.map((s) {
                    final idx = s.x.toInt();
                    final t = idx >= 0 && idx < _times.length ? _times[idx] : null;
                    final fullTime = t != null
                        ? '${t.year}-${t.month.toString().padLeft(2,'0')}-${t.day.toString().padLeft(2,'0')} '
                          '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}:${t.second.toString().padLeft(2,'0')}'
                        : '';
                    return LineTooltipItem(
                      '${s.y.toStringAsFixed(1)} ${widget.unit ?? ''}\n$fullTime',
                      const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold),
                    );
                  }).toList();
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
