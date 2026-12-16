/// The structured summary the assistant sends at the end of every reply.
class CaseCard {
  const CaseCard({
    this.species,
    this.age,
    this.signs = const [],
    this.duration,
    this.weight,
    this.vaccination,
    this.missing = const [],
  });

  final String? species;
  final String? age;
  final List<String> signs;
  final String? duration;

  /// Optional extras, filled once the vet answers a "missing" question.
  final String? weight;
  final String? vaccination;
  final List<String> missing;

  /// Builds a card from decoded JSON.
  ///
  /// Throws [FormatException] when the shape is wrong (for example `signs`
  /// is a string instead of a list), so the caller can treat it like broken
  /// JSON instead of crashing later in the UI.
  factory CaseCard.fromJson(Map<String, dynamic> json) {
    return CaseCard(
      species: _optionalString(json, 'species'),
      age: _optionalString(json, 'age'),
      signs: _stringList(json, 'signs'),
      duration: _optionalString(json, 'duration'),
      weight: _optionalString(json, 'weight'),
      vaccination: _optionalString(json, 'vaccination'),
      missing: _stringList(json, 'missing'),
    );
  }

  static String? _optionalString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is String) return value.trim().isEmpty ? null : value.trim();
    if (value is num) return value.toString();
    throw FormatException('"$key" should be a string');
  }

  static List<String> _stringList(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return const [];
    if (value is! List) throw FormatException('"$key" should be a list');
    return [
      for (final item in value)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }
}
