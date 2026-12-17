import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:vetifi_case_notes/main.dart';
import 'package:vetifi_case_notes/models/chat.dart';
import 'package:vetifi_case_notes/services/mock_ai_service.dart';
import 'package:vetifi_case_notes/state/chat_controller.dart';
import 'package:vetifi_case_notes/ui/chat_screen.dart';
import 'package:vetifi_case_notes/ui/widgets/message_bubble.dart';

import 'fakes/in_memory_chat_repository.dart';

const note = 'dog 3 yrs vomiting since 2 days, not eating';

/// Fixed 50 ms between chunks so timing in tests is predictable.
MockAiService testService() => MockAiService(
      random: Random(7),
      minChunkDelay: const Duration(milliseconds: 50),
      maxChunkDelay: const Duration(milliseconds: 50),
      firstChunkDelay: const Duration(milliseconds: 100),
    );

Future<MockAiService> pumpApp(WidgetTester tester, {ReplyOutcome? outcome}) async {
  final ai = testService()..forceNextOutcome = outcome;
  await tester.pumpWidget(CaseNotesApp(repository: InMemoryChatRepository(), ai: ai));
  return ai;
}

Future<void> sendNote(WidgetTester tester, [String text = note]) async {
  await tester.enterText(find.byKey(const Key('noteInput')), text);
  await tester.tap(find.byKey(const Key('sendButton')));
  await tester.pump();
}

ChatController controllerOf(WidgetTester tester) =>
    Provider.of<ChatController>(tester.element(find.byType(ChatScreen)), listen: false);

String streamingText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('streamingText'))).data!;

void main() {
  testWidgets('Stop really stops the stream', (tester) async {
    await pumpApp(tester, outcome: ReplyOutcome.normal);
    await sendNote(tester);

    // Let a few chunks arrive.
    await tester.pump(const Duration(milliseconds: 100)); // thinking time
    await tester.pump(const Duration(milliseconds: 300));
    final before = streamingText(tester);
    expect(before, isNotEmpty);
    expect(find.byKey(const Key('stopButton')), findsOneWidget);

    await tester.tap(find.byKey(const Key('stopButton')));
    await tester.pump();

    // Count every update from the controller after Stop.
    final controller = controllerOf(tester);
    var updates = 0;
    controller.addListener(() => updates++);
    await tester.pump(const Duration(seconds: 10)); // far longer than the reply

    expect(updates, 0, reason: 'nothing should update after Stop');
    expect(controller.isStreaming, isFalse);
    expect(find.byKey(const Key('streamingText')), findsNothing);
    expect(find.byKey(const Key('stoppedNote')), findsOneWidget);
    expect(find.byKey(const Key('sendButton')), findsOneWidget);

    final saved = controller.messages.last;
    expect(saved.status, MessageStatus.stopped);
    expect(saved.parsed.text, before, reason: 'only the text that arrived before Stop is kept');
    expect(find.byKey(const Key('caseCard')), findsNothing);
  });

  testWidgets('a finished reply shows the case card and missing chips fill the input',
      (tester) async {
    await pumpApp(tester, outcome: ReplyOutcome.normal);
    await sendNote(tester);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(find.byKey(const Key('caseCard')), findsOneWidget);
    expect(find.text('vomiting'), findsOneWidget);
    expect(find.text('What is the weight?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('missing-weight')));
    await tester.pump();

    final input = tester.widget<TextField>(find.byKey(const Key('noteInput')));
    expect(input.controller!.text, 'Weight: ');
  });

  testWidgets('a network error shows Retry, and Retry works', (tester) async {
    final ai = await pumpApp(tester, outcome: ReplyOutcome.networkError);
    await sendNote(tester);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(find.byKey(const Key('networkErrorNote')), findsOneWidget);
    expect(find.byKey(const Key('retryButton')), findsOneWidget);

    ai.forceNextOutcome = ReplyOutcome.normal;
    await tester.tap(find.byKey(const Key('retryButton')));
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(find.byKey(const Key('networkErrorNote')), findsNothing);
    expect(find.byKey(const Key('caseCard')), findsOneWidget);
    // The failed reply was replaced, not kept next to the new one.
    expect(controllerOf(tester).messages.map((m) => m.role),
        [MessageRole.user, MessageRole.assistant]);
  });

  testWidgets('broken JSON shows the plain reply and a note, no crash', (tester) async {
    await pumpApp(tester, outcome: ReplyOutcome.brokenJson);
    await sendNote(tester);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('caseCard')), findsNothing);
    expect(find.byKey(const Key('brokenJsonNote')), findsOneWidget);
    expect(find.textContaining('Case so far: 3 yrs dog'), findsOneWidget);
  });

  testWidgets('New chat during a reply keeps the half reply in the old chat', (tester) async {
    await pumpApp(tester, outcome: ReplyOutcome.normal);
    await sendNote(tester);
    await tester.pump(const Duration(milliseconds: 100)); // thinking time
    await tester.pump(const Duration(milliseconds: 300));
    final before = streamingText(tester);
    final controller = controllerOf(tester);
    final oldChatId = controller.chatId!;

    await tester.tap(find.byTooltip('New chat'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));

    expect(controller.chatId, isNull);
    expect(controller.messages, isEmpty);
    expect(controller.isStreaming, isFalse);

    await controller.openChat(oldChatId);
    await tester.pump();
    expect(controller.messages.map((m) => m.status), [MessageStatus.done, MessageStatus.stopped]);
    expect(controller.messages.last.parsed.text, before);
  });

  testWidgets('1,000 debug messages load and scroll to the oldest one', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('debugMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load 1,000 old messages'));
    await tester.pumpAndSettle();

    expect(controllerOf(tester).messages, hasLength(1000));
    // Only the rows on screen are built, not all 1,000.
    expect(find.byType(MessageBubble).evaluate().length, lessThan(30));
    expect(find.textContaining('#500 '), findsOneWidget); // newest, at the bottom

    await tester.scrollUntilVisible(
      find.textContaining('#1 dog'),
      5000,
      maxScrolls: 200,
      scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
    );
    expect(find.textContaining('#1 dog'), findsOneWidget);
  });
}
