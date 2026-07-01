import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../models/platform_user.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadUsers();
    });
  }

  void _showEditDialog({PlatformUser? user}) {
    final isNew = user == null;
    final nameCtrl = TextEditingController(text: user?.name ?? '');
    final usernameCtrl = TextEditingController(text: user?.username ?? '');
    final passCtrl = TextEditingController();
    String role = user?.role ?? 'student';
    final classNameCtrl = TextEditingController(text: user?.className ?? '');
    final studentNoCtrl = TextEditingController(text: user?.studentNo ?? '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isNew ? '添加用户' : '编辑用户'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: usernameCtrl,
                  decoration: const InputDecoration(labelText: '用户名', border: OutlineInputBorder()),
                  enabled: isNew,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  decoration: InputDecoration(
                    labelText: isNew ? '密码' : '新密码（留空不修改）',
                    border: const OutlineInputBorder(),
                  ),
                  obscureText: true,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '姓名', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(labelText: '角色', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'student', child: Text('学生')),
                    DropdownMenuItem(value: 'teacher', child: Text('教师')),
                    DropdownMenuItem(value: 'admin', child: Text('管理员')),
                  ],
                  onChanged: (v) => setDialogState(() => role = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: classNameCtrl,
                  decoration: const InputDecoration(labelText: '班级', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: studentNoCtrl,
                  decoration: const InputDecoration(labelText: '学号', border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () async {
                final appState = context.read<AppState>();
                bool ok;
                if (isNew) {
                  if (usernameCtrl.text.trim().isEmpty || passCtrl.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('用户名和密码不能为空')),
                    );
                    return;
                  }
                  ok = await appState.createUser(
                    usernameCtrl.text.trim(),
                    passCtrl.text.trim(),
                    role,
                    nameCtrl.text.trim().isEmpty ? usernameCtrl.text.trim() : nameCtrl.text.trim(),
                  );
                } else {
                  final data = <String, dynamic>{
                    'name': nameCtrl.text.trim(),
                    'role': role,
                    'className': classNameCtrl.text.trim(),
                    'studentNo': studentNoCtrl.text.trim(),
                  };
                  if (passCtrl.text.isNotEmpty) data['password'] = passCtrl.text;
                  ok = await appState.updateUser(user.id, data);
                }
                if (ctx.mounted) {
                  if (ok) {
                    Navigator.pop(ctx);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(appState.errorMessage ?? '操作失败')),
                    );
                  }
                }
              },
              child: Text(isNew ? '创建' : '保存'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(PlatformUser user) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: Text('确定要删除用户「${user.name}」(${user.username}) 吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final ok = await context.read<AppState>().deleteUser(user.id);
              if (ctx.mounted) Navigator.pop(ctx);
              if (!ok && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(context.read<AppState>().errorMessage ?? '删除失败')),
                );
              }
            },
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final isAdmin = appState.role == 'admin';

    return Scaffold(
      appBar: AppBar(
        title: const Text('账号管理'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      body: appState.users.isEmpty && !appState.usersLoaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // 当前用户信息卡片
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                          child: Text(
                            appState.name.isNotEmpty ? appState.name[0] : '?',
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(appState.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text('@${appState.username}  ·  ${_roleLabel(appState.role)}',
                                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // 用户管理（仅管理员可见）
                if (isAdmin) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('用户列表 (${appState.users.length})',
                          style: Theme.of(context).textTheme.titleMedium),
                      FilledButton.icon(
                        onPressed: () => _showEditDialog(),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('添加用户'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('ID')),
                          DataColumn(label: Text('用户名')),
                          DataColumn(label: Text('姓名')),
                          DataColumn(label: Text('角色')),
                          DataColumn(label: Text('班级')),
                          DataColumn(label: Text('学号')),
                          DataColumn(label: Text('操作')),
                        ],
                        rows: appState.users.map((u) => DataRow(cells: [
                          DataCell(Text('${u.id}')),
                          DataCell(Text(u.username)),
                          DataCell(Text(u.name)),
                          DataCell(Chip(
                            label: Text(u.roleLabel, style: const TextStyle(fontSize: 12)),
                            backgroundColor: _roleColor(u.role).withOpacity(0.1),
                            side: BorderSide.none,
                          )),
                          DataCell(Text(u.className ?? '-')),
                          DataCell(Text(u.studentNo ?? '-')),
                          DataCell(Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit, size: 18),
                                tooltip: '编辑',
                                onPressed: () => _showEditDialog(user: u),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                                tooltip: '删除',
                                onPressed: () => _confirmDelete(u),
                              ),
                            ],
                          )),
                        ])).toList(),
                      ),
                    ),
                  ),
                ] else ...[
                  // 非管理员：仅显示提示
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(Icons.info_outline, size: 48,
                              color: Theme.of(context).colorScheme.primary),
                          const SizedBox(height: 12),
                          const Text('如需修改账号信息，请联系管理员。',
                              style: TextStyle(fontSize: 15)),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  String _roleLabel(String role) {
    switch (role) {
      case 'admin': return '管理员';
      case 'teacher': return '教师';
      case 'student': return '学生';
      default: return role;
    }
  }

  Color _roleColor(String role) {
    switch (role) {
      case 'admin': return Colors.red;
      case 'teacher': return Colors.blue;
      case 'student': return Colors.green;
      default: return Colors.grey;
    }
  }
}
