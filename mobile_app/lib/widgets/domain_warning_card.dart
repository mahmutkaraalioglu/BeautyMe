import 'package:flutter/material.dart';

import '../core/app_strings.dart';
import '../models/ingredient_result.dart';

class DomainWarningCard extends StatelessWidget {
  final ApplicabilityDomainInfo domain;

  const DomainWarningCard({super.key, required this.domain});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final Color accent;
    final IconData icon;

    if (!domain.inDomain) {
      accent = Colors.red.shade700;
      icon = Icons.warning_amber_rounded;
    } else if (domain.confidenceLevel == 'Moderate') {
      accent = Colors.amber.shade800;
      icon = Icons.verified_user_outlined;
    } else {
      accent = Colors.teal.shade700;
      icon = Icons.verified_user_rounded;
    }

    final warning = s.domainWarning(
      domain.inDomain,
      domain.confidenceLevel,
      domain.maxTanimotoSimilarity,
      domain.warningMessage,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.domainTitle(domain.inDomain, domain.confidenceLevel),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            s.tanimotoText(domain.maxTanimotoSimilarity),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
          ),
          if (warning != null) ...[
            const SizedBox(height: 6),
            Text(
              warning,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
