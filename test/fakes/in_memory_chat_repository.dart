import 'package:vetifi_case_notes/data/chat_repository.dart';
import 'package:vetifi_case_notes/models/chat.dart';
import 'package:vetifi_case_notes/services/reply_parser.dart';

/// Same behaviour as the SQLite repository, kept in plain lists.
class InMemoryChatRepository implements ChatRepository {
  final _chats = <int, (String title, DateTime updatedAt)>{};
  final _messages = <ChatMessage>[];
  int _nextChatId = 1;
  int _nextMessageId = 1;

  @override
  Future<int> createChat(String title) async {
    final id = _nextChatId++;
    _chats[id] = (title, DateTime.now());
    return id;
  }

  @override
  Future<void> deleteChat(int chatId) async {
    _chats.remove(chatId);
    _messages.removeWhere((m) => m.chatId == chatId);
  }

  @override
  Future<List<ChatSummary>> listChats({String query = ''}) async {
    final q = query.trim().toLowerCase();
    final result = <ChatSummary>[];
    for (final MapEntry(key: id, value: (title, updatedAt)) in _chats.entries) {
      final messages = _messages.where((m) => m.chatId == id).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      final matches = q.isEmpty ||
          title.toLowerCase().contains(q) ||
          messages.any((m) => m.text.toLowerCase().contains(q));
      if (!matches) continue;
      result.add(ChatSummary(
        id: id,
        title: title,
        updatedAt: updatedAt,
        messageCount: messages.length,
        lastMessage: messages.isEmpty ? null : ReplyParser.visibleText(messages.last.text),
      ));
    }
    result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }

  @override
  Future<List<ChatMessage>> loadMessages(int chatId) async =>
      _messages.where((m) => m.chatId == chatId).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Future<ChatMessage> addMessage(ChatMessage message) async {
    final saved = message.copyWith(id: _nextMessageId++);
    _messages.add(saved);
    _touch(message.chatId);
    return saved;
  }

  @override
  Future<void> addMessages(List<ChatMessage> messages) async {
    for (final m in messages) {
      _messages.add(m.copyWith(id: _nextMessageId++));
    }
    if (messages.isNotEmpty) _touch(messages.first.chatId);
  }

  @override
  Future<void> updateMessage(ChatMessage message) async {
    final i = _messages.indexWhere((m) => m.id == message.id);
    if (i != -1) _messages[i] = message;
  }

  @override
  Future<void> deleteMessage(int messageId) async =>
      _messages.removeWhere((m) => m.id == messageId);

  void _touch(int chatId) {
    final chat = _chats[chatId];
    if (chat != null) _chats[chatId] = (chat.$1, DateTime.now());
  }
}
