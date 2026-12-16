import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/chat.dart';
import '../services/reply_parser.dart';
import 'chat_repository.dart';

/// Stores chats in a SQLite file on the device, so they survive app restarts.
class SqfliteChatRepository implements ChatRepository {
  SqfliteChatRepository._(this._db);

  final Database _db;

  /// Opens (or creates) the database. Tests pass [path] =
  /// `inMemoryDatabasePath` to get a throwaway database.
  static Future<SqfliteChatRepository> open({String? path}) async {
    path ??= p.join(await getDatabasesPath(), 'case_notes.db');
    final db = await openDatabase(
      path,
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE chats (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )''');
        await db.execute('''
          CREATE TABLE messages (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            chat_id INTEGER NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
            role TEXT NOT NULL,
            text TEXT NOT NULL,
            status TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )''');
        await db.execute('CREATE INDEX idx_messages_chat ON messages(chat_id, created_at)');
      },
    );
    return SqfliteChatRepository._(db);
  }

  @override
  Future<List<ChatSummary>> listChats({String query = ''}) async {
    final q = query.trim();
    // Escape % and _ so a search for "50%" means the text "50%".
    final like = '%${q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';

    final rows = await _db.rawQuery('''
      SELECT c.id, c.title, c.updated_at,
        (SELECT COUNT(*) FROM messages m WHERE m.chat_id = c.id) AS message_count,
        (SELECT m.text FROM messages m WHERE m.chat_id = c.id
           ORDER BY m.created_at DESC, m.id DESC LIMIT 1) AS last_text
      FROM chats c
      WHERE ? = ''
         OR c.title LIKE ? ESCAPE '\\'
         OR EXISTS (SELECT 1 FROM messages m
                    WHERE m.chat_id = c.id AND m.text LIKE ? ESCAPE '\\')
      ORDER BY c.updated_at DESC, c.id DESC
    ''', [q, like, like]);

    return [
      for (final row in rows)
        ChatSummary(
          id: row['id'] as int,
          title: row['title'] as String,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
          messageCount: row['message_count'] as int,
          lastMessage: row['last_text'] == null
              ? null
              : ReplyParser.visibleText(row['last_text'] as String),
        ),
    ];
  }

  @override
  Future<int> createChat(String title) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _db.insert('chats', {'title': title, 'created_at': now, 'updated_at': now});
  }

  @override
  Future<void> deleteChat(int chatId) =>
      _db.delete('chats', where: 'id = ?', whereArgs: [chatId]);

  @override
  Future<List<ChatMessage>> loadMessages(int chatId) async {
    final rows = await _db.query(
      'messages',
      where: 'chat_id = ?',
      whereArgs: [chatId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(ChatMessage.fromRow).toList();
  }

  @override
  Future<ChatMessage> addMessage(ChatMessage message) async {
    final id = await _db.transaction((txn) async {
      final id = await txn.insert('messages', message.toRow());
      await _touchChat(txn, message.chatId);
      return id;
    });
    return message.copyWith(id: id);
  }

  @override
  Future<void> addMessages(List<ChatMessage> messages) async {
    if (messages.isEmpty) return;
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final m in messages) {
        batch.insert('messages', m.toRow());
      }
      await batch.commit(noResult: true);
      await _touchChat(txn, messages.first.chatId);
    });
  }

  @override
  Future<void> updateMessage(ChatMessage message) => _db.transaction((txn) async {
        await txn.update('messages', message.toRow(), where: 'id = ?', whereArgs: [message.id]);
        await _touchChat(txn, message.chatId);
      });

  @override
  Future<void> deleteMessage(int messageId) =>
      _db.delete('messages', where: 'id = ?', whereArgs: [messageId]);

  Future<void> close() => _db.close();

  Future<void> _touchChat(DatabaseExecutor db, int chatId) => db.update(
        'chats',
        {'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [chatId],
      );
}
