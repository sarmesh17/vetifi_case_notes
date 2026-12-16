import '../services/reply_parser.dart';

enum MessageRole { user, assistant }

enum MessageStatus {
  /// Finished normally (or a user message).
  done,

  /// The vet pressed Stop; text is whatever arrived before that.
  stopped,

  /// The request failed with a network error; can be retried.
  failed,
}

class ChatMessage {
  ChatMessage({
    this.id,
    required this.chatId,
    required this.role,
    required this.text,
    this.status = MessageStatus.done,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final int? id;
  final int chatId;
  final MessageRole role;

  /// The raw text. For assistant messages this includes the JSON at the end.
  final String text;
  final MessageStatus status;
  final DateTime createdAt;

  bool get isUser => role == MessageRole.user;

  /// Parsed once and cached, so scrolling 1,000 messages doesn't re-parse
  /// JSON on every rebuild.
  late final ParsedReply parsed = ReplyParser.parse(text);

  ChatMessage copyWith({int? id, String? text, MessageStatus? status}) => ChatMessage(
        id: id ?? this.id,
        chatId: chatId,
        role: role,
        text: text ?? this.text,
        status: status ?? this.status,
        createdAt: createdAt,
      );

  Map<String, Object?> toRow() => {
        if (id != null) 'id': id,
        'chat_id': chatId,
        'role': role.name,
        'text': text,
        'status': status.name,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory ChatMessage.fromRow(Map<String, Object?> row) => ChatMessage(
        id: row['id'] as int,
        chatId: row['chat_id'] as int,
        role: MessageRole.values.byName(row['role'] as String),
        text: row['text'] as String,
        status: MessageStatus.values.byName(row['status'] as String),
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      );
}

/// One row in the history screen.
class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messageCount,
    this.lastMessage,
  });

  final int id;
  final String title;
  final DateTime updatedAt;
  final int messageCount;

  /// Text of the latest message, JSON removed.
  final String? lastMessage;
}
