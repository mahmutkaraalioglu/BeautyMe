import 'package:flutter/material.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../models/user_models.dart';

class CompareResultScreen extends StatelessWidget {
  final CompareResponse res;

  const CompareResultScreen({super.key, required this.res});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(gradient: AppTheme.appBarGrad(context)),
        ),
        title: Text(s.compareTitle),
        actions: const [LanguageToggleButton()],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: _CompareResultsCard(res: res),
      ),
    );
  }
}

class _CompareResultsCard extends StatelessWidget {
  final CompareResponse res;

  const _CompareResultsCard({required this.res});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final a = res.productA;
    final b = res.productB;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: AppTheme.summaryGrad(context),
            borderRadius: BorderRadius.circular(18),
            border:
                Border.all(color: AppTheme.borderColor(context), width: 1.2),
            boxShadow: AppTheme.cardShadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.emoji_events_rounded,
                      color: AppTheme.accentDeepColor(context), size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      res.recommendedPick == 'tie'
                          ? s.comparePickTie
                          : '${s.comparePickWinner}: ${res.recommendedPick == 'A' ? a.name : b.name}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppTheme.accentDeepColor(context),
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                res.localizedReason(s.tr),
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppTheme.textPrimary(context)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.cardBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.borderColor(context)),
            boxShadow: AppTheme.cardShadow(context),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(flex: 2, child: SizedBox()),
                  Expanded(
                    child: Text(
                      a.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: AppTheme.accentColor(context),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      b.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: Color(0xFF9684CC),
                      ),
                    ),
                  ),
                ],
              ),
              Divider(color: AppTheme.borderColor(context)),
              _MetricRow(
                label: s.compareMetricFit,
                valA: '%${a.compatibilityScore}',
                valB: '%${b.compatibilityScore}',
                highlightA: a.compatibilityScore > b.compatibilityScore,
                highlightB: b.compatibilityScore > a.compatibilityScore,
              ),
              _MetricRow(
                label: s.compareMetricAllergy,
                valA: '${a.allergyHitsCount + a.avoidHitsCount}',
                valB: '${b.allergyHitsCount + b.avoidHitsCount}',
                highlightA: (a.allergyHitsCount + a.avoidHitsCount) <
                    (b.allergyHitsCount + b.avoidHitsCount),
                highlightB: (b.allergyHitsCount + b.avoidHitsCount) <
                    (a.allergyHitsCount + a.avoidHitsCount),
              ),
              _MetricRow(
                label: s.compareMetricHighRisk,
                valA: '${a.highSignalCount}',
                valB: '${b.highSignalCount}',
                highlightA: a.highSignalCount < b.highSignalCount,
                highlightB: b.highSignalCount < a.highSignalCount,
              ),
              _MetricRow(
                label: s.compareMetricNrPeak,
                valA: '%${(a.nrPeakProbability * 100).round()}',
                valB: '%${(b.nrPeakProbability * 100).round()}',
                highlightA: a.nrPeakProbability < b.nrPeakProbability,
                highlightB: b.nrPeakProbability < a.nrPeakProbability,
              ),
              _MetricRow(
                label: s.compareMetricSrPeak,
                valA: '%${(a.srPeakProbability * 100).round()}',
                valB: '%${(b.srPeakProbability * 100).round()}',
                highlightA: a.srPeakProbability < b.srPeakProbability,
                highlightB: b.srPeakProbability < a.srPeakProbability,
              ),
              _MetricRow(
                label: s.compareMetricDomain,
                valA: '%${(a.inDomainRatio * 100).round()}',
                valB: '%${(b.inDomainRatio * 100).round()}',
                highlightA: a.inDomainRatio > b.inDomainRatio,
                highlightB: b.inDomainRatio > a.inDomainRatio,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _DiffListCard(
          title: '${s.compareShared} (${res.sharedIngredients.length})',
          items: res.sharedIngredients,
          chipColor: AppTheme.subtleBg(context),
        ),
        const SizedBox(height: 8),
        _DiffListCard(
          title: '${s.compareOnlyIn(a.name)} (${res.onlyAIngredients.length})',
          items: res.onlyAIngredients,
          chipColor: AppTheme.pillBg(context).withValues(alpha: 0.55),
        ),
        const SizedBox(height: 8),
        _DiffListCard(
          title: '${s.compareOnlyIn(b.name)} (${res.onlyBIngredients.length})',
          items: res.onlyBIngredients,
          chipColor: AppTheme.subtleBg(context),
        ),
      ],
    );
  }
}

class _MetricRow extends StatelessWidget {
  final String label;
  final String valA;
  final String valB;
  final bool highlightA;
  final bool highlightB;

  const _MetricRow({
    required this.label,
    required this.valA,
    required this.valB,
    required this.highlightA,
    required this.highlightB,
  });

  @override
  Widget build(BuildContext context) {
    final winColor = AppTheme.isDark(context)
        ? const Color(0xFF66D1BE)
        : Colors.teal.shade700;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: AppTheme.textPrimary(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              valA,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: highlightA ? winColor : AppTheme.textPrimary(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              valB,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: highlightB ? winColor : AppTheme.textPrimary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiffListCard extends StatelessWidget {
  final String title;
  final List<String> items;
  final Color chipColor;

  const _DiffListCard({
    required this.title,
    required this.items,
    required this.chipColor,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary(context),
                ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: items
                .map(
                  (e) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: chipColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderColor(context)),
                    ),
                    child: Text(e, style: const TextStyle(fontSize: 11.5)),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}
