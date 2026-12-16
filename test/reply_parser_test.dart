import 'package:flutter_test/flutter_test.dart';
import 'package:vetifi_case_notes/services/reply_parser.dart';

void main() {
  const text = 'Noted. Dog, 3 yrs, vomiting for 2 days.';

  group('ReplyParser.parse', () {
    test('good JSON gives a full case card', () {
      const raw = '$text\n\n```json\n'
          '{"species": "dog", "age": "3 yrs", "signs": ["vomiting", "not eating"], '
          '"duration": "2 days", "missing": ["weight", "vaccination status"]}\n'
          '```';

      final result = ReplyParser.parse(raw);

      expect(result.status, CardStatus.ok);
      expect(result.text, text);
      expect(result.card!.species, 'dog');
      expect(result.card!.age, '3 yrs');
      expect(result.card!.signs, ['vomiting', 'not eating']);
      expect(result.card!.duration, '2 days');
      expect(result.card!.missing, ['weight', 'vaccination status']);
    });

    test('broken JSON does not throw and keeps the plain text', () {
      // Trailing comma and single quotes: not valid JSON.
      const raw = "$text\n\n```json\n{'species': 'dog', 'signs': ['vomiting'],}\n```";

      final result = ReplyParser.parse(raw);

      expect(result.status, CardStatus.broken);
      expect(result.card, isNull);
      expect(result.text, text);
    });

    test('half finished JSON (cut off mid stream) is marked broken', () {
      const raw = '$text\n\n```json\n{"species": "dog", "age": "3 yrs", "signs": ["vom';

      final result = ReplyParser.parse(raw);

      expect(result.status, CardStatus.broken);
      expect(result.card, isNull);
      expect(result.text, text);
    });

    test('JSON with the wrong shape is marked broken', () {
      const raw = '$text\n```json\n{"species": "dog", "signs": "vomiting"}\n```';

      expect(ReplyParser.parse(raw).status, CardStatus.broken);
    });

    test('JSON without a fence is still found', () {
      const raw = '$text\n{"species": "cat", "missing": ["weight"]}';

      final result = ReplyParser.parse(raw);

      expect(result.status, CardStatus.ok);
      expect(result.text, text);
      expect(result.card!.species, 'cat');
      expect(result.card!.signs, isEmpty);
    });

    test('a reply with no JSON (stopped early) has no card and no error', () {
      final result = ReplyParser.parse('Noted. Dog, 3 y');

      expect(result.status, CardStatus.none);
      expect(result.text, 'Noted. Dog, 3 y');
    });
  });

  test('visibleText hides the JSON part while streaming', () {
    expect(ReplyParser.visibleText('$text\n\n```json\n{"spec'), text);
    expect(ReplyParser.visibleText('$text\n\n``'), text);
  });
}
