import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_constants.dart';
import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../models/user_models.dart';
import '../providers/analysis_provider.dart';
import '../providers/auth_provider.dart';
import 'compare_screen.dart';
import 'product_search_screen.dart';
import 'results_summary_screen.dart';

class FavoritesScreen extends StatefulWidget {
  final ValueChanged<int>? onSwitchTab;
  final bool showAppBar;

  const FavoritesScreen({
    super.key,
    this.onSwitchTab,
    this.showAppBar = true,
  });

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  static const Map<String, String> _imageHeaders = {
    'User-Agent': 'CosmeticXAI/1.0 (Android; Capstone Project)',
  };

  final List<ProductCatalogItem> _compareQueue = [];

  bool _isInCompare(ProductCatalogItem item) =>
      _compareQueue.any((e) => e.barcode == item.barcode);

  void _toggleCompare(ProductCatalogItem item) {
    setState(() {
      final idx = _compareQueue.indexWhere((e) => e.barcode == item.barcode);
      if (idx != -1) {
        _compareQueue.removeAt(idx);
      } else {
        if (_compareQueue.length >= 2) {
          _compareQueue.removeAt(0);
        }
        _compareQueue.add(item);
      }
    });
  }

  Future<void> _compareSelectedNow() async {
    if (_compareQueue.length < 2) return;
    final auth = context.read<AuthProvider>();
    final analysis = context.read<AnalysisProvider>();
    analysis.syncAuthToken(auth.token);

    final ok = await analysis.runCompare(
      nameA: _compareQueue[0].displayTitle,
      textA: _compareQueue[0].ingredientsText,
      nameB: _compareQueue[1].displayTitle,
      textB: _compareQueue[1].ingredientsText,
      profileOverride: auth.isLoggedIn ? null : auth.profile,
    );
    if (!mounted) return;
    if (ok && analysis.compareResult != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CompareResultScreen(res: analysis.compareResult!),
        ),
      );
    } else if (analysis.compareError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(analysis.compareError!)),
      );
    }
  }

  Future<void> _analyzeProduct(ProductCatalogItem item) async {
    final analysis = context.read<AnalysisProvider>();
    final auth = context.read<AuthProvider>();
    analysis.syncAuthToken(auth.token);

    final ok = await analysis.analyze(
      item.ingredientsText,
      productName: item.productName,
      brands: item.brands,
      barcode: item.barcode,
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(analysis.errorMessage!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final auth = context.watch<AuthProvider>();
    final analysis = context.watch<AnalysisProvider>();
    final favs = auth.favoriteProducts;

    final body = Column(
      children: [
        if (analysis.isLoading || analysis.isComparing)
          LinearProgressIndicator(
            minHeight: 3,
            color: AppTheme.accentColor(context),
            backgroundColor: AppTheme.pillBg(context),
          ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: BoxDecoration(
            color: AppTheme.cardBg(context),
            border: Border(
              bottom: BorderSide(color: AppTheme.borderColor(context), width: 1.0),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.favorite_rounded,
                  color: Color(0xFFD13B52), size: 20),
              SizedBox(width: 8),
              Text(
                '${s.favoritesTitle} (${favs.length})',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary(context),
                    ),
              ),
            ],
          ),
        ),
        Expanded(
          child: favs.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AppTheme.pillBg(context),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.favorite_border_rounded,
                            size: 40,
                            color: AppTheme.accentColor(context),
                          ),
                        ),
                        SizedBox(height: 14),
                        Text(
                          s.favoritesEmptyTitle,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary(context),
                              ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          s.favoritesEmptyHint,
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: AppTheme.textMuted(context)),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () {
                            if (widget.onSwitchTab != null) {
                              widget.onSwitchTab!(1);
                            } else {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ProductSearchScreen(),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.storefront_rounded, size: 18),
                          label: Text(s.navCatalog),
                        ),
                      ],
                    ),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.67,
                  ),
                  itemCount: favs.length,
                  itemBuilder: (context, idx) {
                    final item = favs[idx];
                    final selected = _isInCompare(item);
                    final hasImg = item.imageUrl != null &&
                        item.imageUrl!.trim().isNotEmpty;

                    return Container(
                      decoration: BoxDecoration(
                        color: AppTheme.cardBg(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: selected
                              ? AppTheme.accentColor(context)
                              : AppTheme.borderColor(context),
                          width: selected ? 1.8 : 1.1,
                        ),
                        boxShadow: AppTheme.cardShadow(context),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(17),
                        child: InkWell(
                          onTap: analysis.isLoading
                              ? null
                              : () => _analyzeProduct(item),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                flex: 5,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Container(
                                      color: AppTheme.subtleBg(context),
                                      padding: const EdgeInsets.all(8),
                                      child: hasImg
                                          ? Image.network(
                                              ApiConstants
                                                  .resolveProductImageUrl(
                                                      item.imageUrl!),
                                              headers:
                                                  kIsWeb ? null : _imageHeaders,
                                              fit: BoxFit.contain,
                                              errorBuilder: (_, __, ___) =>
                                                  Center(
                                                child: Icon(Icons.spa_rounded,
                                                    size: 30,
                                                    color:
                                                        AppTheme.accentColor(context)),
                                              ),
                                            )
                                          : Center(
                                              child: Icon(Icons.spa_rounded,
                                                  size: 30,
                                                  color: AppTheme.accentColor(context)),
                                            ),
                                    ),
                                    Positioned(
                                      right: 7,
                                      top: 7,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Material(
                                            color: Colors.white
                                                .withValues(alpha: 0.94),
                                            shape: const CircleBorder(),
                                            elevation: 2,
                                            child: InkWell(
                                              customBorder:
                                                  const CircleBorder(),
                                              onTap: () {
                                                setState(() {
                                                  _compareQueue.removeWhere(
                                                      (e) =>
                                                          e.barcode ==
                                                          item.barcode);
                                                });
                                                auth.toggleFavoriteProduct(
                                                    item);
                                              },
                                              child: Tooltip(
                                                message:
                                                    s.favoriteTooltipRemove,
                                                child: const Padding(
                                                  padding: EdgeInsets.all(6),
                                                  child: Icon(
                                                    Icons.favorite_rounded,
                                                    size: 17,
                                                    color: Color(0xFFD13B52),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          SizedBox(width: 5),
                                          Material(
                                            color: selected
                                                ? AppTheme.accentColor(context)
                                                : Colors.white
                                                    .withValues(alpha: 0.94),
                                            shape: const CircleBorder(),
                                            elevation: 2,
                                            child: InkWell(
                                              customBorder:
                                                  const CircleBorder(),
                                              onTap: () => _toggleCompare(item),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(6),
                                                child: Icon(
                                                  selected
                                                      ? Icons.check_rounded
                                                      : Icons.add_rounded,
                                                  size: 17,
                                                  color: selected
                                                      ? Colors.white
                                                      : AppTheme.accentColor(context),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 4,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(9, 7, 9, 8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (item.brands != null &&
                                          item.brands!.trim().isNotEmpty)
                                        Text(
                                          item.brands!.trim().toUpperCase(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.accentColor(context),
                                          ),
                                        ),
                                      const SizedBox(height: 2),
                                      Expanded(
                                        child: Text(
                                          item.productName,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.textPrimary(context),
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: double.infinity,
                                        height: 30,
                                        child: FilledButton(
                                          onPressed: analysis.isLoading
                                              ? null
                                              : () => _analyzeProduct(item),
                                          style: FilledButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            backgroundColor: AppTheme.pillBg(context),
                                            foregroundColor: AppTheme.accentDeepColor(context),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            textStyle: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          child: Text(s.catalogAnalyzeAction),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (_compareQueue.isNotEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: AppTheme.cardBg(context),
              border: Border(
                top: BorderSide(color: AppTheme.borderColor(context), width: 1.2),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _compareQueue.length == 2
                        ? '${_compareQueue[0].productName} vs ${_compareQueue[1].productName}'
                        : '${_compareQueue[0].productName} • ${s.catalogComparePickSecond}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded,
                      size: 19, color: AppTheme.textMuted(context)),
                  onPressed: () => setState(() => _compareQueue.clear()),
                ),
                FilledButton.icon(
                  onPressed:
                      (_compareQueue.length == 2 && !analysis.isComparing)
                          ? _compareSelectedNow
                          : null,
                  icon: const Icon(Icons.compare_arrows_rounded, size: 17),
                  label: Text(s.navCompare),
                ),
              ],
            ),
          ),
      ],
    );

    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(gradient: AppTheme.appBarGrad(context)),
        ),
        title: Text(s.navFavorites),
        actions: const [LanguageToggleButton()],
      ),
      body: SafeArea(child: body),
    );
  }
}
