import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/api_constants.dart';
import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../providers/analysis_provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/ocr_service.dart';
import 'results_summary_screen.dart';

class InputScreen extends StatefulWidget {
  final bool embeddedInShell;
  final VoidCallback? onOpenProfileTab;
  final String? initialBarcode;

  const InputScreen({
    super.key,
    this.embeddedInShell = false,
    this.onOpenProfileTab,
    this.initialBarcode,
  });

  @override
  State<InputScreen> createState() => _InputScreenState();
}

class _InputScreenState extends State<InputScreen> {
  final TextEditingController _ingredientsController = TextEditingController();
  final OcrService _ocrService = OcrService();
  final ApiService _apiService = ApiService();
  bool _isScanning = false;
  String? _pendingBarcode;
  String? _scannedProductName;
  String? _scannedBrands;
  String? _scannedBarcode;

  @override
  void initState() {
    super.initState();
    if (widget.initialBarcode != null &&
        widget.initialBarcode!.trim().isNotEmpty) {
      _pendingBarcode = widget.initialBarcode!.trim();
    }
  }

  @override
  void dispose() {
    _ingredientsController.dispose();
    super.dispose();
  }

  List<String> _parseTokens(String raw) {
    return raw
        .split(RegExp(r'[,;\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<void> _scanLabel(ImageSource source) async {
    final s = AppStrings.read(context);
    final primaryColor = Theme.of(context).colorScheme.primary;
    setState(() => _isScanning = true);
    try {
      final result = await _ocrService.scanLabel(
        context,
        source,
        cropTitle: s.cropTitle,
        toolbarColor: primaryColor,
      );
      if (!mounted) return;
      if (result.cancelled) return;

      if (result.cleanedText.isEmpty && result.imageBase64 == null) {
        _showValidationSnackBar(s.ocrNoTextFound);
        return;
      }

      final existingText = _ingredientsController.text.trim();
      final scannedText = result.cleanedText.trim();
      final mergedRaw = existingText.isNotEmpty && scannedText.isNotEmpty
          ? '$existingText, $scannedText'
          : (scannedText.isNotEmpty ? scannedText : existingText);

      final normalized = await _apiService.normalizeOcrText(
        mergedRaw,
        imageBase64: result.imageBase64,
      );
      if (!mounted) return;

      if (normalized != null && normalized.normalizedText.isNotEmpty) {
        setState(() {
          _ingredientsController.text = normalized.normalizedText;
          _scannedProductName = null;
          _scannedBrands = null;
        });
        if (_pendingBarcode != null) {
          final savedCode = _pendingBarcode!;
          _pendingBarcode = null;
          _scannedBarcode = savedCode;
          await _apiService.registerBarcode(
            savedCode,
            normalized.normalizedText,
          );
          if (!mounted) return;
          _showValidationSnackBar(
            s.barcodeAutoSaved(
              savedCode,
              normalized.matchedCount,
              normalized.totalCount,
            ),
          );
        } else {
          _showValidationSnackBar(
            s.ocrCorrectedSummary(
                normalized.matchedCount, normalized.totalCount),
          );
        }
      } else if (result.cleanedText.isNotEmpty) {
        setState(() {
          _ingredientsController.text = mergedRaw;
        });
        _showValidationSnackBar(s.ocrSuccess);
      } else {
        _showValidationSnackBar(s.ocrNoTextFound);
      }
    } catch (e) {
      if (!mounted) return;
      _showValidationSnackBar(s.ocrFailed(e.toString()));
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
  }

  Future<void> _submitAnalysis() async {
    final s = AppStrings.read(context);
    final rawText = _ingredientsController.text;
    final tokens = _parseTokens(rawText);

    if (tokens.isEmpty) {
      _showValidationSnackBar(s.emptyListError);
      return;
    }
    if (tokens.length > ApiConstants.maxIngredients) {
      _showValidationSnackBar(
        s.maxIngredientsError(tokens.length, ApiConstants.maxIngredients),
      );
      return;
    }

    final auth = context.read<AuthProvider?>();
    final provider = context.read<AnalysisProvider>();
    if (auth != null) {
      provider.syncAuthToken(auth.token);
    }
    final ok = await provider.analyze(
      rawText,
      productName: _scannedProductName,
      brands: _scannedBrands,
      barcode: _scannedBarcode,
      profileOverride:
          (auth != null && !auth.isLoggedIn) ? auth.profile : null,
    );
    if (!mounted) return;

    if (ok) {
      if (auth != null && auth.isLoggedIn) {
        auth.loadHistory();
      }
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ResultsSummaryScreen()),
      );
    } else if (provider.errorMessage != null) {
      _showErrorDialog(provider.errorMessage!);
    }
  }

  void _showValidationSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(message),
      ),
    );
  }

  void _showErrorDialog(String message) {
    final s = AppStrings.read(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.analysisFailedTitle),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _submitAnalysis();
            },
            child: Text(s.retry),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final provider = context.watch<AnalysisProvider>();

    if (provider.queuedEditorText != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final txt = provider.queuedEditorText;
        if (txt != null) {
          _ingredientsController.text = txt;
          _scannedProductName = provider.activeProductName;
          _scannedBrands = provider.activeBrands;
          _scannedBarcode = provider.activeBarcode;
          provider.clearQueuedEditor();
          setState(() {});
        }
      });
    }

    final tokenCount = _parseTokens(_ingredientsController.text).length;
    final busy = _isScanning || provider.isLoading;

    final bodyContent = Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Quick Label Scan Card (Camera + Gallery only — no barcode button)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.cardBg(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppTheme.borderColor(context),
                      width: 1.1,
                    ),
                    boxShadow: AppTheme.cardShadow(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.center_focus_strong_rounded,
                            size: 18,
                            color: AppTheme.accentColor(context),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            s.scanHubTitle,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => _scanLabel(ImageSource.camera),
                              icon: _isScanning
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.camera_alt_outlined),
                              label: Text(
                                _isScanning
                                    ? s.scanningLabel
                                    : s.scanCameraButton,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: busy
                                ? null
                                : () => _scanLabel(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_outlined),
                            label: Text(s.scanGalleryButton),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 2. Ingredient List (INCI) Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.cardBg(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppTheme.borderColor(context),
                      width: 1.1,
                    ),
                    boxShadow: AppTheme.cardShadow(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_scannedProductName != null &&
                          _scannedProductName!.isNotEmpty) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.pillBg(context),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.inventory_2_outlined,
                                size: 14,
                                color: AppTheme.accentDeepColor(context),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  [_scannedBrands, _scannedProductName]
                                      .where((e) =>
                                          e != null && e.trim().isNotEmpty)
                                      .join(' - '),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.accentDeepColor(context),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.list_alt_rounded,
                                size: 18,
                                color: AppTheme.accentColor(context),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                s.ingredientListTitle,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_ingredientsController.text.isNotEmpty)
                                TextButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      _ingredientsController.clear();
                                      _pendingBarcode = null;
                                      _scannedProductName = null;
                                      _scannedBrands = null;
                                      _scannedBarcode = null;
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 16,
                                  ),
                                  label: Text(s.clearListButton),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    foregroundColor:
                                        Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.subtleBg(context),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppTheme.borderColor(context),
                                  ),
                                ),
                                child: Text(
                                  '$tokenCount / ${ApiConstants.maxIngredients}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: tokenCount >
                                                ApiConstants.maxIngredients
                                            ? Theme.of(context)
                                                .colorScheme
                                                .error
                                            : AppTheme.accentDeepColor(context),
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _ingredientsController,
                        maxLines: 7,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: s.ingredientInputHint,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // 3. Always-visible pinned Analyze CTA button
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: AppTheme.canvasBg(context),
            border: Border(
              top: BorderSide(color: AppTheme.borderColor(context), width: 1.1),
            ),
            boxShadow: AppTheme.cardShadow(context),
          ),
          child: Container(
            width: double.infinity,
            height: 50,
            decoration: BoxDecoration(
              gradient:
                  provider.isLoading ? null : AppTheme.buttonGrad(context),
              borderRadius: BorderRadius.circular(16),
            ),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
              ),
              onPressed: provider.isLoading ? null : _submitAnalysis,
              icon: provider.isLoading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppTheme.accentColor(context),
                      ),
                    )
                  : const Icon(Icons.analytics_outlined),
              label: Text(
                provider.isLoading
                    ? s.analyzingButton
                    : (tokenCount > 0
                        ? '${s.analyzeButton} ($tokenCount)'
                        : s.analyzeButton),
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.embeddedInShell) {
      return bodyContent;
    }

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(gradient: AppTheme.appBarGrad(context)),
        ),
        leading: Navigator.of(context).canPop()
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: s.backButton,
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
        title: Text(s.hubAnalyzeWithoutBarcode),
        centerTitle: false,
        actions: const [LanguageToggleButton()],
      ),
      body: SafeArea(child: bodyContent),
    );
  }
}
