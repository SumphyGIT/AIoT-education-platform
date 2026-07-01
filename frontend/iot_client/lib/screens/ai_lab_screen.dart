import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ai_message.dart';
import '../providers/app_state.dart';
import '../services/api_service.dart';

class AiLabScreen extends StatefulWidget {
  const AiLabScreen({super.key});
  @override
  State<AiLabScreen> createState() => _AiLabScreenState();
}

class _AiLabScreenState extends State<AiLabScreen> {
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _keyController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _sending = false;
  bool _hasKey = false;
  String _maskedKey = '';
  bool _checkingKey = true;
  bool _binding = false;
  String? _bindError;
  String _sessionId = '';

  @override
  void initState() {
    super.initState();
    _checkKeyStatus();
  }

  Future<void> _checkKeyStatus() async {
    final result = await ApiService.getKeyStatus();
    if (mounted) {
      setState(() {
        _checkingKey = false;
        if (result['success'] == true && result['data'] != null) {
          _hasKey = result['data']['hasKey'] == true;
          _maskedKey = result['data']['maskedKey'] ?? '';
          if (_hasKey) _restoreMessages();
        }
      });
    }
  }

  Future<void> _restoreMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final json = prefs.getString('ai_lab_messages');
      if (json != null) {
        final list = jsonDecode(json) as List;
        final state = context.read<AppState>();
        for (var m in list) {
          state.addAiMessage(AiMessage(
            text: m['text'] ?? '',
            isUser: m['isUser'] ?? false,
            responseTimeMs: m['responseTimeMs'],
          ));
        }
      }
    } catch (_) {}
  }

  Future<void> _saveMessages() async {
    try {
      final msgs = context.read<AppState>().aiMessages;
      final recent = msgs.length > 50 ? msgs.sublist(msgs.length - 50) : msgs;
      final data = recent.map((m) => {
        'text': m.text,
        'isUser': m.isUser,
        'responseTimeMs': m.responseTimeMs,
      }).toList();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ai_lab_messages', jsonEncode(data));
    } catch (_) {}
  }

  Future<void> _bindKey() async {
    final key = _keyController.text.trim();
    if (key.isEmpty || !key.startsWith('sk-')) {
      setState(() => _bindError = '请输入有效的 DeepSeek API Key（以 sk- 开头）');
      return;
    }
    setState(() { _binding = true; _bindError = null; });
    final result = await ApiService.bindDeepSeekKey(key);
    if (mounted) {
      if (result['success'] == true) {
        setState(() { _hasKey = true; _binding = false; _bindError = null; });
      } else {
        setState(() {
          _binding = false;
          _bindError = result['message'] ?? result['error'] ?? '绑定失败';
        });
      }
    }
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    _controller.clear();
    setState(() => _sending = true);
    if (_sessionId.isEmpty) {
      _sessionId = DateTime.now().millisecondsSinceEpoch.toString();
    }
    context.read<AppState>().sendAiMessage(text, _sessionId).then((_) {
      if (mounted) setState(() => _sending = false);
      _saveMessages();
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _keyController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _showGuide() {
    final examples = [
      {'icon': '\ud83d\udcca', 'text': '查看所有设备状态'},
      {'icon': '\ud83c\udf21\ufe0f', 'text': '查询 dht11-001 过去 1 小时的温湿度'},
      {'icon': '\ud83d\udd2c', 'text': '运行城市环境监测实验，给我报告'},
      {'icon': '\ud83d\udca1', 'text': '光照低于 500 且有人时，打开 LED'},
      {'icon': '\ud83d\udcc4', 'text': '生成 dht11-001 最近 24 小时的数据报告'},
      {'icon': '\u2699\ufe0f', 'text': '设置 dht11-001 温度告警阈值为 35 度'},
    ];

    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('\ud83d\udca1 对话指南', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('点击示例自动填入输入框', style: TextStyle(fontSize: 12, color: Colors.grey[500])),
            const SizedBox(height: 12),
            ...examples.map((e) => ListTile(
              dense: true,
              leading: Text(e['icon']!, style: const TextStyle(fontSize: 20)),
              title: Text(e['text']!, style: const TextStyle(fontSize: 14)),
              onTap: () {
                _controller.text = e['text']!;
                Navigator.pop(ctx);
              },
            )),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingKey) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_hasKey) {
      return _buildKeyBinding();
    }

    return _buildChat();
  }

  Widget _buildKeyBinding() {
    return Scaffold(
      appBar: AppBar(title: const Text('AI 实验室')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.vpn_key_outlined, size: 64, color: Colors.orange[300]),
              const SizedBox(height: 16),
              const Text('绑定 DeepSeek API Key',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('使用 AI 实验室需要绑定你的 DeepSeek API Key。\n每个账号只能绑定一个 Key。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey[600])),
              const SizedBox(height: 24),
              TextField(
                controller: _keyController,
                obscureText: true,
                decoration: InputDecoration(
                  hintText: 'sk-xxxxxxxx',
                  labelText: 'DeepSeek API Key',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.key),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => _keyController.clear(),
                  ),
                ),
              ),
              if (_bindError != null) ...[
                const SizedBox(height: 8),
                Text(_bindError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton.icon(
                  onPressed: _binding ? null : _bindKey,
                  icon: _binding
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.link),
                  label: Text(_binding ? '绑定中...' : '绑定'),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => _checkKeyStatus(),
                child: const Text('已绑定？刷新状态', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChat() {
    final state = context.watch<AppState>();
    final messages = state.aiMessages;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 实验室'),
        actions: [
          if (messages.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: '清空对话',
              onPressed: () {
                state.clearAiMessages();
                SharedPreferences.getInstance().then((p) => p.remove('ai_lab_messages'));
              },
            ),
          PopupMenuButton(
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'guide',
                child: Row(children: [
                  Icon(Icons.lightbulb_outline, size: 18),
                  SizedBox(width: 8),
                  Text('对话指南'),
                ]),
              ),
              PopupMenuItem(
                enabled: false,
                height: 1,
                child: const Divider(height: 1),
              ),
              PopupMenuItem(
                enabled: false,
                child: Text('DeepSeek Key: $_maskedKey', style: const TextStyle(fontSize: 11)),
              ),
            ],
            onSelected: (v) {
              if (v == 'guide') _showGuide();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: messages.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.psychology, size: 64, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text('数据搬运工',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey[700])),
                        const SizedBox(height: 8),
                        Text('试试输入自然语言指令，例如：\n"查看过去1小时温度" 或 "运行环境监测实验"',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: Colors.grey[500])),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: messages.length,
                    itemBuilder: (_, i) => _MessageBubble(msg: messages[i]),
                  ),
          ),
          if (state.aiError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(state.aiError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4, offset: const Offset(0, -2))],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              enabled: !_sending,
              decoration: InputDecoration(
                hintText: _sending ? '正在思考...' : '输入自然语言指令...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                isDense: true,
              ),
              onSubmitted: (_) => _send(),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: _sending ? null : _send,
            customBorder: const CircleBorder(),
            child: Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _sending ? Colors.grey : Theme.of(context).colorScheme.primary,
              ),
              child: _sending
                  ? const Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Center(child: Text('\u27a4', style: TextStyle(color: Colors.white, fontSize: 16))),
            ),
          ),
        ],
      ),
    );
  }
}

/// Strip ```markdown ... ``` code block wrapping that DeepSeek may add
String _cleanMarkdown(String text) {
  String t = text.trim();
  final fence = RegExp(r'^```(?:markdown)?\s*\n?([\s\S]*?)\n?\s*```$');
  final match = fence.firstMatch(t);
  if (match != null) return match.group(1)!.trim();
  if (t.startsWith('```markdown')) t = t.substring(11);
  else if (t.startsWith('```')) t = t.substring(3);
  if (t.endsWith('```')) t = t.substring(0, t.length - 3);
  return t.trim();
}

class _MessageBubble extends StatelessWidget {
  final AiMessage msg;
  const _MessageBubble({required this.msg});

  @override
  Widget build(BuildContext context) {
    final isUser = msg.isUser;
    final displayText = isUser ? msg.text : _cleanMarkdown(msg.text);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isUser ? Theme.of(context).colorScheme.primary.withOpacity(0.1) : Colors.grey[100],
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
            bottomRight: isUser ? Radius.zero : const Radius.circular(16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(isUser ? '你' : 'AI', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                color: isUser ? Theme.of(context).colorScheme.primary : Colors.blueGrey)),
            const SizedBox(height: 4),
            isUser
                ? Text(displayText, style: const TextStyle(fontSize: 14))
                : MarkdownBody(
                    data: displayText,
                    selectable: true,
                    imageBuilder: (Uri url, String? title, String? alt) {
                      final uri = url.scheme.isEmpty
                          ? Uri.base.resolveUri(url)
                          : url;
                      return Image.network(
                        uri.toString(),
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.broken_image, size: 40),
                        loadingBuilder: (_, child, progress) => progress == null
                            ? child
                            : const SizedBox(
                                width: 40,
                                height: 40,
                                child: CircularProgressIndicator(strokeWidth: 2)),
                      );
                    },
                  ),
            if (msg.responseTimeMs != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${msg.responseTimeMs}ms', style: TextStyle(fontSize: 10, color: Colors.grey[400])),
              ),
          ],
        ),
      ),
    );
  }
}
