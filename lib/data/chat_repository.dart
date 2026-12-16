import '../models/chat.dart';

/// Where chats are stored. The app uses [SqfliteChatRepository]; tests use an
/// in-memory version so they don't need a real database.
abstract class ChatRepository {
  /// All chats, newest first. When [query] is not empty, only chats whose
  /// title or any message contains it.
  Future<List<ChatSummary>> listChats({String query = ''});

  Future<int> createChat(String title);
  Future<void> deleteChat(int chatId);

  Future<List<ChatMessage>> loadMessages(int chatId);

  /// Saves a message and returns it with its database id.
  Future<ChatMessage> addMessage(ChatMessage message);

  /// Saves many messages in one go (used by the 1,000-message debug button).
  Future<void> addMessages(List<ChatMessage> messages);

  Future<void> updateMessage(ChatMessage message);
  Future<void> deleteMessage(int messageId);
}
