import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/experiment.dart';
import '../providers/app_state.dart';
import 'experiment_detail_screen.dart';

class ExperimentListScreen extends StatefulWidget {
  const ExperimentListScreen({super.key});

  @override
  State<ExperimentListScreen> createState() => _ExperimentListScreenState();
}

class _ExperimentListScreenState extends State<ExperimentListScreen> {
  String? _selectedCategory;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final experiments = state.experiments;

    final categories = ['全部', '环境监测', '智能照明', '设施监测', '人流统计', '多设备联动'];
    final categoryMap = {
      '环境监测': 'environment', '智能照明': 'lighting',
      '设施监测': 'facility', '人流统计': 'people', '多设备联动': 'collaborative',
    };

    List<Experiment> filtered = experiments;
    if (_selectedCategory != null && _selectedCategory != '全部') {
      final cat = categoryMap[_selectedCategory];
      if (cat != null) {
        filtered = experiments.where((e) => e.category == cat).toList();
      }
    }

    return RefreshIndicator(
      onRefresh: () => state.loadExperiments(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 分类筛选
          Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: categories.map((cat) {
                  final isSelected = (_selectedCategory ?? '全部') == cat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(cat),
                      selected: isSelected,
                      onSelected: (selected) {
                        setState(() => _selectedCategory = selected ? cat : '全部');
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // 实验列表
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.science_outlined, size: 64, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text('暂无实验', style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                        const SizedBox(height: 8),
                        ElevatedButton(
                          onPressed: () => state.loadExperiments(),
                          child: const Text('加载实验'),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final exp = filtered[index];
                      return _ExperimentCard(
                        experiment: exp,
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(
                            builder: (_) => ExperimentDetailScreen(experiment: exp),
                          ));
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ExperimentCard extends StatelessWidget {
  final Experiment experiment;
  final VoidCallback onTap;

  const _ExperimentCard({required this.experiment, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: experiment.categoryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(experiment.categoryIcon,
                    color: experiment.categoryColor, size: 32),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(experiment.experimentName,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(experiment.description,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: Colors.grey[600])),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Chip(
                          label: Text(experiment.categoryLabel,
                              style: const TextStyle(fontSize: 11)),
                          backgroundColor: experiment.categoryColor.withOpacity(0.1),
                          labelStyle: TextStyle(color: experiment.categoryColor),
                          padding: EdgeInsets.zero,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.timer_outlined, size: 14, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Text('${experiment.durationMinutes ?? 30}分钟',
                            style: TextStyle(fontSize: 12, color: Colors.grey[500])),
                        const SizedBox(width: 12),
                        Icon(Icons.speed, size: 14,

                            color: experiment.difficulty == 'hard'
                                ? Colors.red
                                : experiment.difficulty == 'medium'
                                    ? Colors.orange : Colors.green),
                        const SizedBox(width: 4),
                        Text(experiment.difficulty == 'hard'
                                ? '困难' : experiment.difficulty == 'medium' ? '中等' : '简单',
                            style: TextStyle(fontSize: 12, color: Colors.grey[500])),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
