import 'package:flutter/material.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';

class FormulationInfographicsCard extends StatefulWidget {
  final Map<String, int> functionBreakdown;
  final Map<String, double> pathwayPeaks;

  const FormulationInfographicsCard({
    super.key,
    required this.functionBreakdown,
    required this.pathwayPeaks,
  });

  @override
  State<FormulationInfographicsCard> createState() =>
      _FormulationInfographicsCardState();
}

class _FormulationInfographicsCardState
    extends State<FormulationInfographicsCard> {
  bool _expanded = false;

  static const Map<String, Color> _bucketColors = {
    'Humectant': Color(0xFFE46F95),
    'Emollient': Color(0xFF7FA6E8),
    'UV Filter': Color(0xFFE69D4E),
    'Preservative': Color(0xFFD96B7F),
    'Fragrance': Color(0xFFA778C7),
    'Surfactant': Color(0xFF5D9CC4),
    'Antioxidant / Active': Color(0xFF4FB8A6),
    'Solvent': Color(0xFF7D93AE),
    'Other / Stabilizer': Color(0xFF8F8FA3),
  };

  @override
  Widget build(BuildContext context) {
    if (widget.functionBreakdown.isEmpty && widget.pathwayPeaks.isEmpty) {
      return const SizedBox.shrink();
    }
    final s = AppStrings.of(context);
    final entries = widget.functionBreakdown.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalFuncs = entries.fold<int>(0, (acc, e) => acc + e.value);

    final nrEntries = widget.pathwayPeaks.entries
        .where((e) => e.key.startsWith('NR-'))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final srEntries = widget.pathwayPeaks.entries
        .where((e) => e.key.startsWith('SR-'))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor(context), width: 1.1),
        boxShadow: AppTheme.cardShadow(context),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _expanded,
          onExpansionChanged: (v) => setState(() => _expanded = v),
          leading: Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: AppTheme.pillBg(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.donut_large_rounded,
              color: AppTheme.accentColor(context),
              size: 18,
            ),
          ),
          title: Text(
            s.formulationBreakdownTitle,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary(context),
                ),
          ),
          subtitle: totalFuncs > 0
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 8,
                      child: Row(
                        children: entries
                            .map(
                              (e) => Expanded(
                                flex: e.value,
                                child: Container(
                                  color: _bucketColors[e.key] ??
                                      AppTheme.accentColor(context),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                )
              : null,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (entries.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: entries.map((e) {
                        final color = _bucketColors[e.key] ??
                            AppTheme.accentColor(context);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: color.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${s.functionBucketLabel(e.key)} (${e.value})',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary(context),
                                    ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                  if (widget.pathwayPeaks.isNotEmpty) ...[
                    Divider(
                        height: 20, color: AppTheme.borderColor(context)),
                    Text(
                      s.pathwayOverviewTitle,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary(context),
                          ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _PathwayColumn(
                            title: s.tr ? 'Endokrin (NR)' : 'Endocrine (NR)',
                            items: nrEntries,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _PathwayColumn(
                            title: s.tr ? 'Hücresel Stres (SR)' : 'Stress (SR)',
                            items: srEntries,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PathwayColumn extends StatelessWidget {
  final String title;
  final List<MapEntry<String, double>> items;

  const _PathwayColumn({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppTheme.accentDeepColor(context),
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        ...items.map((e) {
          final pct = (e.value * 100).round();
          final col = e.value >= 0.70
              ? (dark ? const Color(0xFFF28B9C) : const Color(0xFFD13B52))
              : (e.value >= 0.45
                  ? (dark
                      ? const Color(0xFFF4B678)
                      : Colors.deepOrange.shade600)
                  : (dark ? const Color(0xFF66D1BE) : Colors.teal.shade600));
          return Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        e.key,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                    ),
                    Text(
                      '%$pct',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: col,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: e.value.clamp(0.03, 1.0),
                    minHeight: 4,
                    backgroundColor:
                        AppTheme.pillBg(context).withValues(alpha: 0.65),
                    valueColor: AlwaysStoppedAnimation<Color>(col),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
