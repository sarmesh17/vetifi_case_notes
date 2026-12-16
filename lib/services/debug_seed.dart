import 'dart:convert';

import '../models/chat.dart';
import 'mock_ai_service.dart';

/// Builds fake old messages for the "load 1,000 messages" debug button.
class DebugSeed {
  static const _notes = [
    'dog 3 yrs vomiting since 2 days, not eating',
    'cat 5 yrs sneezing for 3 days',
    'goat 2 yrs limping since 1 week',
    'puppy 4 months diarrhoea since 2 days, dull',
    'cow 6 yrs off food for 2 days, bloating',
    'rabbit 1 yr itching for 5 days',
    'weight 12 kg, vaccinated',
    'horse 8 yrs coughing since 4 days',
  ];

  /// [count] messages alternating vet note / assistant reply, one minute
  /// apart, starting at [start]. Every tenth reply has a broken card so the
  /// list mixes both kinds of bubble.
  static List<ChatMessage> messages(int chatId, {required int count, required DateTime start}) {
    return List.generate(count, (i) {
      final note = _notes[(i ~/ 2) % _notes.length];
      final createdAt = start.add(Duration(minutes: i));
      if (i.isEven) {
        return ChatMessage(
          chatId: chatId,
          role: MessageRole.user,
          text: '#${i ~/ 2 + 1} $note',
          createdAt: createdAt,
        );
      }
      final facts = NoteFacts.fromText(note);
      final json = jsonEncode(facts.toCardJson());
      final broken = (i ~/ 2) % 10 == 9;
      return ChatMessage(
        chatId: chatId,
        role: MessageRole.assistant,
        text: 'Old reply #${i ~/ 2 + 1}. Placeholder text loaded for the scroll test.\n\n'
            '```json\n${broken ? json.substring(0, json.length ~/ 2) : json}\n```',
        createdAt: createdAt,
      );
    });
  }
}
