import 'dart:convert';

import '../models/case_card.dart';

/// What we could read from the JSON at the end of a reply.
enum CardStatus {
  /// The reply had JSON and it parsed into a card.
  ok,

  /// The reply had JSON but it was broken, cut off or the wrong shape.
  broken,

  /// The reply had no JSON at all (for example it was stopped early).
  none,
}

class ParsedReply {
  const ParsedReply({required this.text, required this.status, this.card});

  /// The plain text part, without the JSON. Always safe to show.
  final String text;
  final CardStatus status;
  final CaseCard? card;
}

/// Splits a raw assistant reply into its text and its JSON case card.
///
/// The mock model (like a real one) sends the JSON at the end, usually inside
/// a ```json fence. Sometimes the fence is missing or the JSON is cut off,
/// so this never throws: the worst case is [CardStatus.broken].
class ReplyParser {
  static final _fence = RegExp(r'```(?:json)?', caseSensitive: false);
  static final _bareJsonStart = RegExp(r'(^|\n)\s*\{');

  /// Only the text part of a reply. Used while streaming so the raw JSON
  /// never flashes on screen.
  static String visibleText(String raw) {
    // A fence can arrive one backtick at a time, so hide a half-sent one too.
    return _split(raw).$1.replaceFirst(RegExp(r'`{1,2}$'), '').trimRight();
  }

  static ParsedReply parse(String raw) {
    final (text, jsonPart) = _split(raw);
    if (jsonPart == null || jsonPart.trim().isEmpty) {
      return ParsedReply(text: text, status: CardStatus.none);
    }

    try {
      final decoded = jsonDecode(jsonPart);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Case card should be a JSON object');
      }
      return ParsedReply(
        text: text,
        status: CardStatus.ok,
        card: CaseCard.fromJson(decoded),
      );
    } on FormatException {
      return ParsedReply(text: text, status: CardStatus.broken);
    }
  }

  /// Returns (text, json). json is null when the reply has no JSON part.
  static (String, String?) _split(String raw) {
    final fence = _fence.firstMatch(raw);
    if (fence != null) {
      final text = raw.substring(0, fence.start).trim();
      var json = raw.substring(fence.end);
      // Drop the closing fence if it arrived.
      final close = json.indexOf('```');
      if (close != -1) json = json.substring(0, close);
      return (text, json.trim());
    }

    final bare = _bareJsonStart.firstMatch(raw);
    if (bare != null) {
      final braceIndex = raw.indexOf('{', bare.start);
      return (raw.substring(0, braceIndex).trim(), raw.substring(braceIndex).trim());
    }

    return (raw.trim(), null);
  }
}
