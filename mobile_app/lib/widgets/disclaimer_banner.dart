import 'package:flutter/material.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';

class DisclaimerBanner extends StatelessWidget {
  final String? text;

  const DisclaimerBanner({super.key, this.text});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final displayText =
        s.tr ? s.defaultDisclaimer : (text ?? s.defaultDisclaimer);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: AppTheme.bentoGrad(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.borderColor(context),
          width: 1.1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.auto_awesome_outlined,
            size: 20,
            color: AppTheme.accentColor(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              displayText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.textPrimary(context).withValues(alpha: 0.86),
                    height: 1.38,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
