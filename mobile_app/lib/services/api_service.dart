import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/api_constants.dart';
import '../models/analysis_response.dart';
import '../models/user_models.dart';

class ApiException implements Exception {
  final String message;
  final String? errorCode;
  final int? statusCode;

  const ApiException(this.message, {this.errorCode, this.statusCode});

  @override
  String toString() => message;
}

class OcrNormalizeResult {
  final String normalizedText;
  final int totalCount;
  final int matchedCount;
  final int unmatchedCount;

  const OcrNormalizeResult({
    required this.normalizedText,
    required this.totalCount,
    required this.matchedCount,
    required this.unmatchedCount,
  });

  factory OcrNormalizeResult.fromJson(Map<String, dynamic> json) {
    return OcrNormalizeResult(
      normalizedText: json['normalized_text'] as String? ?? '',
      totalCount: json['total_count'] as int? ?? 0,
      matchedCount: json['matched_count'] as int? ?? 0,
      unmatchedCount: json['unmatched_count'] as int? ?? 0,
    );
  }
}

class BarcodeLookupResult {
  final bool found;
  final String barcode;
  final String? productName;
  final String? brands;
  final String ingredientsText;
  final int totalCount;
  final int matchedCount;
  final String? source;

  const BarcodeLookupResult({
    required this.found,
    required this.barcode,
    this.productName,
    this.brands,
    required this.ingredientsText,
    required this.totalCount,
    required this.matchedCount,
    this.source,
  });

  factory BarcodeLookupResult.fromJson(Map<String, dynamic> json) {
    return BarcodeLookupResult(
      found: json['found'] as bool? ?? false,
      barcode: json['barcode'] as String? ?? '',
      productName: json['product_name'] as String?,
      brands: json['brands'] as String?,
      ingredientsText: json['ingredients_text'] as String? ?? '',
      totalCount: json['total_count'] as int? ?? 0,
      matchedCount: json['matched_count'] as int? ?? 0,
      source: json['source'] as String?,
    );
  }
}

class ApiService {
  final http.Client _client;
  final String? _overrideBaseUrl;
  String? authToken;

  ApiService({
    http.Client? client,
    String? baseUrl,
    this.authToken,
  })  : _client = client ?? http.Client(),
        _overrideBaseUrl = baseUrl;

  String get baseUrl => _overrideBaseUrl ?? ApiConstants.baseUrl;

  Map<String, String> _headers({String? overrideToken}) {
    final tok = overrideToken ?? authToken;
    final appKey = ApiConstants.appKey;
    return {
      'Content-Type': 'application/json; charset=utf-8',
      if (appKey.isNotEmpty) 'X-App-Key': appKey,
      if (tok != null && tok.isNotEmpty) 'Authorization': 'Bearer $tok',
    };
  }

  Future<bool> pingHealth({String? testBaseUrl}) async {
    final target = testBaseUrl != null
        ? ApiConstants.normalizeBaseUrl(testBaseUrl)
        : baseUrl;
    try {
      final res = await _client
          .get(Uri.parse('$target/health'), headers: _headers())
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  ApiException _parseError(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return ApiException(
        body['detail'] as String? ?? 'Server error (${response.statusCode})',
        errorCode: body['error_code'] as String?,
        statusCode: response.statusCode,
      );
    } catch (_) {
      return ApiException(
        'Server returned status ${response.statusCode}.',
        statusCode: response.statusCode,
      );
    }
  }

  // --- Auth & User Profile ---

  Future<AuthSession> register({
    required String username,
    String? email,
    required String password,
    String? fullName,
    UserProfile? initialProfile,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/register');
    try {
      final res = await _client
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'username': username.trim(),
              if (email != null && email.trim().isNotEmpty)
                'email': email.trim(),
              'password': password,
              if (fullName != null && fullName.trim().isNotEmpty)
                'full_name': fullName.trim(),
              if (initialProfile != null) 'profile': initialProfile.toJson(),
            }),
          )
          .timeout(ApiConstants.connectTimeout);
      if (res.statusCode == 200) {
        return AuthSession.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>);
      }
      throw _parseError(res);
    } on TimeoutException {
      throw const ApiException('Connection timed out.');
    } on http.ClientException {
      throw const ApiException(
        'Cannot reach backend server. Please verify your internet or server connection.',
      );
    }
  }

  Future<AuthSession> login({
    required String identifier,
    required String password,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/login');
    try {
      final res = await _client
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'identifier': identifier.trim(),
              'password': password,
            }),
          )
          .timeout(ApiConstants.connectTimeout);
      if (res.statusCode == 200) {
        return AuthSession.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>);
      }
      throw _parseError(res);
    } on TimeoutException {
      throw const ApiException('Connection timed out.');
    } on http.ClientException {
      throw const ApiException(
        'Cannot reach backend server. Please verify your internet or server connection.',
      );
    }
  }

  Future<AuthSession> demoLogin() async {
    final uri = Uri.parse('$baseUrl/auth/demo');
    try {
      final res = await _client
          .post(uri, headers: _headers())
          .timeout(ApiConstants.connectTimeout);
      if (res.statusCode == 200) {
        return AuthSession.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>);
      }
      throw _parseError(res);
    } on TimeoutException {
      throw const ApiException('Connection timed out.');
    } on http.ClientException {
      throw const ApiException(
        'Cannot reach backend server. Please verify your internet or server connection.',
      );
    }
  }

  Future<void> logout() async {
    if (authToken == null) return;
    final uri = Uri.parse('$baseUrl/auth/logout');
    try {
      await _client
          .post(uri, headers: _headers())
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/change-password');
    final res = await _client
        .post(
          uri,
          headers: _headers(),
          body: jsonEncode({
            'current_password': currentPassword,
            'new_password': newPassword,
          }),
        )
        .timeout(ApiConstants.connectTimeout);
    if (res.statusCode != 200) {
      throw _parseError(res);
    }
  }

  Future<int> clearHistory() async {
    if (authToken == null || authToken!.isEmpty) return 0;
    final uri = Uri.parse('$baseUrl/history');
    final res = await _client
        .delete(uri, headers: _headers())
        .timeout(ApiConstants.connectTimeout);
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return data['deleted_count'] as int? ?? 0;
    }
    throw _parseError(res);
  }

  Future<void> deleteAccount({String? password}) async {
    final uri = Uri.parse('$baseUrl/auth/account');
    final req = http.Request('DELETE', uri);
    req.headers.addAll(_headers());
    if (password != null) {
      req.body = jsonEncode({'password': password});
    }
    final streamed = await _client.send(req).timeout(ApiConstants.connectTimeout);
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode != 200) {
      throw _parseError(res);
    }
  }

  Future<AuthSession?> fetchMe(String token) async {
    final uri = Uri.parse('$baseUrl/auth/me');
    try {
      final res = await _client
          .get(uri, headers: _headers(overrideToken: token))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return AuthSession(
          token: token,
          user: UserInfo.fromJson(data['user'] as Map<String, dynamic>),
          profile:
              UserProfile.fromJson(data['profile'] as Map<String, dynamic>),
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<UserProfile> updateProfile(UserProfile profile) async {
    final uri = Uri.parse('$baseUrl/profile');
    final res = await _client
        .put(
          uri,
          headers: _headers(),
          body: jsonEncode(profile.toJson()),
        )
        .timeout(ApiConstants.connectTimeout);
    if (res.statusCode == 200) {
      return UserProfile.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw _parseError(res);
  }

  // --- Catalog, History & Favorites ---

  Future<List<ProductCatalogItem>> searchProducts(
    String query, {
    int limit = 24,
    int offset = 0,
    bool withImagesOnly = false,
  }) async {
    final page = await searchProductsPage(
      query,
      limit: limit,
      offset: offset,
      withImagesOnly: withImagesOnly,
    );
    return page.items;
  }

  Future<ProductCatalogPage> searchProductsPage(
    String query, {
    int limit = 40,
    int offset = 0,
    bool withImagesOnly = false,
    String? categoryGroup,
  }) async {
    final uri = Uri.parse('$baseUrl/products/search').replace(
      queryParameters: {
        'q': query.trim(),
        'limit': limit.toString(),
        'offset': offset.toString(),
        if (withImagesOnly) 'with_images_only': 'true',
        if (categoryGroup != null &&
            categoryGroup.isNotEmpty &&
            categoryGroup != 'all')
          'category_group': categoryGroup,
      },
    );
    try {
      final res = await _client
          .get(uri, headers: _headers())
          .timeout(ApiConstants.connectTimeout);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final raw = data['results'] as List<dynamic>? ?? [];
        final total = data['total_matches'] as int? ?? raw.length;
        return ProductCatalogPage(
          items: raw
              .map((e) =>
                  ProductCatalogItem.fromJson(e as Map<String, dynamic>))
              .toList(),
          totalMatches: total,
        );
      }
      return const ProductCatalogPage(items: [], totalMatches: 0);
    } catch (_) {
      return const ProductCatalogPage(items: [], totalMatches: 0);
    }
  }

  Future<Map<String, int>> fetchProductCategories({
    bool withImagesOnly = true,
  }) async {
    final uri = Uri.parse('$baseUrl/products/categories').replace(
      queryParameters: {'with_images_only': withImagesOnly.toString()},
    );
    try {
      final res = await _client
          .get(uri, headers: _headers())
          .timeout(ApiConstants.connectTimeout);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final raw = data['counts'] as Map<String, dynamic>? ?? {};
        return raw.map((k, v) => MapEntry(k, (v as num).toInt()));
      }
      return {};
    } catch (_) {
      return {};
    }
  }

  Future<List<ProductCatalogItem>> fetchFavoriteProducts() async {
    if (authToken == null || authToken!.isEmpty) return [];
    final uri = Uri.parse('$baseUrl/favorites/products');
    try {
      final res = await _client
          .get(uri, headers: _headers())
          .timeout(ApiConstants.connectTimeout);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final raw = data['items'] as List<dynamic>? ?? [];
        return raw
            .map((e) => ProductCatalogItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<bool> addFavoriteProduct(ProductCatalogItem item) async {
    if (authToken == null || authToken!.isEmpty) return false;
    final uri = Uri.parse('$baseUrl/favorites/products');
    try {
      final res = await _client
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'barcode': item.barcode,
              'product_name': item.productName,
              'brands': item.brands,
              'ingredients_text': item.ingredientsText,
              'image_url': item.imageUrl,
              'category': item.category,
            }),
          )
          .timeout(ApiConstants.connectTimeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> removeFavoriteProduct(String barcode) async {
    if (authToken == null || authToken!.isEmpty) return false;
    final uri = Uri.parse(
        '$baseUrl/favorites/products/${Uri.encodeComponent(barcode)}');
    try {
      final res = await _client
          .delete(uri, headers: _headers())
          .timeout(ApiConstants.connectTimeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<List<ScanHistoryItem>> fetchHistory({
    bool favoritesOnly = false,
    int limit = 40,
  }) async {
    if (authToken == null || authToken!.isEmpty) return [];
    final uri = Uri.parse('$baseUrl/history').replace(
      queryParameters: {
        'favorites_only': favoritesOnly.toString(),
        'limit': limit.toString(),
      },
    );
    try {
      final res = await _client
          .get(uri, headers: _headers())
          .timeout(ApiConstants.connectTimeout);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final raw = data['items'] as List<dynamic>? ?? [];
        return raw
            .map((e) => ScanHistoryItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<AnalyzeResponse?> fetchHistoryDetail(int scanId) async {
    final uri = Uri.parse('$baseUrl/history/$scanId');
    final res = await _client
        .get(uri, headers: _headers())
        .timeout(ApiConstants.connectTimeout);
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return AnalyzeResponse.fromJson(data['analysis'] as Map<String, dynamic>);
    }
    return null;
  }

  Future<bool> toggleFavorite(int scanId, bool isFavorite) async {
    final uri = Uri.parse('$baseUrl/history/$scanId/favorite');
    try {
      final res = await _client
          .patch(
            uri,
            headers: _headers(),
            body: jsonEncode({'is_favorite': isFavorite}),
          )
          .timeout(ApiConstants.connectTimeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteScan(int scanId) async {
    final uri = Uri.parse('$baseUrl/history/$scanId');
    try {
      final res = await _client
          .delete(uri, headers: _headers())
          .timeout(ApiConstants.connectTimeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // --- Compare Two Formulations ---

  Future<CompareResponse> compareProducts({
    required String nameA,
    required String rawTextA,
    required String nameB,
    required String rawTextB,
    UserProfile? profileOverride,
  }) async {
    final uri = Uri.parse('$baseUrl/compare');
    try {
      final res = await _client
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'product_a': {'name': nameA, 'raw_text': rawTextA},
              'product_b': {'name': nameB, 'raw_text': rawTextB},
              if (profileOverride != null)
                'profile_override': profileOverride.toJson(),
            }),
          )
          .timeout(ApiConstants.receiveTimeout);
      if (res.statusCode == 200) {
        return CompareResponse.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>);
      }
      throw _parseError(res);
    } on TimeoutException {
      throw const ApiException('Comparison timed out.');
    } on http.ClientException {
      throw const ApiException('Could not connect to backend server.');
    }
  }

  // --- CosIng Search, OCR, Barcode & Core Analyze ---

  Future<List<IngredientSearchItem>> searchIngredients(
    String query, {
    int limit = 6,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final uri = Uri.parse('$baseUrl/ingredients/search').replace(
      queryParameters: {
        'q': trimmed,
        'limit': limit.toString(),
      },
    );

    try {
      final response = await _client
          .get(uri, headers: _headers())
          .timeout(ApiConstants.connectTimeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final rawResults = data['results'] as List<dynamic>? ?? [];
        return rawResults
            .map(
                (e) => IngredientSearchItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<Uint8List?> enhanceImageForOcr(Uint8List imageBytes) async {
    final uri = Uri.parse('$baseUrl/ocr/enhance');
    try {
      final response = await _client
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({'image_base64': base64Encode(imageBytes)}),
          )
          .timeout(ApiConstants.connectTimeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final b64 = data['image_base64'] as String?;
        if (b64 != null && b64.isNotEmpty) {
          return base64Decode(b64);
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<BarcodeLookupResult?> lookupBarcode(String code) async {
    final clean = code.trim();
    if (clean.isEmpty) return null;

    final uri = Uri.parse('$baseUrl/barcode/${Uri.encodeComponent(clean)}');
    try {
      final response = await _client
          .get(uri, headers: _headers())
          .timeout(ApiConstants.connectTimeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return BarcodeLookupResult.fromJson(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<BarcodeLookupResult?> registerBarcode(
    String code,
    String rawText, {
    String? productName,
  }) async {
    final clean = code.trim();
    if (clean.isEmpty || rawText.trim().isEmpty) return null;

    final uri = Uri.parse('$baseUrl/barcode/register');
    try {
      final response = await _client
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'barcode': clean,
              'product_name': productName,
              'raw_text': rawText,
            }),
          )
          .timeout(ApiConstants.connectTimeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return BarcodeLookupResult.fromJson(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<OcrNormalizeResult?> normalizeOcrText(
    String rawText, {
    String? imageBase64,
  }) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty && (imageBase64 == null || imageBase64.isEmpty)) {
      return null;
    }

    final uri = Uri.parse('$baseUrl/ocr/normalize');
    try {
      final response = await _client
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'raw_text': trimmed,
              if (imageBase64 != null) 'image_base64': imageBase64,
            }),
          )
          .timeout(ApiConstants.connectTimeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return OcrNormalizeResult.fromJson(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<AnalyzeResponse> analyzeIngredients(
    String rawText, {
    int topKShap = 5,
    int shapEndpointsLimit = 3,
    String? productName,
    String? brands,
    String? barcode,
    bool saveToHistory = true,
    UserProfile? profileOverride,
  }) async {
    final uri = Uri.parse('$baseUrl/analyze');
    try {
      final response = await _client
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'raw_text': rawText,
              'top_k_shap': topKShap,
              'shap_endpoints_limit': shapEndpointsLimit,
              if (productName != null && productName.isNotEmpty)
                'product_name': productName,
              if (brands != null && brands.isNotEmpty) 'brands': brands,
              if (barcode != null && barcode.isNotEmpty) 'barcode': barcode,
              'save_to_history': saveToHistory,
              if (profileOverride != null)
                'profile_override': profileOverride.toJson(),
            }),
          )
          .timeout(ApiConstants.receiveTimeout);

      final bodyJson = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return AnalyzeResponse.fromJson(bodyJson);
      }

      throw _parseError(response);
    } on TimeoutException {
      throw const ApiException(
        'Analysis timed out. Please verify the backend connection and try again.',
      );
    } on http.ClientException {
      throw const ApiException(
        'Could not connect to the backend server. Please check your connection.',
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Unexpected error while analyzing ingredients: $e');
    }
  }
}
