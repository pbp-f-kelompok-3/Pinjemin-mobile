import 'package:flutter/material.dart';

import '../main.dart';
import '../models/help_content.dart';

/// The privacy policy text: update date, intro and numbered sections. Shared
/// by the Privasi tab in Bantuan and the policy sheet in onboarding, so both
/// always show the same terms.
class PrivacyPolicy extends StatelessWidget {
  const PrivacyPolicy({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          policyUpdatedAt,
          style: theme.textTheme.bodySmall!.copyWith(color: colors.mutedText),
        ),
        const SizedBox(height: 12),
        Text(policyIntro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 24),
        for (var i = 0; i < policySections.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _PolicyCard(number: i + 1, section: policySections[i]),
        ],
      ],
    );
  }
}

class _PolicyCard extends StatelessWidget {
  const _PolicyCard({required this.number, required this.section});

  final int number;
  final PolicySection section;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$number. ${section.title}',
              style: theme.textTheme.titleMedium,
            ),
            if (section.intro != null) ...[
              const SizedBox(height: 8),
              Text(section.intro!, style: theme.textTheme.bodyMedium),
            ],
            for (final point in section.points)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                      child: Text('•', style: theme.textTheme.bodyMedium),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(point, style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
