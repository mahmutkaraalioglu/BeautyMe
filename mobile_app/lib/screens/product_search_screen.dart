import 'dart:async';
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
import 'results_summary_screen.dart';

class ProductSearchScreen extends StatefulWidget {
  final ValueChanged<int>? onSwitchTab;
  final bool showAppBar;

  const ProductSearchScreen({
    super.key,
    this.onSwitchTab,
    this.showAppBar = true,
  });

  @override
  State<ProductSearchScreen> createState() => _ProductSearchScreenState();
}

class _ProductSearchScreenState extends State<ProductSearchScreen> {
  static const Map<String, String> _imageHeaders = {
    'User-Agent': 'CosmeticXAI/1.0 (Android; Capstone Project)',
  };

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  Timer? _debounce;

  List<ProductCatalogItem> _items = [];
  Map<String, int> _categoryCounts = {};
  String _selectedCategory = 'all';
  int _totalMatches = 0;
  bool _loading = false;
  bool _loadingMore = false;
  bool _initialLoaded = false;

  // Compact '+' comparison tray (holds up to 2 products)
  final List<ProductCatalogItem> _compareQueue = [];

  static const int _pageSize = 40;
  static const List<String> _categoryOrder = [
    'all',
    'sunscreen',
    'skincare',
    'cleanser',
    'haircare',
    'makeup',
    'body',
    'deodorant',
  ];

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_initialLoaded) {
        _initialLoaded = true;
        _loadCategories();
        _runSearch('', reset: true);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loading || _loadingMore) return;
    if (_items.length >= _totalMatches) return;
    if (_scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 380) {
      _runSearch(_searchCtrl.text, reset: false);
    }
  }

  Future<void> _loadCategories() async {
    final api = context.read<AuthProvider>().apiService;
    final counts = await api.fetchProductCategories(withImagesOnly: true);
    if (!mounted) return;
    setState(() => _categoryCounts = counts);
  }

  Future<void> _runSearch(String q, {required bool reset}) async {
    if (!mounted) return;
    if (reset) {
      setState(() {
        _loading = true;
        _items = [];
      });
    } else {
      setState(() => _loadingMore = true);
    }

    final api = context.read<AuthProvider>().apiService;
    final page = await api.searchProductsPage(
      q,
      limit: _pageSize,
      offset: reset ? 0 : _items.length,
      withImagesOnly: true,
      categoryGroup: _selectedCategory,
    );
    if (!mounted) return;

    setState(() {
      if (reset) {
        _items = page.items;
      } else {
        _items = [..._items, ...page.items];
      }
      _totalMatches = page.totalMatches;
      _loading = false;
      _loadingMore = false;
    });
  }

  void _onChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _runSearch(val, reset: true),
    );
  }

  bool _isInCompareQueue(ProductCatalogItem item) {
    return _compareQueue.any((e) => e.barcode == item.barcode);
  }

  void _toggleCompareItem(ProductCatalogItem item) {
    final analysis = context.read<AnalysisProvider>();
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

    if (_compareQueue.isNotEmpty) {
      analysis.setCompareSlotA(
        _compareQueue[0].displayTitle,
        _compareQueue[0].ingredientsText,
      );
    }
    if (_compareQueue.length == 2) {
      analysis.setCompareSlotB(
        _compareQueue[1].displayTitle,
        _compareQueue[1].ingredientsText,
      );
    }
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
    analysis.queueEditorLoad(
      item.ingredientsText,
      productName: item.productName,
      brands: item.brands,
      barcode: item.barcode,
    );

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

    final body = Column(
      children: [
        if (analysis.isLoading || analysis.isComparing)
          LinearProgressIndicator(
            minHeight: 3,
            color: AppTheme.accentColor(context),
            backgroundColor: AppTheme.pillBg(context),
          ),

        // Search Bar + Categorized Storefront Chips
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: AppTheme.cardBg(context),
            border: Border(
              bottom: BorderSide(color: AppTheme.borderColor(context), width: 1.0),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _searchCtrl,
                onChanged: _onChanged,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: s.catalogHint,
                  prefixIcon: Icon(Icons.search_rounded,
                      color: AppTheme.accentColor(context), size: 20),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            _runSearch('', reset: true);
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 8),
              // Category Classification Bar
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _categoryOrder.map((cat) {
                    final selected = _selectedCategory == cat;
                    final cnt = _categoryCounts[cat];
                    final label = cnt != null
                        ? '${s.categoryLabel(cat)} ($cnt)'
                        : s.categoryLabel(cat);
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        selected: selected,
                        selectedColor: AppTheme.pillBg(context),
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? AppTheme.accentDeepColor(context)
                                : AppTheme.textPrimary(context),
                          ),
                        ),
                        onSelected: (_) {
                          if (_selectedCategory == cat) return;
                          setState(() => _selectedCategory = cat);
                          _runSearch(_searchCtrl.text, reset: true);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              if (_totalMatches > 0) ...[
                SizedBox(height: 4),
                Text(
                  '${_items.length} / ${s.catalogTotalProducts(_totalMatches)}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppTheme.textMuted(context),
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ],
          ),
        ),

        // Visual 2-Column Cosmetics Photo Gallery
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.inventory_2_outlined,
                                size: 42, color: AppTheme.accentColor(context)),
                            SizedBox(height: 8),
                            Text(
                              s.catalogEmpty,
                              textAlign: TextAlign.center,
                              style:
                                  TextStyle(color: AppTheme.textMuted(context)),
                            ),
                          ],
                        ),
                      ),
                    )
                  : CustomScrollView(
                      controller: _scrollCtrl,
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                          sliver: SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 0.67,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final item = _items[index];
                                final selected = _isInCompareQueue(item);
                                final isFav =
                                    auth.isProductFavorite(item.barcode);
                                return _ProductPhotoCard(
                                  item: item,
                                  imageHeaders: _imageHeaders,
                                  isSelectedForCompare: selected,
                                  isFavorite: isFav,
                                  busy: analysis.isLoading,
                                  onAnalyze: () => _analyzeProduct(item),
                                  onToggleCompare: () =>
                                      _toggleCompareItem(item),
                                  onToggleFavorite: () =>
                                      auth.toggleFavoriteProduct(item),
                                );
                              },
                              childCount: _items.length,
                            ),
                          ),
                        ),
                        if (_items.length < _totalMatches)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                              child: _loadingMore
                                  ? const Center(
                                      child: Padding(
                                        padding: EdgeInsets.all(10),
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2.2),
                                      ),
                                    )
                                  : OutlinedButton(
                                      onPressed: () => _runSearch(
                                          _searchCtrl.text,
                                          reset: false),
                                      child: Text(
                                        '${s.catalogLoadMore} (${_items.length}/$_totalMatches)',
                                      ),
                                    ),
                            ),
                          ),
                      ],
                    ),
        ),

        // Sleek Floating Compare Dock (appears automatically when '+' is tapped)
        if (_compareQueue.isNotEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: AppTheme.cardBg(context),
              border: Border(
                top: BorderSide(color: AppTheme.borderColor(context), width: 1.2),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.accentColor(context).withValues(alpha: 0.14),
                  blurRadius: 14,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${_compareQueue.length}/2 • ${_compareQueue[0].productName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _compareQueue.length == 2
                            ? 'vs ${_compareQueue[1].productName}'
                            : s.catalogComparePickSecond,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _compareQueue.length == 2
                              ? AppTheme.accentDeepColor(context)
                              : AppTheme.textMuted(context),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded,
                      size: 19, color: AppTheme.textMuted(context)),
                  onPressed: () => setState(() => _compareQueue.clear()),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  onPressed:
                      (_compareQueue.length == 2 && !analysis.isComparing)
                          ? _compareSelectedNow
                          : null,
                  icon: const Icon(Icons.compare_arrows_rounded, size: 17),
                  label: Text(s.navCompare),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                  ),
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
        title: Text(s.hubExplore),
        actions: const [LanguageToggleButton()],
      ),
      body: SafeArea(child: body),
    );
  }
}

class _ProductPhotoCard extends StatelessWidget {
  final ProductCatalogItem item;
  final Map<String, String> imageHeaders;
  final bool isSelectedForCompare;
  final bool isFavorite;
  final bool busy;
  final VoidCallback onAnalyze;
  final VoidCallback onToggleCompare;
  final VoidCallback onToggleFavorite;

  const _ProductPhotoCard({
    required this.item,
    required this.imageHeaders,
    required this.isSelectedForCompare,
    required this.isFavorite,
    required this.busy,
    required this.onAnalyze,
    required this.onToggleCompare,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final hasImg = item.imageUrl != null && item.imageUrl!.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSelectedForCompare
              ? AppTheme.accentColor(context)
              : AppTheme.borderColor(context),
          width: isSelectedForCompare ? 1.8 : 1.1,
        ),
        boxShadow: AppTheme.cardShadow(context),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: busy ? null : onAnalyze,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Photo + Heart & '+' Compare Overlays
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
                              ApiConstants.resolveProductImageUrl(
                                  item.imageUrl!),
                              headers: kIsWeb ? null : imageHeaders,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) =>
                                  const _FallbackBottleArt(),
                              loadingBuilder: (ctx, child, progress) {
                                if (progress == null) return child;
                                return Center(
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppTheme.accentColor(context),
                                    ),
                                  ),
                                );
                              },
                            )
                          : const _FallbackBottleArt(),
                    ),
                    // Top-left Heart Favorite button
                    Positioned(
                      left: 7,
                      top: 7,
                      child: Material(
                        color: AppTheme.cardBg(context).withValues(alpha: 0.94),
                        shape: const CircleBorder(),
                        elevation: 2,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: onToggleFavorite,
                          child: Tooltip(
                            message: isFavorite
                                ? s.favoriteTooltipRemove
                                : s.favoriteTooltipAdd,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                isFavorite
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 17,
                                color: isFavorite
                                    ? const Color(0xFFD13B52)
                                    : AppTheme.accentColor(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Top-right sleek '+' Compare Toggle
                    Positioned(
                      right: 7,
                      top: 7,
                      child: Material(
                        color: isSelectedForCompare
                            ? AppTheme.accentColor(context)
                            : Colors.white.withValues(alpha: 0.94),
                        shape: const CircleBorder(),
                        elevation: 2,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: onToggleCompare,
                          child: Tooltip(
                            message: s.catalogAddCompareTooltip,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                isSelectedForCompare
                                    ? Icons.check_rounded
                                    : Icons.add_rounded,
                                size: 17,
                                color: isSelectedForCompare
                                    ? Colors.white
                                    : AppTheme.accentColor(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Bottom-left ingredient count badge
                    Positioned(
                      left: 7,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.cardBg(context).withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.borderColor(context)),
                        ),
                        child: Text(
                          s.ingredientsCountBadge(item.ingredientCount),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.accentDeepColor(context),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Product Info & Compact Analyze CTA
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.brands != null && item.brands!.trim().isNotEmpty)
                        Text(
                          item.brands!.trim().toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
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
                            height: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        height: 30,
                        child: FilledButton(
                          onPressed: busy ? null : onAnalyze,
                          style: FilledButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: AppTheme.pillBg(context),
                            foregroundColor: AppTheme.accentDeepColor(context),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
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
  }
}

class _FallbackBottleArt extends StatelessWidget {
  const _FallbackBottleArt();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.cardBg(context).withValues(alpha: 0.85),
          shape: BoxShape.circle,
          border: Border.all(color: AppTheme.borderColor(context)),
        ),
        child: Icon(
          Icons.spa_rounded,
          size: 28,
          color: AppTheme.accentColor(context),
        ),
      ),
    );
  }
}
