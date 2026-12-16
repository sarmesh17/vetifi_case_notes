import 'package:flutter/material.dart';

import '../../models/chat.dart';
import '../../services/reply_parser.dart';
import 'case_card_view.dart';

/// A saved message: the vet's note, or a finished/stopped/failed reply.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.canRetry,
    required this.onRetry,
    required this.onMissingTap,
  });

  final ChatMessage message;
  final bool canRetry;
  final VoidCallback onRetry;
  final ValueChanged<String> onMissingTap;

  @override
  Widget build(BuildContext context) {
    if (message.isUser) {
      return _Bubble(isUser: true, child: SelectableText(message.text));
    }

    final parsed = message.parsed;
    final hasText = parsed.text.isNotEmpty;

    return _Bubble(
      isUser: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasText) SelectableText(parsed.text),
          ...switch (message.status) {
            MessageStatus.failed => [
                _Note(
                  key: const Key('networkErrorNote'),
                  icon: Icons.wifi_off_rounded,
                  text: 'Network error. The reply did not finish.',
                  isError: true,
                ),
                if (canRetry)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: OutlinedButton.icon(
                      key: const Key('retryButton'),
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    ),
                  ),
              ],
            MessageStatus.stopped => [
                _Note(
                  key: const Key('stoppedNote'),
                  icon: Icons.stop_circle_outlined,
                  text: hasText ? 'Stopped' : 'Stopped before the reply started',
                ),
              ],
            MessageStatus.done => switch (parsed.status) {
                CardStatus.ok => [
                    const SizedBox(height: 10),
                    CaseCardView(card: parsed.card!, onMissingTap: onMissingTap),
                  ],
                CardStatus.broken || CardStatus.none => [
                    const _Note(
                      key: Key('brokenJsonNote'),
                      icon: Icons.info_outline_rounded,
                      text: "Couldn't read the case details from this reply.",
                    ),
                  ],
              },
          },
        ],
      ),
    );
  }
}

/// The reply that is arriving right now.
class StreamingBubble extends StatelessWidget {
  const StreamingBubble({super.key, required this.text});

  /// Raw text so far (may include the start of the JSON).
  final String text;

  @override
  Widget build(BuildContext context) {
    final visible = ReplyParser.visibleText(text);
    final writingCard = visible.length < text.trim().length;

    return _Bubble(
      isUser: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (visible.isEmpty)
            const _TypingDots()
          else
            Text(visible, key: const Key('streamingText')),
          if (writingCard)
            const _Note(icon: Icons.assignment_outlined, text: 'Preparing case card…'),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.isUser, required this.child});

  final bool isUser;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.82;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth > 560 ? 560 : maxWidth),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isUser ? colors.primaryContainer : colors.surfaceContainerLow,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 18),
          ),
          border: isUser ? null : Border.all(color: colors.outlineVariant),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: isUser ? colors.onPrimaryContainer : colors.onSurface, height: 1.35),
          child: child,
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.icon, required this.text, this.isError = false});

  final IconData icon;
  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = isError ? colors.error : colors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return SizedBox(
      height: 20,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (_, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = (_anim.value * 3 - i).clamp(0.0, 1.0);
            final opacity = 0.3 + 0.7 * (1 - (2 * t - 1).abs());
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Opacity(
                opacity: opacity,
                child: CircleAvatar(radius: 3.5, backgroundColor: color),
              ),
            );
          }),
        ),
      ),
    );
  }
}
