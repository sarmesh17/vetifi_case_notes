import 'package:flutter/material.dart';

import '../../models/case_card.dart';

/// Shows the case card JSON as a small card with chips.
/// Each "missing" item is a tappable question.
class CaseCardView extends StatelessWidget {
  const CaseCardView({super.key, required this.card, required this.onMissingTap});

  final CaseCard card;

  /// Called with the text to put in the input box, e.g. "Weight: ".
  final ValueChanged<String> onMissingTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final facts = <(IconData, String)>[
      if (card.species != null) (Icons.pets, card.species!),
      if (card.age != null) (Icons.cake_outlined, card.age!),
      if (card.duration != null) (Icons.schedule, card.duration!),
      if (card.weight != null) (Icons.monitor_weight_outlined, card.weight!),
      if (card.vaccination != null) (Icons.vaccines_outlined, card.vaccination!),
    ];

    return Container(
      key: const Key('caseCard'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.assignment_outlined, size: 18, color: colors.primary),
              const SizedBox(width: 6),
              Text('Case card', style: theme.textTheme.titleSmall),
            ],
          ),
          if (facts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (icon, label) in facts)
                  Chip(
                    avatar: Icon(icon, size: 16),
                    label: Text(label),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
          if (card.signs.isNotEmpty) ...[
            _SectionLabel('Signs'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final sign in card.signs)
                  Chip(
                    label: Text(sign),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: colors.secondaryContainer,
                    side: BorderSide.none,
                  ),
              ],
            ),
          ],
          if (card.missing.isNotEmpty) ...[
            _SectionLabel('Missing info · tap to answer'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in card.missing)
                  ActionChip(
                    key: Key('missing-$item'),
                    avatar: Icon(Icons.help_outline, size: 16, color: colors.tertiary),
                    label: Text(questionFor(item)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onMissingTap(answerPrefixFor(item)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// "vaccination status" -> "What is the vaccination status?"
  static String questionFor(String item) => 'What is the $item?';

  /// "vaccination status" -> "Vaccination status: "
  static String answerPrefixFor(String item) =>
      '${item[0].toUpperCase()}${item.substring(1)}: ';
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}
