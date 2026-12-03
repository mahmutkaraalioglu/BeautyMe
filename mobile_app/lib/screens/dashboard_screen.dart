import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../providers/analysis_provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import 'auth_screen.dart';
import 'barcode_scanner_screen.dart';
import 'favorites_screen.dart';
import 'input_screen.dart';
import 'product_search_screen.dart';
import 'profile_history_screen.dart';
import 'results_summary_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final ApiService _apiService = ApiService();
  bool _busyBarcode = false;

  Future<void> _scanBarcodeDirect() async {
    final s = AppStrings.read(context);
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (!mounted || code == null || code.isEmpty) return;

    setState(() => _busyBarcode = true);
    try {
      final result = await _apiService.lookupBarcode(code);
      if (!mounted) return;

      if (result != null && result.found && result.ingredientsText.isNotEmpty) {
        final auth = context.read<AuthProvider>();
        final analysis = context.read<AnalysisProvider>();
        analysis.syncAuthToken(auth.token);

        final ok = await analysis.analyze(
          result.ingredientsText,
          productName: result.productName,
          brands: result.brands,
          barcode: result.barcode,
          profileOverride: auth.isLoggedIn ? null : auth.profile,
        );
        if (!mounted) return;
        if (ok) {
          if (auth.isLoggedIn) {
            auth.loadHistory();
          }
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ResultsSummaryScreen()),
          );
        } else if (analysis.errorMessage != null) {
          _showSnack(analysis.errorMessage!);
        }
      } else {
        _showSnack(s.barcodeNotFound(code));
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => InputScreen(initialBarcode: code),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack(s.ocrFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _busyBarcode = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(msg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final auth = context.watch<AuthProvider>();
    final analysis = context.watch<AnalysisProvider>();
    final prof = auth.profile;
    final favCount = auth.favoriteProducts.length;
    final histCount = auth.history.length;
    final busy = _busyBarcode || analysis.isLoading;

    return Scaffold(
      backgroundColor: AppTheme.canvasBg(context),
      body: SafeArea(
        child: Column(
          children: [
            if (busy)
              LinearProgressIndicator(
                minHeight: 3,
                color: AppTheme.accentColor(context),
                backgroundColor: AppTheme.pillBg(context),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top Hero Area (Powder Pink in Light Mode, Midnight Navy in Dark Mode)
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                      decoration: BoxDecoration(
                        gradient: AppTheme.heroGrad(context),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: AppTheme.cardBg(context)
                                      .withValues(alpha: 0.92),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: AppTheme.borderColor(context)),
                                ),
                                child: Icon(
                                  Icons.spa_rounded,
                                  color: AppTheme.accentColor(context),
                                  size: 19,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'CosmeticXAI',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.textPrimary(context),
                                      ),
                                    ),
                                    Text(
                                      auth.isLoggedIn
                                          ? '${auth.user!.displayName} • ${s.skinTypeLabel(prof.skinType)}'
                                          : s.appSubtitle,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textMuted(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const LanguageToggleButton(),
                            ],
                          ),
                          const SizedBox(height: 16),

                          Row(
                            children: [
                              Expanded(
                                child: _HeroTile(
                                  icon: Icons.qr_code_scanner_rounded,
                                  label: s.hubScanBarcode,
                                  onTap: busy ? null : _scanBarcodeDirect,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _HeroTile(
                                  icon: Icons.search_rounded,
                                  label: s.hubExplore,
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const ProductSearchScreen(),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          _WideActionPill(
                            icon: Icons.science_outlined,
                            label: s.hubAnalyzeWithoutBarcode,
                            badgeText: 'OCR • INCI',
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const InputScreen(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
                      child: Text(
                        s.hubForMe,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: AppTheme.textMuted(context),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: [
                          _HubMenuRow(
                            icon: Icons.account_circle_outlined,
                            title: auth.isLoggedIn
                                ? auth.user!.displayName
                                : s.hubAuthTitle,
                            subtitle: auth.isLoggedIn
                                ? '@${auth.user!.username}${auth.user!.email != null ? ' • ${auth.user!.email}' : ''}'
                                : s.hubAuthSubtitle,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => auth.isLoggedIn
                                      ? const ProfileAndHistoryScreen(
                                          initialSubTab: 0,
                                        )
                                      : const AuthScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          _HubMenuRow(
                            icon: Icons.favorite_border_rounded,
                            title: s.hubProfileCardTitle,
                            subtitle: prof.hasPersonalRules
                                ? '${s.skinTypeLabel(prof.skinType)} • ${prof.allergies.length} ${s.tr ? "Alerjen" : "Allergens"} • ${prof.avoidGroups.length + prof.skinConcerns.length} ${s.tr ? "Tercih" : "Rules"}'
                                : s.hubProfileCardSubtitle,
                            highlighted: true,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const ProfileAndHistoryScreen(
                                    initialSubTab: 0,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          _HubMenuRow(
                            icon: Icons.star_border_rounded,
                            title: s.hubFavoritesTitle,
                            subtitle: s.hubFavoritesSubtitle,
                            countBadge: favCount > 0 ? favCount : null,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const FavoritesScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          _HubMenuRow(
                            icon: Icons.history_rounded,
                            title: s.hubHistoryTitle,
                            subtitle: s.hubHistorySubtitle,
                            countBadge: histCount > 0 ? histCount : null,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const ProfileAndHistoryScreen(
                                    initialSubTab: 1,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          _HubMenuRow(
                            icon: Icons.settings_outlined,
                            title: s.hubSettingsTitle,
                            subtitle: s.hubSettingsSubtitle,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const SettingsScreen(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _HeroTile({
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.cardBg(context).withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          height: 132,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.borderColor(context), width: 1.2),
            boxShadow: AppTheme.cardShadow(context),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.subtleBg(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 32, color: AppTheme.accentColor(context)),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WideActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String badgeText;
  final VoidCallback onTap;

  const _WideActionPill({
    required this.icon,
    required this.label,
    required this.badgeText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.cardBg(context).withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.borderColor(context), width: 1.2),
            boxShadow: AppTheme.cardShadow(context),
          ),
          child: Row(
            children: [
              Icon(icon, size: 24, color: AppTheme.accentColor(context)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  gradient: AppTheme.buttonGrad(context),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HubMenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool highlighted;
  final int? countBadge;
  final VoidCallback onTap;

  const _HubMenuRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
    this.countBadge,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highlighted
          ? AppTheme.highlightCardBg(context)
          : AppTheme.cardBg(context),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: highlighted
                  ? AppTheme.accentColor(context)
                  : AppTheme.borderColor(context),
              width: highlighted ? 1.5 : 1.1,
            ),
            boxShadow: AppTheme.cardShadow(context),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: highlighted
                      ? AppTheme.pillBg(context)
                      : AppTheme.subtleBg(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: highlighted
                      ? AppTheme.accentDeepColor(context)
                      : AppTheme.accentColor(context),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: highlighted
                            ? AppTheme.accentDeepColor(context)
                            : AppTheme.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textMuted(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (countBadge != null) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.pillBg(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$countBadge',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.accentDeepColor(context),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppTheme.textMuted(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
