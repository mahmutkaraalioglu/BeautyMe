import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../models/prediction_item.dart';

class ShapBarChart extends StatelessWidget {
  final List<ShapContribution> contributions;
  final double? baseValue;

  const ShapBarChart({
    super.key,
    required this.contributions,
    this.baseValue,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final dark = AppTheme.isDark(context);
    if (contributions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          s.noShapNote,
          style: const TextStyle(fontStyle: FontStyle.italic),
        ),
      );
    }

    final maxAbs = contributions
        .map((c) => c.shapValue.abs())
        .fold<double>(0.05, math.max);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.subtleBg(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (baseValue != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                s.shapBaseline(baseValue!),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted(context),
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ),
          ...contributions
              .map((item) => _ShapBarRow(item: item, maxAbs: maxAbs, s: s)),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.shapDecreases,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: dark
                          ? const Color(0xFF66D1BE)
                          : Colors.teal.shade700,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              Text(
                s.shapIncreases,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: dark
                          ? const Color(0xFFF28B9C)
                          : const Color(0xFFC84B6B),
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShapBarRow extends StatelessWidget {
  final ShapContribution item;
  final double maxAbs;
  final AppStrings s;

  const _ShapBarRow({
    required this.item,
    required this.maxAbs,
    required this.s,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final isPositive = item.shapValue >= 0;
    final barColor = isPositive
        ? (dark ? const Color(0xFFF28B9C) : const Color(0xFFD14D72))
        : (dark ? const Color(0xFF66D1BE) : Colors.teal.shade600);
    final barGradient = isPositive
        ? const LinearGradient(
            colors: [Color(0xFFE882A0), Color(0xFFC8466B)],
          )
        : LinearGradient(
            colors: [Colors.teal.shade600, Colors.teal.shade300],
          );
    final fraction = (item.shapValue.abs() / maxAbs).clamp(0.05, 1.0);
    final sign = isPositive ? '+' : '';
    final label = s.featureLabel(item.feature, item.featureLabel);

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$label (${_formatFeatureValue(item.value)})',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary(context),
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$sign${item.shapValue.toStringAsFixed(4)}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: barColor,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          LayoutBuilder(
            builder: (context, constraints) {
              final halfWidth = constraints.maxWidth / 2;
              final barWidth = halfWidth * fraction;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 11,
                    decoration: BoxDecoration(
                      color: AppTheme.pillBg(context).withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  Positioned(
                    left: isPositive ? halfWidth : halfWidth - barWidth,
                    child: Container(
                      width: barWidth,
                      height: 11,
                      decoration: BoxDecoration(
                        gradient: barGradient,
                        borderRadius: BorderRadius.horizontal(
                          left: isPositive
                              ? Radius.zero
                              : const Radius.circular(8),
                          right: isPositive
                              ? const Radius.circular(8)
                              : Radius.zero,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 1.5,
                    height: 15,
                    color: AppTheme.accentColor(context).withValues(alpha: 0.5),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _formatFeatureValue(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-4) {
      return v.toInt().toString();
    }
    return v.toStringAsFixed(2);
  }
}
