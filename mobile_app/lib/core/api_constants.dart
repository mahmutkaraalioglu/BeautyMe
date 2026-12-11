import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiConstants {
  ApiConstants._();

  static const String _prefBaseUrlKey = 'beautyme_custom_api_url';
  static const String _prefAppKeyKey = 'beautyme_custom_app_key';

  /// Compile-time default URL for native Android/iOS builds.
  static const String _compiledBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );

  /// On Web (iOS Safari / Desktop PWA), automatically use the same origin serving the page
  /// unless explicitly overridden via API_BASE_URL at compile time.
  static String get defaultBaseUrl {
    if (kIsWeb && _compiledBaseUrl == 'http://10.0.2.2:8000/api/v1') {
      final origin = Uri.base.origin;
      if (origin.startsWith('http://') || origin.startsWith('https://')) {
        return '$origin/api/v1';
      }
    }
    return _compiledBaseUrl;
  }

  static const String defaultAppKey = String.fromEnvironment(
    'BEAUTYME_APP_KEY',
    defaultValue: String.fromEnvironment(
      'COSMETICXAI_APP_KEY',
      defaultValue: '',
    ),
  );

  static String? _runtimeBaseUrl;
  static String _runtimeAppKey = defaultAppKey;

  static String get baseUrl => _runtimeBaseUrl ?? defaultBaseUrl;
  static String get appKey => _runtimeAppKey;
  static bool get hasCustomOverride => _runtimeBaseUrl != null;

  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 120);
  static const int maxIngredients = 200;

  /// Resolve product photo URL safely for both Native (direct) and Web/iOS Safari (same-origin proxy).
  static String resolveProductImageUrl(String rawUrl) {
    if (kIsWeb &&
        (rawUrl.startsWith('https://images.openbeautyfacts.org/') ||
         rawUrl.startsWith('https://images.openproductsfacts.org/') ||
         rawUrl.startsWith('https://images.openfoodfacts.org/'))) {
      return '$baseUrl/products/image-proxy?url=${Uri.encodeQueryComponent(rawUrl)}';
    }
    return rawUrl;
  }

  /// Normalize user-pasted URLs (e.g. https://abc.trycloudflare.com -> https://abc.trycloudflare.com/api/v1).
  static String normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.isEmpty) return defaultBaseUrl;
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }
    if (!trimmed.toLowerCase().endsWith('/api/v1')) {
      trimmed = '$trimmed/api/v1';
    }
    return trimmed;
  }

  static Future<void> loadSavedConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_prefBaseUrlKey);
      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        _runtimeBaseUrl = normalizeBaseUrl(savedUrl);
      }
      final savedKey = prefs.getString(_prefAppKeyKey);
      if (savedKey != null && savedKey.trim().isNotEmpty) {
        _runtimeAppKey = savedKey.trim();
      }
    } catch (_) {}
  }

  static Future<void> setCustomConfig(String url, {String? appKey}) async {
    final norm = normalizeBaseUrl(url);
    _runtimeBaseUrl = norm;
    if (appKey != null) {
      _runtimeAppKey = appKey.trim();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefBaseUrlKey, norm);
      if (appKey != null) {
        if (appKey.trim().isEmpty) {
          await prefs.remove(_prefAppKeyKey);
        } else {
          await prefs.setString(_prefAppKeyKey, appKey.trim());
        }
      }
    } catch (_) {}
  }

  static Future<void> resetToDefault() async {
    _runtimeBaseUrl = null;
    _runtimeAppKey = defaultAppKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefBaseUrlKey);
      await prefs.remove(_prefAppKeyKey);
    } catch (_) {}
  }
}
