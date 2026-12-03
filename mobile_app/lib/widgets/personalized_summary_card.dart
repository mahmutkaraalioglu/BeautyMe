import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../models/analysis_response.dart';
import '../providers/auth_provider.dart';

class PersonalizedSummaryCard extends StatelessWidget {
  final PersonalizedSummary personalized;
  final int? scanId;
  final String? productName;
  final VoidCallback? onFilterAlertsTap;

  const PersonalizedSummaryCard({
    super.key,
    required this.personalized,
    this.scanId,
    this.productName,
    this.onFilterAlertsTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final auth = context.watch<AuthProvider>();
    final dark = AppTheme.isDark(context);
    final verdictColor = _verdictColor(personalized.verdictLevel, dark);
    final verdictBg = _verdictBg(personalized.verdictLevel, dark);

    final isSavedFav = scanId != null &&
        auth.history.any((h) => h.id == scanId && h.isFavorite);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.cardBg(context),
            verdictBg,
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: verdictColor.withValues(alpha: dark ? 0.35 : 0.45),
          width: 1.2,
        ),
        boxShadow: AppTheme.cardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 58,
                height: 58,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: (personalized.compatibilityScore / 100.0)
                          .clamp(0.04, 1.0),
                      strokeWidth: 6.5,
                      backgroundColor: verdictColor.withValues(alpha: 0.18),
                      valueColor: AlwaysStoppedAnimation<Color>(verdictColor),
                    ),
                    Center(
                      child: Text(
                        '%${personalized.compatibilityScore}',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: verdictColor,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _verdictIcon(personalized.verdictLevel),
                          size: 16,
                          color: verdictColor,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            s.verdictTitle(personalized.verdictLevel),
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: verdictColor,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${s.personalFitTitle} • ${s.skinTypeLabel(personalized.skinType)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.textMuted(context),
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    if (productName != null && productName!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        productName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: AppTheme.accentDeepColor(context),
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              if (scanId != null && auth.isLoggedIn)
                IconButton(
                  tooltip: s.favoritesOnlyFilter,
                  onPressed: () {
                    auth.toggleScanFavorite(scanId!, !isSavedFav);
                  },
                  icon: Icon(
                    isSavedFav
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: isSavedFav
                        ? const Color(0xFFE05A72)
                        : AppTheme.accentColor(context),
                  ),
                ),
            ],
          ),
          if (personalized.highlights.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...personalized.highlights.map(
              (h) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _highlightIcon(h.severity),
                      size: 15,
                      color: _highlightColor(context, h.severity, dark),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        h.localized(s.tr),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppTheme.textPrimary(context),
                              fontWeight: h.severity == 'critical'
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if ((personalized.allergyHitsCount +
                      personalized.avoidHitsCount +
                      personalized.skinConcernHitsCount) >
                  0 &&
              onFilterAlertsTap != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onFilterAlertsTap,
                icon: const Icon(Icons.filter_alt_outlined, size: 16),
                label: Text(s.filterAlerts),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: verdictColor,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _verdictColor(String verdict, bool dark) {
    switch (verdict) {
      case 'avoid':
        return dark ? const Color(0xFFF28B9C) : const Color(0xFFC62845);
      case 'caution':
        return dark ? const Color(0xFFF4B678) : Colors.deepOrange.shade700;
      default:
        return dark ? const Color(0xFF66D1BE) : Colors.teal.shade700;
    }
  }

  Color _verdictBg(String verdict, bool dark) {
    if (dark) {
      switch (verdict) {
        case 'avoid':
          return const Color(0xFF23182B);
        case 'caution':
          return const Color(0xFF23202A);
        default:
          return const Color(0xFF132635);
      }
    }
    switch (verdict) {
      case 'avoid':
        return const Color(0xFFFFEDF1);
      case 'caution':
        return const Color(0xFFFFF5EC);
      default:
        return const Color(0xFFEDF9F6);
    }
  }

  IconData _verdictIcon(String verdict) {
    switch (verdict) {
      case 'avoid':
        return Icons.dangerous_outlined;
      case 'caution':
        return Icons.warning_amber_rounded;
      default:
        return Icons.verified_rounded;
    }
  }

  IconData _highlightIcon(String sev) {
    switch (sev) {
      case 'critical':
        return Icons.error_outline_rounded;
      case 'warning':
        return Icons.warning_amber_rounded;
      case 'caution':
        return Icons.info_outline_rounded;
      case 'ok':
        return Icons.check_circle_outline_rounded;
      default:
        return Icons.tips_and_updates_outlined;
    }
  }

  Color _highlightColor(BuildContext context, String sev, bool dark) {
    switch (sev) {
      case 'critical':
        return dark ? const Color(0xFFF28B9C) : const Color(0xFFC62845);
      case 'warning':
        return dark ? const Color(0xFFF4B678) : Colors.deepOrange.shade700;
      case 'caution':
        return dark ? const Color(0xFFF2D078) : Colors.amber.shade800;
      case 'ok':
        return dark ? const Color(0xFF66D1BE) : Colors.teal.shade700;
      default:
        return AppTheme.accentColor(context);
    }
  }
}
