import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vetifi_case_notes/data/sqflite_chat_repository.dart';
import 'package:vetifi_case_notes/models/chat.dart';

void main() {
  late SqfliteChatRepository repo;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    repo = await SqfliteChatRepository.open(path: inMemoryDatabasePath);
  });

  // Closing an in-memory database throws it away, so each test starts empty.
  tearDown(() => repo.close());

  ChatMessage msg(int chatId, String text, [MessageRole role = MessageRole.user]) =>
      ChatMessage(chatId: chatId, role: role, text: text);

  test('saves and loads messages in order', () async {
    final chatId = await repo.createChat('dog vomiting');
    await repo.addMessage(msg(chatId, 'dog 3 yrs vomiting'));
    final reply = await repo.addMessage(
        msg(chatId, 'Noted.\n```json\n{"species":"dog"}\n```', MessageRole.assistant));
    await repo.updateMessage(reply.copyWith(status: MessageStatus.stopped));

    final loaded = await repo.loadMessages(chatId);
    expect(loaded.map((m) => m.role), [MessageRole.user, MessageRole.assistant]);
    expect(loaded.last.status, MessageStatus.stopped);
    expect(loaded.last.parsed.card!.species, 'dog');
  });

  test('search matches titles and message text, newest first', () async {
    final dog = await repo.createChat('dog vomiting');
    final cat = await repo.createChat('cat limping');
    await repo.addMessage(msg(cat, 'weight 4 kg'));

    expect((await repo.listChats()).map((c) => c.id), [cat, dog]);
    expect((await repo.listChats(query: 'DOG')).map((c) => c.id), [dog]);
    expect((await repo.listChats(query: '4 kg')).map((c) => c.id), [cat]);
    expect(await repo.listChats(query: 'horse'), isEmpty);
    expect(await repo.listChats(query: '%'), isEmpty);
  });

  test('history preview hides the JSON part', () async {
    final chatId = await repo.createChat('dog');
    await repo.addMessage(msg(chatId, 'Plain text.\n```json\n{"a":1}\n```', MessageRole.assistant));

    final summary = (await repo.listChats()).single;
    expect(summary.lastMessage, 'Plain text.');
    expect(summary.messageCount, 1);
  });

  test('bulk insert of 1,000 messages', () async {
    final chatId = await repo.createChat('long');
    await repo.addMessages([for (var i = 0; i < 1000; i++) msg(chatId, 'old $i')]);

    final loaded = await repo.loadMessages(chatId);
    expect(loaded, hasLength(1000));
    expect(loaded.first.text, 'old 0');
    expect(loaded.last.text, 'old 999');
  });

  test('deleting a chat removes its messages', () async {
    final chatId = await repo.createChat('x');
    await repo.addMessage(msg(chatId, 'hello'));
    await repo.deleteChat(chatId);
    expect(await repo.listChats(), isEmpty);
    expect(await repo.loadMessages(chatId), isEmpty);
  });

  test('chats survive closing and reopening the database (app restart)', () async {
    final dir = await Directory.systemTemp.createTemp('case_notes_test');
    final path = '${dir.path}/case_notes.db';
    try {
      final first = await SqfliteChatRepository.open(path: path);
      final chatId = await first.createChat('dog vomiting');
      await first.addMessage(msg(chatId, 'dog 3 yrs vomiting'));
      await first.close();

      final reopened = await SqfliteChatRepository.open(path: path);
      expect((await reopened.listChats()).single.title, 'dog vomiting');
      expect((await reopened.loadMessages(chatId)).single.text, 'dog 3 yrs vomiting');
      await reopened.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
