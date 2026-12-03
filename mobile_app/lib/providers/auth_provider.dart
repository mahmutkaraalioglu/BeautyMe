import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_models.dart';
import '../services/api_service.dart';

class AuthProvider extends ChangeNotifier {
  static const _tokenKey = 'cosmeticxai_auth_token';
  static const _guestProfileKey = 'cosmeticxai_guest_profile';
  static const _guestFavoritesKey = 'cosmeticxai_guest_favorites';

  final ApiService apiService;

  AuthProvider({ApiService? apiService})
      : apiService = apiService ?? ApiService();

  bool _isInitialized = false;
  bool _isBusy = false;
  bool _isGuest = false;
  String? _token;
  UserInfo? _user;
  UserProfile _profile = const UserProfile();
  String? _errorMessage;

  List<ScanHistoryItem> _history = [];
  List<ProductCatalogItem> _favoriteProducts = [];
  bool _favoritesOnly = false;
  bool _isLoadingHistory = false;

  bool get isInitialized => _isInitialized;
  bool get isBusy => _isBusy;
  bool get isGuest => _isGuest;
  bool get isLoggedIn => _token != null && _user != null;
  bool get hasEnteredApp => isLoggedIn || _isGuest;
  String? get token => _token;
  UserInfo? get user => _user;
  UserProfile get profile => _profile;
  String? get errorMessage => _errorMessage;
  List<ScanHistoryItem> get history => _history;
  List<ProductCatalogItem> get favoriteProducts => _favoriteProducts;
  bool get favoritesOnly => _favoritesOnly;
  bool get isLoadingHistory => _isLoadingHistory;

  bool isProductFavorite(String barcode) =>
      _favoriteProducts.any((p) => p.barcode == barcode);

  Future<void> initSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedToken = prefs.getString(_tokenKey);
      if (savedToken != null && savedToken.isNotEmpty) {
        final session = await apiService.fetchMe(savedToken);
        if (session != null) {
          _applySession(session);
          _isInitialized = true;
          notifyListeners();
          await Future.wait([loadHistory(), loadFavoriteProducts()]);
          return;
        }
        await prefs.remove(_tokenKey);
      }

      final guestJson = prefs.getString(_guestProfileKey);
      if (guestJson != null && guestJson.isNotEmpty) {
        _profile = UserProfile.fromJson(
            jsonDecode(guestJson) as Map<String, dynamic>);
      }
      final guestFavJson = prefs.getString(_guestFavoritesKey);
      if (guestFavJson != null && guestFavJson.isNotEmpty) {
        final raw = jsonDecode(guestFavJson) as List<dynamic>;
        _favoriteProducts = raw
            .map((e) => ProductCatalogItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {
      // Ignore SharedPreferences/network issues on cold start
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  void _applySession(AuthSession session) {
    _token = session.token;
    _user = session.user;
    _profile = session.profile;
    _isGuest = false;
    apiService.authToken = session.token;
  }

  Future<void> _persistToken(String? tok) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (tok == null || tok.isEmpty) {
        await prefs.remove(_tokenKey);
      } else {
        await prefs.setString(_tokenKey, tok);
      }
    } catch (_) {}
  }

  Future<bool> login(String identifier, String password) async {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final session =
          await apiService.login(identifier: identifier, password: password);
      _applySession(session);
      await _persistToken(session.token);
      _isBusy = false;
      notifyListeners();
      await Future.wait([loadHistory(), loadFavoriteProducts()]);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isBusy = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> register({
    required String username,
    String? email,
    required String password,
    String? fullName,
    UserProfile? initialProfile,
  }) async {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final session = await apiService.register(
        username: username,
        email: email,
        password: password,
        fullName: fullName,
        initialProfile: initialProfile,
      );
      _applySession(session);
      await _persistToken(session.token);
      _history = [];
      _isBusy = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isBusy = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> loginWithDemo() async {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final session = await apiService.demoLogin();
      _applySession(session);
      await _persistToken(session.token);
      _isBusy = false;
      notifyListeners();
      await Future.wait([loadHistory(), loadFavoriteProducts()]);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isBusy = false;
      notifyListeners();
      return false;
    }
  }

  void continueAsGuest() {
    _isGuest = true;
    _token = null;
    _user = null;
    apiService.authToken = null;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> logout() async {
    await apiService.logout();
    _token = null;
    _user = null;
    _isGuest = false;
    apiService.authToken = null;
    _history = [];
    _favoriteProducts = [];
    await _persistToken(null);
    notifyListeners();
  }

  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await apiService.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<bool> clearAllHistory() async {
    try {
      await apiService.clearHistory();
      _history = [];
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> deleteMyAccount({String? password}) async {
    try {
      await apiService.deleteAccount(password: password);
      _token = null;
      _user = null;
      _isGuest = false;
      _profile = const UserProfile();
      apiService.authToken = null;
      _history = [];
      _favoriteProducts = [];
      await _persistToken(null);
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<bool> saveProfile(UserProfile updated) async {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      if (isLoggedIn) {
        _profile = await apiService.updateProfile(updated);
        if (_user != null && updated.fullName.isNotEmpty) {
          _user = UserInfo(
            id: _user!.id,
            username: _user!.username,
            email: _user!.email,
            fullName: updated.fullName,
            isDemo: _user!.isDemo,
            createdAt: _user!.createdAt,
          );
        }
      } else {
        _profile = updated;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_guestProfileKey, jsonEncode(updated.toJson()));
        } catch (_) {}
      }
      _isBusy = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isBusy = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> loadHistory({bool? favoritesOnly}) async {
    if (!isLoggedIn) {
      _history = [];
      notifyListeners();
      return;
    }
    if (favoritesOnly != null) {
      _favoritesOnly = favoritesOnly;
    }
    _isLoadingHistory = true;
    notifyListeners();
    _history = await apiService.fetchHistory(favoritesOnly: _favoritesOnly);
    _isLoadingHistory = false;
    notifyListeners();
  }

  Future<void> toggleScanFavorite(int scanId, bool nextFav) async {
    final ok = await apiService.toggleFavorite(scanId, nextFav);
    if (ok) {
      await loadHistory();
    }
  }

  Future<void> deleteScan(int scanId) async {
    final ok = await apiService.deleteScan(scanId);
    if (ok) {
      _history = _history.where((h) => h.id != scanId).toList();
      notifyListeners();
    }
  }

  Future<void> loadFavoriteProducts() async {
    if (isLoggedIn) {
      _favoriteProducts = await apiService.fetchFavoriteProducts();
      notifyListeners();
    }
  }

  Future<void> toggleFavoriteProduct(ProductCatalogItem item) async {
    final exists = isProductFavorite(item.barcode);
    if (exists) {
      _favoriteProducts =
          _favoriteProducts.where((p) => p.barcode != item.barcode).toList();
    } else {
      _favoriteProducts = [item, ..._favoriteProducts];
    }
    notifyListeners();

    if (isLoggedIn) {
      if (exists) {
        await apiService.removeFavoriteProduct(item.barcode);
      } else {
        await apiService.addFavoriteProduct(item);
      }
    } else {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _guestFavoritesKey,
          jsonEncode(_favoriteProducts.map((e) => e.toJson()).toList()),
        );
      } catch (_) {}
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
