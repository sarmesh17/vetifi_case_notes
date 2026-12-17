import 'dart:async';
import 'dart:convert';
import 'dart:math';

/// What the mock model will do for one request.
enum ReplyOutcome { normal, networkError, brokenJson }

class NetworkException implements Exception {
  const NetworkException([this.message = 'Network error. Please try again.']);
  final String message;

  @override
  String toString() => message;
}

/// A fake "AI" that behaves like a real streaming model:
/// it is slow, sends the reply in small chunks, fails about 1 in 5 times,
/// and about 1 in 5 times sends JSON that is broken or cut off.
///
/// All text is dummy text. There are no medicine names, doses or advice.
class MockAiService {
  MockAiService({
    Random? random,
    this.minChunkDelay = const Duration(milliseconds: 30),
    this.maxChunkDelay = const Duration(milliseconds: 150),
    this.firstChunkDelay = const Duration(milliseconds: 600),
  }) : _random = random ?? Random();

  final Random _random;
  final Duration minChunkDelay;
  final Duration maxChunkDelay;

  /// "Thinking" time before the first chunk, like a real model.
  final Duration firstChunkDelay;

  /// Debug override: when set, the next request uses this outcome
  /// instead of a random one. Handy for the demo and for tests.
  ReplyOutcome? forceNextOutcome;

  /// Streams a reply for [notes] (the vet's notes in this chat, oldest first).
  ///
  /// Cancelling the subscription stops the generator at its next step, so no
  /// more chunks are produced after Stop.
  Stream<String> streamReply(List<String> notes) async* {
    final outcome = forceNextOutcome ?? _rollOutcome();
    forceNextOutcome = null;

    final chunks = _toChunks(_buildReply(notes, outcome));

    // For a network error, fail somewhere in the first 60% of the reply
    // (sometimes before the first chunk, like a request that never connects).
    final failAt = outcome == ReplyOutcome.networkError
        ? _random.nextInt((chunks.length * 0.6).ceil() + 1)
        : -1;

    await Future<void>.delayed(firstChunkDelay);
    for (var i = 0; i < chunks.length; i++) {
      if (i == failAt) throw const NetworkException();
      yield chunks[i];
      await Future<void>.delayed(_nextDelay());
    }
  }

  ReplyOutcome _rollOutcome() {
    final roll = _random.nextDouble();
    if (roll < 0.2) return ReplyOutcome.networkError;
    if (roll < 0.4) return ReplyOutcome.brokenJson;
    return ReplyOutcome.normal;
  }

  Duration _nextDelay() {
    final min = minChunkDelay.inMilliseconds;
    final max = maxChunkDelay.inMilliseconds;
    return Duration(milliseconds: min + _random.nextInt(max - min + 1));
  }

  /// Splits text into pieces of 1 or 2 words (keeping the spaces and new
  /// lines), the way a model sends tokens.
  List<String> _toChunks(String text) {
    final words = RegExp(r'\S+\s*|\s+').allMatches(text).map((m) => m[0]!);
    final chunks = <String>[];
    var buffer = StringBuffer();
    var count = 0;
    var target = 1 + _random.nextInt(2);
    for (final word in words) {
      buffer.write(word);
      count++;
      if (count >= target) {
        chunks.add(buffer.toString());
        buffer = StringBuffer();
        count = 0;
        target = 1 + _random.nextInt(2);
      }
    }
    if (buffer.isNotEmpty) chunks.add(buffer.toString());
    return chunks;
  }

  // ---------------------------------------------------------------------------
  // Building the dummy reply
  // ---------------------------------------------------------------------------

  String _buildReply(List<String> notes, ReplyOutcome outcome) {
    final facts = NoteFacts.fromConversation(notes);
    final text = _replyText(facts);
    final json = jsonEncode(facts.toCardJson());

    if (outcome != ReplyOutcome.brokenJson) {
      return '$text\n\n```json\n$json\n```';
    }
    return '$text\n\n```json\n${_breakJson(json)}';
  }

  /// Two ways a real model messes up: it gets cut off, or it writes
  /// almost-JSON (single quotes, trailing comma).
  String _breakJson(String json) {
    if (_random.nextBool()) {
      final cut = (json.length * (0.35 + _random.nextDouble() * 0.4)).round();
      return json.substring(0, cut);
    }
    final sloppy = json.replaceAll('"', "'").replaceFirst(RegExp(r'\}$'), ',}');
    return '$sloppy\n```';
  }

  String _replyText(NoteFacts facts) {
    final openers = [
      'Got it, adding this to the case.',
      'Thanks, I have noted that.',
      'Okay, here is what I have so far.',
    ];
    final fillers = [
      'This is placeholder text from the mock assistant and is not medical advice.',
      'This reply is dummy text used to show streaming in the demo.',
      'Sample wording only, written to look like a model reply.',
    ];

    final summary = StringBuffer();
    final who = [
      if (facts.age != null) facts.age,
      facts.species ?? 'patient',
    ].join(' ');
    summary.write('Case so far: $who');
    if (facts.signs.isNotEmpty) summary.write(' with ${facts.signs.join(', ')}');
    if (facts.duration != null) summary.write(' for ${facts.duration}');
    summary.write('.');
    if (facts.weight != null) summary.write(' Weight noted as ${facts.weight}.');
    if (facts.vaccination != null) {
      summary.write(' Vaccination status noted as ${facts.vaccination}.');
    }

    final missing = facts.missing;
    final ask = missing.isEmpty
        ? 'I have everything I need for the case card.'
        : 'To complete the case card I still need: ${missing.join(', ')}. '
            'Tap a question below to add it.';

    return '${_pick(openers)} $summary\n\n${_pick(fillers)} $ask';
  }

  String _pick(List<String> options) => options[_random.nextInt(options.length)];
}

/// Facts pulled out of the vet's free-text notes with simple keyword rules.
class NoteFacts {
  NoteFacts({
    this.species,
    this.age,
    this.signs = const [],
    this.duration,
    this.weight,
    this.vaccination,
  });

  final String? species;
  final String? age;
  final List<String> signs;
  final String? duration;
  final String? weight;
  final String? vaccination;

  static const _species = {
    'dog': 'dog', 'puppy': 'dog', 'pup': 'dog',
    'cat': 'cat', 'kitten': 'cat',
    'cow': 'cow', 'calf': 'cow', 'buffalo': 'buffalo',
    'goat': 'goat', 'sheep': 'sheep', 'horse': 'horse',
    'rabbit': 'rabbit', 'parrot': 'parrot', 'bird': 'bird',
  };

  static const _signs = {
    'vomit': 'vomiting',
    'not eating': 'not eating',
    'off food': 'not eating',
    'diarr': 'diarrhoea',
    'loose stool': 'diarrhoea',
    'cough': 'coughing',
    'sneez': 'sneezing',
    'limp': 'limping',
    'itch': 'itching',
    'scratch': 'itching',
    'letharg': 'lethargy',
    'dull': 'lethargy',
    'fever': 'fever',
    'bloat': 'bloating',
    'not drinking': 'not drinking',
  };

  static final _durationRe = RegExp(
    r'(?:since|for|from|x|duration\s*:?)\s+(\d+|a|one|two|three)\s*(hours?|hrs?|days?|weeks?|wks?|months?)\b',
    caseSensitive: false,
  );
  static final _ageRe = RegExp(
    r'(\d+(?:\.\d+)?)\s*(years?|yrs?|yo|y/o|months?|mo|mos|weeks?|wks?)\b',
    caseSensitive: false,
  );
  static final _weightRe = RegExp(r'(\d+(?:\.\d+)?)\s*(kg|kgs|g)\b', caseSensitive: false);

  factory NoteFacts.fromText(String raw) {
    final text = raw.toLowerCase();

    String? species;
    for (final entry in _species.entries) {
      if (RegExp('\\b${entry.key}s?\\b').hasMatch(text)) {
        species = entry.value;
        break;
      }
    }

    final signs = <String>[];
    for (final entry in _signs.entries) {
      if (text.contains(entry.key) && !signs.contains(entry.value)) {
        signs.add(entry.value);
      }
    }

    final durationMatch = _durationRe.firstMatch(text);
    final duration = durationMatch == null
        ? null
        : '${durationMatch[1]} ${durationMatch[2]}';

    // Look for the age outside the duration phrase ("since 2 days" is not age).
    final ageText = durationMatch == null
        ? text
        : text.replaceRange(durationMatch.start, durationMatch.end, ' ');
    final ageMatch = _ageRe.firstMatch(ageText);
    final age = ageMatch == null ? null : '${ageMatch[1]} ${ageMatch[2]}';

    final weightMatch = _weightRe.firstMatch(text);

    String? vaccination;
    // "Vaccination status: no" comes from tapping the missing chip, so the
    // word "status" is allowed. The "not" check runs first so "not done" stays a no.
    if (RegExp(r'\b(not|un)\s*vaccinated|no vaccin|vaccin\w*(\s+status)?\s*[:-]?\s*(no|not done|pending)\b').hasMatch(text)) {
      vaccination = 'not vaccinated';
    } else if (text.contains('vaccinated') || RegExp(r'vaccin\w*(\s+status)?\s*[:-]?\s*(done|yes|up to date)').hasMatch(text)) {
      vaccination = 'vaccinated';
    }

    return NoteFacts(
      species: species,
      age: age,
      signs: signs,
      duration: duration,
      weight: weightMatch == null ? null : '${weightMatch[1]} ${weightMatch[2]}',
      vaccination: vaccination,
    );
  }

  /// Combines the notes of one chat into one case.
  ///
  /// Later notes fill in or replace earlier facts ("weight 12 kg" adds the
  /// weight). A note that names a different species starts a new case, so
  /// "cat 5 yrs sneezing" after a dog case is not mixed with the dog.
  factory NoteFacts.fromConversation(List<String> notes) {
    var current = NoteFacts();
    for (final note in notes) {
      final next = NoteFacts.fromText(note);
      final newPatient = next.species != null &&
          current.species != null &&
          next.species != current.species;
      current = newPatient ? next : current._mergedWith(next);
    }
    return current;
  }

  NoteFacts _mergedWith(NoteFacts later) => NoteFacts(
        species: later.species ?? species,
        age: later.age ?? age,
        signs: [...signs, ...later.signs.where((s) => !signs.contains(s))],
        duration: later.duration ?? duration,
        weight: later.weight ?? weight,
        vaccination: later.vaccination ?? vaccination,
      );

  List<String> get missing => [
        if (species == null) 'species',
        if (age == null) 'age',
        if (signs.isEmpty) 'signs',
        if (duration == null) 'duration',
        if (weight == null) 'weight',
        if (vaccination == null) 'vaccination status',
      ];

  Map<String, dynamic> toCardJson() => {
        'species': species,
        'age': age,
        'signs': signs,
        'duration': duration,
        if (weight != null) 'weight': weight,
        if (vaccination != null) 'vaccination': vaccination,
        'missing': missing,
      };
}
