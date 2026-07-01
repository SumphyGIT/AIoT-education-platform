class AiMessage {
  final String text;
  final bool isUser;
  final int? responseTimeMs;

  AiMessage({required this.text, this.isUser = false, this.responseTimeMs});
}
