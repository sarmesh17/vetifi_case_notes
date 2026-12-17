import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:vetifi_case_notes/services/mock_ai_service.dart';
import 'package:vetifi_case_notes/services/reply_parser.dart';

MockAiService fastService({int seed = 1}) => MockAiService(
      random: Random(seed),
      minChunkDelay: Duration.zero,
      maxChunkDelay: Duration.zero,
      firstChunkDelay: Duration.zero,
    );

void main() {
  const note = 'dog 3 yrs vomiting since 2 days, not eating';

  test('normal reply streams in many chunks and ends with a valid card', () async {
    final service = fastService()..forceNextOutcome = ReplyOutcome.normal;

    final chunks = await service.streamReply([note]).toList();
    final parsed = ReplyParser.parse(chunks.join());

    expect(chunks.length, greaterThan(10));
    expect(parsed.status, CardStatus.ok);
    expect(parsed.card!.species, 'dog');
    expect(parsed.card!.age, '3 yrs');
    expect(parsed.card!.signs, ['vomiting', 'not eating']);
    expect(parsed.card!.duration, '2 days');
    expect(parsed.card!.missing, ['weight', 'vaccination status']);
  });

  test('broken outcome gives JSON the parser rejects', () async {
    for (var seed = 0; seed < 10; seed++) {
      final service = fastService(seed: seed)..forceNextOutcome = ReplyOutcome.brokenJson;
      final parsed = ReplyParser.parse((await service.streamReply([note]).toList()).join());
      expect(parsed.status, CardStatus.broken, reason: 'seed $seed');
      expect(parsed.text, isNotEmpty);
    }
  });

  test('network outcome throws NetworkException', () async {
    final service = fastService()..forceNextOutcome = ReplyOutcome.networkError;
    expect(service.streamReply([note]).toList(), throwsA(isA<NetworkException>()));
  });

  test('random outcomes are roughly 1 in 5 failures and 1 in 5 broken', () async {
    final service = fastService(seed: 42);
    var failed = 0, broken = 0;
    const runs = 300;
    for (var i = 0; i < runs; i++) {
      try {
        final parsed = ReplyParser.parse((await service.streamReply([note]).toList()).join());
        if (parsed.status == CardStatus.broken) broken++;
      } on NetworkException {
        failed++;
      }
    }
    expect(failed / runs, closeTo(0.2, 0.07));
    expect(broken / runs, closeTo(0.2, 0.07));
  });

  test('follow-up answers remove items from missing', () async {
    final service = fastService()..forceNextOutcome = ReplyOutcome.normal;
    final reply = await service.streamReply([note, 'weight: 12 kg', 'vaccinated']).toList();
    final card = ReplyParser.parse(reply.join()).card!;
    expect(card.weight, '12 kg');
    expect(card.vaccination, 'vaccinated');
    expect(card.missing, isEmpty);
  });

  test('answers typed after tapping a missing chip are understood', () {
    // Tapping a chip puts "Duration: " or "Vaccination status: " in the box.
    expect(NoteFacts.fromText('Duration: 2 days').duration, '2 days');
    expect(NoteFacts.fromText('Vaccination status: yes').vaccination, 'vaccinated');
    expect(NoteFacts.fromText('Vaccination status: no').vaccination, 'not vaccinated');
    expect(NoteFacts.fromText('Vaccination status: not done').vaccination, 'not vaccinated');
    expect(NoteFacts.fromText('Weight: 12 kg').weight, '12 kg');
    expect(NoteFacts.fromText('Age: 3 yrs').age, '3 yrs');
  });

  test('a note about a different species starts a new case', () {
    final facts = NoteFacts.fromConversation([note, 'weight 12 kg', 'cat 5 yrs sneezing for 3 days']);
    expect(facts.species, 'cat');
    expect(facts.age, '5 yrs');
    expect(facts.signs, ['sneezing']);
    expect(facts.duration, '3 days');
    expect(facts.weight, isNull);
  });
}
