import 'package:flutter/foundation.dart';

import '../models/analysis_response.dart';
import '../models/ingredient_result.dart';
import '../models/user_models.dart';
import '../services/api_service.dart';

enum IngredientFilter { all, alerts, analyzed, unmapped }

class AnalysisProvider extends ChangeNotifier {
  final ApiService _apiService;

  AnalysisProvider({ApiService? apiService})
      : _apiService = apiService ?? ApiService();

  bool _isLoading = false;
  String? _errorMessage;
  AnalyzeResponse? _response;
  IngredientFilter _filter = IngredientFilter.all;
  List<IngredientSearchItem> _suggestions = [];

  // Active product context (from barcode / catalog / history)
  String? _activeProductName;
  String? _activeBrands;
  String? _activeBarcode;
  String _lastRawText = '';

  // Handoff text for editor synchronization across tabs
  String? _queuedEditorText;

  // Comparison state (Product A vs B)
  String _compareAName = 'Nivea Moisturizing Cream';
  String _compareAText =
      'Aqua, Glycerin, Niacinamide, Panthenol, Phenoxyethanol, Tocopherol';
  String _compareBName = 'Perfumed Cream';
  String _compareBText =
      'Aqua, Glycerin, Methylparaben, Sodium Hyaluronate, Parfum, Limonene';
  bool _isComparing = false;
  String? _compareError;
  CompareResponse? _compareResult;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  AnalyzeResponse? get response => _response;
  IngredientFilter get filter => _filter;
  List<IngredientSearchItem> get suggestions => _suggestions;
  String? get activeProductName => _activeProductName;
  String? get activeBrands => _activeBrands;
  String? get activeBarcode => _activeBarcode;
  String get lastRawText => _lastRawText;
  String? get queuedEditorText => _queuedEditorText;

  String get compareAName => _compareAName;
  String get compareAText => _compareAText;
  String get compareBName => _compareBName;
  String get compareBText => _compareBText;
  bool get isComparing => _isComparing;
  String? get compareError => _compareError;
  CompareResponse? get compareResult => _compareResult;

  void syncAuthToken(String? token) {
    _apiService.authToken = token;
  }

  List<IngredientResult> get filteredIngredients {
    final list = _response?.ingredients ?? [];
    switch (_filter) {
      case IngredientFilter.all:
        return list;
      case IngredientFilter.alerts:
        return list.where((e) => e.hasPersonalAlerts).toList();
      case IngredientFilter.analyzed:
        return list.where((e) => e.isAnalyzed).toList();
      case IngredientFilter.unmapped:
        return list.where((e) => !e.isAnalyzed).toList();
    }
  }

  void setFilter(IngredientFilter value) {
    _filter = value;
    notifyListeners();
  }

  void setProductContext({String? name, String? brands, String? barcode}) {
    _activeProductName = name;
    _activeBrands = brands;
    _activeBarcode = barcode;
    notifyListeners();
  }

  void queueEditorLoad(String rawText,
      {String? productName, String? brands, String? barcode}) {
    _queuedEditorText = rawText;
    _activeProductName = productName;
    _activeBrands = brands;
    _activeBarcode = barcode;
    notifyListeners();
  }

  void clearQueuedEditor() {
    _queuedEditorText = null;
  }

  void setResponseDirectly(
    AnalyzeResponse loaded, {
    String? productName,
    String? brands,
    String? barcode,
    String? rawText,
  }) {
    _response = loaded;
    _activeProductName = productName;
    _activeBrands = brands;
    _activeBarcode = barcode;
    if (rawText != null) _lastRawText = rawText;
    _filter = IngredientFilter.all;
    notifyListeners();
  }

  void setCompareSlotA(String name, String rawText) {
    _compareAName = name;
    _compareAText = rawText;
    notifyListeners();
  }

  void setCompareSlotB(String name, String rawText) {
    _compareBName = name;
    _compareBText = rawText;
    notifyListeners();
  }

  Future<bool> runCompare({
    required String nameA,
    required String textA,
    required String nameB,
    required String textB,
    UserProfile? profileOverride,
  }) async {
    _compareAName = nameA;
    _compareAText = textA;
    _compareBName = nameB;
    _compareBText = textB;
    _isComparing = true;
    _compareError = null;
    notifyListeners();

    try {
      _compareResult = await _apiService.compareProducts(
        nameA: nameA,
        rawTextA: textA,
        nameB: nameB,
        rawTextB: textB,
        profileOverride: profileOverride,
      );
      _isComparing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _compareError = e.toString();
      _isComparing = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> searchSuggestions(String query) async {
    if (query.trim().length < 2) {
      _suggestions = [];
      notifyListeners();
      return;
    }
    _suggestions = await _apiService.searchIngredients(query);
    notifyListeners();
  }

  void clearSuggestions() {
    _suggestions = [];
    notifyListeners();
  }

  Future<bool> analyze(
    String rawText, {
    String? productName,
    String? brands,
    String? barcode,
    UserProfile? profileOverride,
    bool saveToHistory = true,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _lastRawText = rawText;
    if (productName != null) _activeProductName = productName;
    if (brands != null) _activeBrands = brands;
    if (barcode != null) _activeBarcode = barcode;
    notifyListeners();

    try {
      _response = await _apiService.analyzeIngredients(
        rawText,
        productName: _activeProductName,
        brands: _activeBrands,
        barcode: _activeBarcode,
        saveToHistory: saveToHistory,
        profileOverride: profileOverride,
      );
      _filter = IngredientFilter.all;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
