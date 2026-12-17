import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/chat_repository.dart';
import '../models/chat.dart';
import '../services/debug_seed.dart';
import '../services/mock_ai_service.dart';

/// Holds the state of the open chat and talks to the mock AI and the database.
///
/// The screen only reads fields from here and calls methods; it never touches
/// the stream or the database itself.
class ChatController extends ChangeNotifier {
  ChatController({required this.repository, required this.ai});

  final ChatRepository repository;
  final MockAiService ai;

  int? _chatId;
  List<ChatMessage> _messages = [];
  bool _loading = false;

  StreamSubscription<String>? _subscription;
  String? _draft; // reply text received so far, null when not streaming

  /// Goes up on every new request and on Stop. Stream callbacks check it and
  /// do nothing if it changed, so a stopped reply can never update the screen.
  int _requestId = 0;

  int? get chatId => _chatId;
  List<ChatMessage> get messages => _messages;
  bool get isLoading => _loading;
  bool get isStreaming => _draft != null;

  /// Raw text of the reply that is streaming right now.
  String? get draft => _draft;

  // ---------------------------------------------------------------------------
  // Opening chats
  // ---------------------------------------------------------------------------

  Future<void> newChat() async {
    await stop(); // keep a half-finished reply in the old chat, like openChat does
    _chatId = null;
    _messages = [];
    notifyListeners();
  }

  Future<void> openChat(int chatId) async {
    await stop();
    _chatId = chatId;
    _loading = true;
    _messages = [];
    notifyListeners();

    _messages = await repository.loadMessages(chatId);
    _loading = false;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Sending, stopping, retrying
  // ---------------------------------------------------------------------------

  Future<void> send(String note) async {
    final text = note.trim();
    if (text.isEmpty || isStreaming) return;

    // Show the typing state right away, before the database writes finish.
    final token = ++_requestId;
    _draft = '';
    notifyListeners();

    _chatId ??= await repository.createChat(_titleFrom(text));
    final saved = await repository.addMessage(
      ChatMessage(chatId: _chatId!, role: MessageRole.user, text: text),
    );
    _messages = [..._messages, saved];
    notifyListeners();
    // Stop was pressed (or the chat changed) while we were saving.
    if (token != _requestId) return;
    _startReply();
  }

  /// Stops the reply midway and keeps the text that already arrived.
  Future<void> stop() async {
    if (!isStreaming) return;
    if (_subscription == null) {
      // Still saving the note; the request hasn't started, so nothing to keep.
      _cancelStream();
      notifyListeners();
      return;
    }
    final partial = _draft!;
    final chatId = _chatId!;
    _cancelStream();
    notifyListeners();
    await _saveReply(chatId, partial, MessageStatus.stopped);
  }

  /// Retries a failed reply: removes it and asks the model again.
  Future<void> retry(ChatMessage failed) async {
    if (isStreaming || failed.status != MessageStatus.failed) return;
    _messages = _messages.where((m) => m.id != failed.id).toList();
    final token = ++_requestId;
    _draft = '';
    notifyListeners();
    if (failed.id != null) await repository.deleteMessage(failed.id!);
    if (token != _requestId) return;
    _startReply();
  }

  void _startReply() {
    final requestId = ++_requestId;
    final chatId = _chatId!;
    _draft = '';
    notifyListeners();

    // The model sees every note the vet wrote in this chat, so follow-up
    // answers like "weight 12 kg" update the same case card.
    final notes = [for (final m in _messages) if (m.isUser) m.text];

    _subscription = ai.streamReply(notes).listen(
      (chunk) {
        if (requestId != _requestId) return;
        _draft = _draft! + chunk;
        notifyListeners();
      },
      onError: (Object error) {
        if (requestId != _requestId) return;
        final partial = _draft!;
        _cancelStream();
        _saveReply(chatId, partial, MessageStatus.failed);
      },
      onDone: () {
        if (requestId != _requestId) return;
        final full = _draft!;
        _cancelStream();
        _saveReply(chatId, full, MessageStatus.done);
      },
      cancelOnError: true,
    );
  }

  void _cancelStream() {
    _requestId++;
    _subscription?.cancel();
    _subscription = null;
    _draft = null;
  }

  Future<void> _saveReply(int chatId, String text, MessageStatus status) async {
    final saved = await repository.addMessage(
      ChatMessage(chatId: chatId, role: MessageRole.assistant, text: text, status: status),
    );
    // The vet may have switched chats while we were saving.
    if (_chatId == chatId) {
      _messages = [..._messages, saved];
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Debug tools
  // ---------------------------------------------------------------------------

  /// Makes the next reply succeed, fail or send broken JSON (for the demo).
  void forceNextOutcome(ReplyOutcome outcome) => ai.forceNextOutcome = outcome;

  /// Loads 1,000 old messages into the current chat (or a new one).
  Future<void> loadDebugMessages({int count = 1000}) async {
    await stop();
    _loading = true;
    notifyListeners();

    _chatId ??= await repository.createChat('Debug: $count old messages');
    // Put the seeded messages before the oldest message already in the chat.
    final oldest = _messages.isEmpty ? DateTime.now() : _messages.first.createdAt;
    final start = oldest.subtract(Duration(minutes: count + 1));
    await repository.addMessages(DebugSeed.messages(_chatId!, count: count, start: start));
    // Seeded messages are older, so they load before the existing ones.
    _messages = await repository.loadMessages(_chatId!);

    _loading = false;
    notifyListeners();
  }

  static String _titleFrom(String note) {
    final oneLine = note.replaceAll(RegExp(r'\s+'), ' ');
    return oneLine.length <= 48 ? oneLine : '${oneLine.substring(0, 48)}…';
  }

  @override
  void dispose() {
    _cancelStream();
    super.dispose();
  }
}
