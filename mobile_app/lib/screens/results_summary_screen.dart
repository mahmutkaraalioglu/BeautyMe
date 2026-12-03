import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_constants.dart';
import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../models/ingredient_result.dart';
import '../providers/analysis_provider.dart';
import '../widgets/disclaimer_banner.dart';
import '../widgets/domain_warning_card.dart';
import '../widgets/formulation_infographics.dart';
import '../widgets/personalized_summary_card.dart';
import '../widgets/shap_bar_chart.dart';

enum _SimpleFilter { all, attention, moderate, clean }

class ResultsSummaryScreen extends StatefulWidget {
  const ResultsSummaryScreen({super.key});

  @override
  State<ResultsSummaryScreen> createState() => _ResultsSummaryScreenState();
}

class _ResultsSummaryScreenState extends State<ResultsSummaryScreen> {
  _SimpleFilter _simpleFilter = _SimpleFilter.all;
  bool _showFormulationCharts = false;

  /// Tier classification for simple, jargon-free consumer view:
  /// 0 = Attention (personal alert or prob >= 0.45)
  /// 1 = Moderate (0.25 <= prob < 0.45)
  /// 2 = Low Risk / Clean (prob < 0.25 or unmapped without personal alerts)
  int _simpleTier(IngredientResult item) {
    if (item.hasPersonalAlerts) return 0;
    if (item.isAnalyzed) {
      final prob = item.topPrediction?.probability ?? 0.0;
      if (prob >= 0.45) return 0;
      if (prob >= 0.25) return 1;
    }
    return 2;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final provider = context.watch<AnalysisProvider>();
    final response = provider.response;
    if (response == null) {
      return Scaffold(
        appBar: AppBar(actions: const [LanguageToggleButton()]),
        body: Center(child: Text(s.noResults)),
      );
    }

    final summary = response.summary;
    final allIngredients = response.ingredients;
    final alertCount = allIngredients.where((e) => e.hasPersonalAlerts).length;

    final attentionCount =
        allIngredients.where((e) => _simpleTier(e) == 0).length;
    final moderateCount =
        allIngredients.where((e) => _simpleTier(e) == 1).length;
    final cleanCount = allIngredients.where((e) => _simpleTier(e) == 2).length;

    // Attention / higher-signal items always bubble to the top
    final sorted = List<IngredientResult>.from(allIngredients)
      ..sort((a, b) {
        final ta = _simpleTier(a);
        final tb = _simpleTier(b);
        if (ta != tb) return ta.compareTo(tb);
        final pa = a.topPrediction?.probability ?? -1.0;
        final pb = b.topPrediction?.probability ?? -1.0;
        return pb.compareTo(pa);
      });

    final visibleItems = sorted.where((item) {
      switch (_simpleFilter) {
        case _SimpleFilter.all:
          return true;
        case _SimpleFilter.attention:
          return _simpleTier(item) == 0;
        case _SimpleFilter.moderate:
          return _simpleTier(item) == 1;
        case _SimpleFilter.clean:
          return _simpleTier(item) == 2;
      }
    }).toList();

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: AppTheme.appBarGrad(context),
          ),
        ),
        title: Text(s.summaryTitle),
        actions: const [LanguageToggleButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // 1. Clean Personalized Verdict Card
          if (summary.personalized != null) ...[
            PersonalizedSummaryCard(
              personalized: summary.personalized!,
              scanId: summary.scanId,
              productName: [provider.activeBrands, provider.activeProductName]
                  .where((e) => e != null && e.trim().isNotEmpty)
                  .join(' - '),
              onFilterAlertsTap: alertCount > 0
                  ? () => setState(() => _simpleFilter = _SimpleFilter.attention)
                  : null,
            ),
            const SizedBox(height: 12),
          ],

          // 2. Three Simple Summary Pills (Tap to filter inline)
          Row(
            children: [
              Expanded(
                child: _SimpleTierPill(
                  label: s.simpleSummaryAttention,
                  count: attentionCount,
                  color: const Color(0xFFD13B52),
                  selected: _simpleFilter == _SimpleFilter.attention,
                  onTap: () => setState(() {
                    _simpleFilter = _simpleFilter == _SimpleFilter.attention
                        ? _SimpleFilter.all
                        : _SimpleFilter.attention;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SimpleTierPill(
                  label: s.simpleSummaryModerate,
                  count: moderateCount,
                  color: Colors.amber.shade800,
                  selected: _simpleFilter == _SimpleFilter.moderate,
                  onTap: () => setState(() {
                    _simpleFilter = _simpleFilter == _SimpleFilter.moderate
                        ? _SimpleFilter.all
                        : _SimpleFilter.moderate;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SimpleTierPill(
                  label: s.simpleSummaryClean,
                  count: cleanCount,
                  color: Colors.teal.shade600,
                  selected: _simpleFilter == _SimpleFilter.clean,
                  onTap: () => setState(() {
                    _simpleFilter = _simpleFilter == _SimpleFilter.clean
                        ? _SimpleFilter.all
                        : _SimpleFilter.clean;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 3. Ingredients Header
          Row(
            children: [
              Text(
                '${s.ingredientsListHeader} (${visibleItems.length})',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary(context),
                    ),
              ),
              const Spacer(),
              if (_simpleFilter != _SimpleFilter.all)
                TextButton(
                  onPressed: () =>
                      setState(() => _simpleFilter = _SimpleFilter.all),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(s.filterAll),
                )
              else
                Text(
                  s.tapIngredientForShapHint,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppTheme.textMuted(context),
                      ),
                ),
            ],
          ),
          const SizedBox(height: 6),

          // 4. Inline Expandable Ingredient List (No new pages — scrolls smoothly!)
          Container(
            decoration: BoxDecoration(
              color: AppTheme.cardBg(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppTheme.borderColor(context),
                width: 1.1,
              ),
              boxShadow: AppTheme.cardShadow(context),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Column(
                children: List.generate(visibleItems.length, (i) {
                  final item = visibleItems[i];
                  return Column(
                    children: [
                      _InlineExpandableIngredientTile(
                        key: ValueKey('${item.displayName}_$i'),
                        item: item,
                        tier: _simpleTier(item),
                      ),
                      if (i < visibleItems.length - 1)
                        Divider(
                          height: 1,
                          indent: 36,
                          color: AppTheme.borderColor(context)
                              .withValues(alpha: 0.65),
                        ),
                    ],
                  );
                }),
              ),
            ),
          ),

          const SizedBox(height: 14),

          // 5. Optional Inline Formulation & 12-Pathway Overview Toggle
          if (summary.functionBreakdown.isNotEmpty ||
              summary.pathwayPeaks.isNotEmpty) ...[
            InkWell(
              onTap: () => setState(
                  () => _showFormulationCharts = !_showFormulationCharts),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: _showFormulationCharts
                      ? AppTheme.pillBg(context)
                      : AppTheme.cardBg(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _showFormulationCharts
                        ? AppTheme.accentColor(context).withValues(alpha: 0.6)
                        : AppTheme.borderColor(context),
                    width: 1.1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.analytics_outlined,
                      size: 19,
                      color: AppTheme.accentColor(context),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _showFormulationCharts
                            ? s.hideFormulationChartsBtn
                            : s.showFormulationChartsBtn,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.accentDeepColor(context),
                            ),
                      ),
                    ),
                    Icon(
                      _showFormulationCharts
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: AppTheme.accentColor(context),
                    ),
                  ],
                ),
              ),
            ),
            if (_showFormulationCharts) ...[
              const SizedBox(height: 10),
              FormulationInfographicsCard(
                functionBreakdown: summary.functionBreakdown,
                pathwayPeaks: summary.pathwayPeaks,
              ),
            ],
          ],

          const SizedBox(height: 14),
          DisclaimerBanner(text: summary.disclaimer),
        ],
      ),
    );
  }
}

class _SimpleTierPill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _SimpleTierPill({
    required this.label,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.16)
              : AppTheme.cardBg(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.75)
                : AppTheme.borderColor(context),
            width: selected ? 1.5 : 1.0,
          ),
          boxShadow: AppTheme.cardShadow(context),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary(context),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineExpandableIngredientTile extends StatefulWidget {
  final IngredientResult item;
  final int tier;

  const _InlineExpandableIngredientTile({
    super.key,
    required this.item,
    required this.tier,
  });

  @override
  State<_InlineExpandableIngredientTile> createState() =>
      _InlineExpandableIngredientTileState();
}

class _InlineExpandableIngredientTileState
    extends State<_InlineExpandableIngredientTile> {
  bool _expanded = false;
  bool _showShap = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final item = widget.item;
    final reg = item.regulatoryInfo;
    final funcs = (reg?.functions ?? [])
        .map((f) => s.localizedCosingFunction(f))
        .toList();
    final euNote = reg != null ? s.localizedEuNote(reg.euCosingNote) : '';
    final top = item.topPrediction;
    final ad = item.applicabilityDomain;
    final smiles = item.canonicalSmiles;

    final Color dotColor;
    final String badgeLabel;
    if (widget.tier == 0) {
      dotColor = const Color(0xFFD13B52);
      badgeLabel = s.simpleRiskHigh;
    } else if (widget.tier == 1) {
      dotColor = Colors.amber.shade800;
      badgeLabel = s.simpleRiskModerate;
    } else if (item.isAnalyzed) {
      dotColor = Colors.teal.shade600;
      badgeLabel = s.simpleRiskLow;
    } else {
      dotColor = Colors.teal.shade500;
      badgeLabel = s.simpleRiskInfo;
    }

    final subtitleText = item.hasPersonalAlerts
        ? item.personalAlerts.first.localizedMessage(s.tr)
        : (funcs.isNotEmpty
            ? funcs.take(2).join(' • ')
            : (!item.isAnalyzed ? s.unmappedStatusLabel(item.status) : ''));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Compact Summary Row (tap to expand inline — no new page!)
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary(context),
                            ),
                      ),
                      if (subtitleText.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: item.hasPersonalAlerts
                                        ? const Color(0xFFC62845)
                                        : AppTheme.textMuted(context),
                                    fontWeight: item.hasPersonalAlerts
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    fontSize: 12,
                                  ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: dotColor.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: dotColor,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: AppTheme.textMuted(context),
                ),
              ],
            ),
          ),
        ),

        // Inline Expanded Details (scrolls smoothly on the same page!)
        if (_expanded)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            color: AppTheme.subtleBg(context).withValues(alpha: 0.55),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Personal Alerts
                if (item.personalAlerts.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  ...item.personalAlerts.map((a) {
                    final col = a.isCritical
                        ? const Color(0xFFC62845)
                        : Colors.deepOrange.shade700;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: col.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: col.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            a.isCritical
                                ? Icons.dangerous_outlined
                                : Icons.warning_amber_rounded,
                            size: 15,
                            color: col,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              a.localizedMessage(s.tr),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: col,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],

                // CosIng Functions
                if (funcs.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: funcs
                        .map(
                          (f) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.cardBg(context),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.borderColor(context),
                              ),
                            ),
                            child: Text(
                              f,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: AppTheme.accentDeepColor(context),
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],

                // Localized EU Regulation Note (for analyzed) OR Unmapped Scope Note (no double EN+TR lines!)
                if (!item.isAnalyzed) ...[
                  const SizedBox(height: 8),
                  Text(
                    s.unmappedReason(item.status, item.reason),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTheme.textMuted(context),
                        ),
                  ),
                ] else if (euNote.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    euNote,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTheme.textMuted(context),
                        ),
                  ),
                ],

                // Analyzed Signal Summary + Inline SHAP Button
                if (top != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${s.overallSignalLabel}: ${s.signalLevel(top.signalLevel)} (%${(top.probability * 100).toStringAsFixed(0)}) • ${s.targetDescription(top.target, top.targetDescription)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary(context),
                        ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() => _showShap = !_showShap),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: _showShap
                            ? AppTheme.pillBg(context)
                            : AppTheme.cardBg(context),
                        side: BorderSide(
                          color: AppTheme.accentColor(context)
                              .withValues(alpha: 0.5),
                        ),
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: Icon(
                        _showShap
                            ? Icons.visibility_off_outlined
                            : Icons.auto_graph_rounded,
                        size: 17,
                        color: AppTheme.accentColor(context),
                      ),
                      label: Text(
                        _showShap
                            ? s.hideShapDetailsBtn
                            : s.showShapDetailsBtn,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.accentDeepColor(context),
                        ),
                      ),
                    ),
                  ),
                ],

                // Inline SHAP Charts, 2D Molecule & Applicability Domain
                if (_showShap && item.predictions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  if (smiles != null && smiles.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      height: 135,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: Image.network(
                        '${ApiConstants.baseUrl}/molecule/image?smiles=${Uri.encodeQueryComponent(smiles)}',
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Center(
                          child: Icon(
                            Icons.science_outlined,
                            size: 32,
                            color: AppTheme.accentColor(context),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (item.casNumber != null)
                    Text(
                      'CAS: ${item.casNumber}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppTheme.textMuted(context),
                          ),
                    ),
                  if (ad != null) ...[
                    const SizedBox(height: 8),
                    DomainWarningCard(domain: ad),
                  ],
                  const SizedBox(height: 10),
                  ...item.predictions
                      .where((p) => p.shapContributions.isNotEmpty)
                      .take(3)
                      .map((pred) {
                    final sigColor = _signalColor(pred.probability);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.cardBg(context),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${pred.target} • ${s.targetDescription(pred.target, pred.targetDescription)}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.textPrimary(context),
                                      ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '%${(pred.probability * 100).toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                  color: sigColor,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ShapBarChart(
                            contributions: pred.shapContributions,
                            baseValue: pred.baseValue,
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Color _signalColor(double prob) {
    if (prob >= 0.70) return const Color(0xFFD13B52);
    if (prob >= 0.45) return Colors.deepOrange.shade600;
    if (prob >= 0.25) return Colors.amber.shade800;
    return Colors.teal.shade700;
  }
}
