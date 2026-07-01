import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/experiment.dart';
import '../providers/app_state.dart';

class ExperimentDetailScreen extends StatefulWidget {
  final Experiment experiment;

  const ExperimentDetailScreen({super.key, required this.experiment});

  @override
  State<ExperimentDetailScreen> createState() => _ExperimentDetailScreenState();
}

class _ExperimentDetailScreenState extends State<ExperimentDetailScreen> {
  int _currentStep = 0;
  bool _isRunning = false;

  Future<void> _startExperiment() async {
    setState(() => _isRunning = true);

    final state = context.read<AppState>();
    final rules = _agentRules[widget.experiment.experimentCode];
    final steps = [
      '发现设备: ${(rules?['devices'] as List?)?.join(', ') ?? '自动扫描'}\n',
      '绑定 MQTT 主题\n',
      '加载校验规则\n',
      '查询传感器数据\n',
      '比对规则 → 校验结果',
    ];

    // 逐步提示
    for (final step in steps) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🤖 DataConveyer: $step'),
          duration: const Duration(milliseconds: 800),
          backgroundColor: const Color(0xFF7C4DFF),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(bottom: 80, left: 16, right: 16),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 600));
    }

    await state.startExperiment(widget.experiment.experimentCode);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('✅ 实验执行完成'),
          backgroundColor: const Color(0xFF4CAF50),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final result = state.experimentResult;
    final exp = widget.experiment;

    return Scaffold(
      appBar: AppBar(
        title: Text(exp.experimentName, style: const TextStyle(fontSize: 17)),
        backgroundColor: exp.categoryColor.withOpacity(0.1),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 实验信息头部
          Card(
            color: exp.categoryColor.withOpacity(0.05),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(exp.categoryIcon, color: exp.categoryColor, size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(exp.experimentName,
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Chip(
                              label: Text(exp.categoryLabel, style: const TextStyle(fontSize: 11)),
                              backgroundColor: exp.categoryColor.withOpacity(0.1),
                              padding: EdgeInsets.zero,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(exp.description,
                      style: TextStyle(fontSize: 14, color: Colors.grey[700])),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 数据搬运工准备状态
          _SectionHeader(
            icon: Icons.memory,
            title: '数据搬运工 · 准备状态',
            color: const Color(0xFF7C4DFF),
          ),
          Card(
            color: const Color(0xFF7C4DFF).withOpacity(0.04),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildAgentStatus(exp.experimentCode),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 一键实验按钮
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: state.isLoading ? null : _startExperiment,
              icon: state.isLoading
                  ? const SizedBox(width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.play_arrow, size: 24),
              label: Text(state.isLoading ? '实验执行中...' : '一键实验 · 免代码自动执行',
                  style: const TextStyle(fontSize: 16)),
              style: ElevatedButton.styleFrom(
                backgroundColor: exp.categoryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 仪器准备
          if (exp.instruments != null && exp.instruments!.isNotEmpty) ...[
            _SectionHeader(
              icon: Icons.build,
              title: '仪器准备',
              color: const Color(0xFF1565C0),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(exp.instruments!,
                    style: const TextStyle(fontSize: 14, height: 1.6)),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 实验步骤引导
          if (exp.steps != null && exp.steps!.isNotEmpty) ...[
            _SectionHeader(
              icon: Icons.list_alt,
              title: '实验步骤',
              color: const Color(0xFF4CAF50),
            ),
            Card(
              child: Column(
                children: exp.steps!.map((step) {
                  final index = exp.steps!.indexOf(step);
                  final isActive = index == _currentStep;
                  final isDone = index < _currentStep;

                  return InkWell(
                    onTap: () => setState(() => _currentStep = index),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            width: isActive ? 3 : 1,
                            color: isDone ? const Color(0xFF4CAF50)
                                : isActive ? exp.categoryColor : Colors.grey[300]!,
                          ),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 28, height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDone ? const Color(0xFF4CAF50)
                                  : isActive ? exp.categoryColor : Colors.grey[300],
                            ),
                            child: Center(
                              child: isDone
                                  ? const Icon(Icons.check, color: Colors.white, size: 16)
                                  : Text('${step.step}',
                                      style: TextStyle(
                                          color: isActive ? Colors.white : Colors.grey[600],
                                          fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(step.title,
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                                        color: isActive ? exp.categoryColor : null)),
                                const SizedBox(height: 4),
                                Text(step.description,
                                    style: TextStyle(fontSize: 13, color: Colors.grey[600])),
                              ],
                            ),
                          ),
                          if (isActive)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: exp.categoryColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text('当前',
                                  style: TextStyle(color: Colors.white, fontSize: 11)),
                            ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 参考结果
          if (exp.referenceResult != null && exp.referenceResult!.isNotEmpty) ...[
            _SectionHeader(
              icon: Icons.assessment,
              title: '参考结果',
              color: const Color(0xFFFF9800),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(exp.referenceResult!,
                    style: TextStyle(fontSize: 14, height: 1.6,
                        color: Colors.grey[800])),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 实验执行结果
          if (result != null) ...[
            _SectionHeader(
              icon: Icons.check_circle,
              title: '实验结果',
              color: const Color(0xFF2196F3),
            ),
            Card(
              color: (result['data']?['success'] == true || result['success'] == true)
                  ? Colors.green.withOpacity(0.05)
                  : Colors.red.withOpacity(0.05),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          (result['data']?['success'] == true || result['success'] == true)
                              ? Icons.check_circle : Icons.error,
                          color: (result['data']?['success'] == true || result['success'] == true)
                              ? Colors.green : Colors.red,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          (result['data']?['success'] == true || result['success'] == true)
                              ? '实验执行成功' : '实验执行失败',
                          style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold,
                            color: (result['data']?['success'] == true || result['success'] == true)
                                ? Colors.green : Colors.red,
                          ),
                        ),
                      ],
                    ),
                    if (result['data']?['experiment_name'] != null) ...[
                      const SizedBox(height: 8),
                      Text('实验: ${result['data']['experiment_name']}'),
                    ],
                    if (result['data']?['tasks_executed'] != null) ...[
                      const SizedBox(height: 4),
                      Text('执行步骤: ${result['data']['tasks_executed']} 个'),
                    ],
                    if (result['data']?['message'] != null) ...[
                      const SizedBox(height: 4),
                      Text('${result['data']['message']}'),
                    ],
                    if (result['data']?['verification'] != null) ...[
                      const SizedBox(height: 8),
                      const Divider(),
                      Text('校验结果:',
                          style: TextStyle(fontWeight: FontWeight.w500,
                              color: Colors.grey[700])),
                      if (result['data']['verification']['checks'] != null)
                        ...((result['data']['verification']['checks'] as List?) ?? [])
                            .map((check) => Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Row(
                                    children: [
                                      Icon(
                                        check['pass'] == true
                                            ? Icons.check : Icons.close,
                                        size: 16,
                                        color: check['pass'] == true
                                            ? Colors.green : Colors.red,
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          '${check['data_type']}: ${check['message'] ?? ""}',
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                    ],
                                  ),
                                )),
                    ],
                    if (result['data']?['verification']?['summary'] != null) ...[
                      const SizedBox(height: 8),
                      Text('📋 ${result['data']['verification']['summary']}',
                          style: TextStyle(fontSize: 13, color: Colors.grey[600])),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============ AI 实验规则映射 ============
const _agentRules = {
  'EXP-ENV-001': {
    'name': '城市环境监测',
    'devices': ['dht11-001 (温湿度传感器)'],
    'topics': ['iot/esp32/001/data', 'iot/sensor/dht11/001/+'],
    'rules': ['温度 10~40°C', '湿度 15~95%'],
    'dataTypes': ['temperature', 'humidity'],
  },
  'EXP-LIGHT-001': {
    'name': '智慧路灯自动控制',
    'devices': ['photo-001 (光敏传感器)', 'led-001 (LED模块)'],
    'topics': ['iot/esp32/001/data', 'iot/sensor/photo/001', 'iot/actuator/led/001/status'],
    'rules': ['光照 0~4095 lux', 'LED 状态响应'],
    'dataTypes': ['light', 'led_state'],
  },
  'EXP-FACILITY-001': {
    'name': '城市公共设施状态监测',
    'devices': ['ultrasonic-001 (超声波)', 'tilt-001 (倾斜开关)'],
    'topics': ['iot/esp32/001/data', 'iot/sensor/ultrasonic/001', 'iot/sensor/tilt/001'],
    'rules': ['超声波距离 0~400cm', '倾斜状态检测'],
    'dataTypes': ['distance', 'tilt'],
  },
  'EXP-PEOPLE-001': {
    'name': '区域人流统计',
    'devices': ['pir-001 (人体红外)'],
    'topics': ['iot/esp32/001/data', 'iot/sensor/pir/001'],
    'rules': ['PIR 运动检测 0/1', '人流计数递增'],
    'dataTypes': ['motion', 'motion_count'],
  },
  'EXP-LINKAGE-001': {
    'name': 'MQTT多设备智慧城市联动',
    'devices': ['dht11-001 (温湿度)', 'pir-001 (人体红外)', 'relay-001 (继电器)', 'photo-001 (光敏)', 'led-001 (LED)'],
    'topics': ['iot/esp32/001/data', 'iot/actuator/relay/001/status', 'iot/actuator/led/001/status'],
    'rules': ['温度>28°C+有人→继电器ON', '光照<1000+有人→LED ON'],
    'dataTypes': ['temperature', 'motion', 'relay_state', 'light', 'led_state'],
  },
};

Widget _buildAgentStatus(String experimentCode) {
  final rules = _agentRules[experimentCode];
  if (rules == null) return const Text('无实验规则数据');
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(children: [
        const Icon(Icons.devices, size: 16, color: Color(0xFF7C4DFF)),
        const SizedBox(width: 8),
        const Text('自动发现设备', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      ]),
      const SizedBox(height: 4),
      ...((rules['devices'] as List).map((d) => Padding(
            padding: const EdgeInsets.only(left: 24, bottom: 2),
            child: Text('• $d', style: TextStyle(fontSize: 12, color: Colors.grey[700])),
          ))),
      const SizedBox(height: 10),
      Row(children: [
        const Icon(Icons.wifi, size: 16, color: Color(0xFF7C4DFF)),
        const SizedBox(width: 8),
        const Text('自动绑定 MQTT 主题', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      ]),
      const SizedBox(height: 4),
      ...((rules['topics'] as List).map((t) => Padding(
            padding: const EdgeInsets.only(left: 24, bottom: 2),
            child: Text('• $t', style: TextStyle(fontSize: 12, color: Colors.grey[700])),
          ))),
      const SizedBox(height: 10),
      Row(children: [
        const Icon(Icons.rule, size: 16, color: Color(0xFF7C4DFF)),
        const SizedBox(width: 8),
        const Text('自动加载校验规则', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      ]),
      const SizedBox(height: 4),
      ...((rules['rules'] as List).map((r) => Padding(
            padding: const EdgeInsets.only(left: 24, bottom: 2),
            child: Text('• $r', style: TextStyle(fontSize: 12, color: Colors.grey[700])),
          ))),
    ],
  );
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;

  const _SectionHeader({
    required this.icon, required this.title, required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Text(title,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }
}
