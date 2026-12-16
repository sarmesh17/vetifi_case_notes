import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/mock_ai_service.dart';
import '../state/chat_controller.dart';
import 'history_screen.dart';
import 'widgets/message_bubble.dart';

enum _DebugAction { normal, networkError, brokenJson, loadThousand }

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();

  @override
  void dispose() {
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    context.read<ChatController>().send(text);
  }

  /// A "missing" chip was tapped: put its text in the input box so the vet
  /// only has to type the answer.
  void _fillInput(String text) {
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _inputFocus.requestFocus();
  }

  Future<void> _openHistory() async {
    final controller = context.read<ChatController>();
    final chatId = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => const HistoryScreen()),
    );
    if (chatId != null) await controller.openChat(chatId);
  }

  void _onDebug(_DebugAction action) {
    final controller = context.read<ChatController>();
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

    switch (action) {
      case _DebugAction.normal:
        controller.forceNextOutcome(ReplyOutcome.normal);
        say('Next reply will succeed');
      case _DebugAction.networkError:
        controller.forceNextOutcome(ReplyOutcome.networkError);
        say('Next reply will fail with a network error');
      case _DebugAction.brokenJson:
        controller.forceNextOutcome(ReplyOutcome.brokenJson);
        say('Next reply will have broken JSON');
      case _DebugAction.loadThousand:
        controller.loadDebugMessages().then((_) => say('Loaded 1,000 old messages'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ChatController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Case Notes'),
        actions: [
          IconButton(
            tooltip: 'History',
            icon: const Icon(Icons.history),
            onPressed: _openHistory,
          ),
          IconButton(
            tooltip: 'New chat',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: controller.newChat,
          ),
          PopupMenuButton<_DebugAction>(
            key: const Key('debugMenu'),
            tooltip: 'Debug',
            icon: const Icon(Icons.bug_report_outlined),
            onSelected: _onDebug,
            itemBuilder: (_) => const [
              PopupMenuItem(value: _DebugAction.normal, child: Text('Next reply: normal')),
              PopupMenuItem(value: _DebugAction.networkError, child: Text('Next reply: network error')),
              PopupMenuItem(value: _DebugAction.brokenJson, child: Text('Next reply: broken JSON')),
              PopupMenuDivider(),
              PopupMenuItem(value: _DebugAction.loadThousand, child: Text('Load 1,000 old messages')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _MessageList(onMissingTap: _fillInput)),
          _InputBar(
            controller: _input,
            focusNode: _inputFocus,
            isStreaming: controller.isStreaming,
            onSend: _send,
            onStop: controller.stop,
          ),
        ],
      ),
    );
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({required this.onMissingTap});

  final ValueChanged<String> onMissingTap;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ChatController>();
    final messages = controller.messages;
    final draft = controller.draft;

    if (controller.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (messages.isEmpty && draft == null) {
      return const _EmptyState();
    }

    final hasDraft = draft != null;
    final lastId = messages.isEmpty ? null : messages.last.id;

    // reverse: true keeps the newest message at the bottom without any
    // scroll-to-end code, and the builder only builds rows that are on
    // screen, which keeps 1,000+ messages smooth.
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: messages.length + (hasDraft ? 1 : 0),
      itemBuilder: (context, index) {
        if (hasDraft && index == 0) {
          return StreamingBubble(key: const ValueKey('draft'), text: draft);
        }
        final message = messages[messages.length - 1 - (index - (hasDraft ? 1 : 0))];
        return MessageBubble(
          key: ValueKey(message.id),
          message: message,
          canRetry: !controller.isStreaming && message.id == lastId,
          onRetry: () => controller.retry(message),
          onMissingTap: onMissingTap,
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.pets, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text('Type a quick case note', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'For example: dog 3 yrs vomiting since 2 days, not eating',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.focusNode,
    required this.isStreaming,
    required this.onSend,
    required this.onStop,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isStreaming;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const Key('noteInput'),
                controller: controller,
                focusNode: focusNode,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => isStreaming ? null : onSend(),
                decoration: InputDecoration(
                  hintText: 'Type a case note…',
                  filled: true,
                  fillColor: colors.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 6),
            isStreaming
                ? IconButton.filled(
                    key: const Key('stopButton'),
                    tooltip: 'Stop',
                    style: IconButton.styleFrom(backgroundColor: colors.error),
                    icon: const Icon(Icons.stop_rounded),
                    onPressed: onStop,
                  )
                : IconButton.filled(
                    key: const Key('sendButton'),
                    tooltip: 'Send',
                    icon: const Icon(Icons.send_rounded),
                    onPressed: onSend,
                  ),
          ],
        ),
      ),
    );
  }
}
