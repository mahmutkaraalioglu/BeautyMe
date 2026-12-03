class UserInfo {
  final int id;
  final String username;
  final String? email;
  final String? fullName;
  final bool isDemo;
  final String createdAt;

  const UserInfo({
    required this.id,
    required this.username,
    this.email,
    this.fullName,
    this.isDemo = false,
    required this.createdAt,
  });

  String get displayName =>
      (fullName != null && fullName!.trim().isNotEmpty) ? fullName! : username;

  factory UserInfo.fromJson(Map<String, dynamic> json) {
    return UserInfo(
      id: json['id'] as int,
      username: json['username'] as String,
      email: json['email'] as String?,
      fullName: json['full_name'] as String?,
      isDemo: json['is_demo'] as bool? ?? false,
      createdAt: json['created_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'email': email,
        'full_name': fullName,
        'is_demo': isDemo,
        'created_at': createdAt,
      };
}

class UserProfile {
  final String fullName;
  final String ageGroup;
  final String skinType;
  final List<String> skinConcerns;
  final List<String> allergies;
  final List<String> avoidGroups;
  final String notes;
  final String? updatedAt;

  const UserProfile({
    this.fullName = '',
    this.ageGroup = '25-34',
    this.skinType = 'normal',
    this.skinConcerns = const [],
    this.allergies = const [],
    this.avoidGroups = const [],
    this.notes = '',
    this.updatedAt,
  });

  bool get hasPersonalRules =>
      allergies.isNotEmpty ||
      avoidGroups.isNotEmpty ||
      skinConcerns.isNotEmpty ||
      skinType != 'normal';

  UserProfile copyWith({
    String? fullName,
    String? ageGroup,
    String? skinType,
    List<String>? skinConcerns,
    List<String>? allergies,
    List<String>? avoidGroups,
    String? notes,
    String? updatedAt,
  }) {
    return UserProfile(
      fullName: fullName ?? this.fullName,
      ageGroup: ageGroup ?? this.ageGroup,
      skinType: skinType ?? this.skinType,
      skinConcerns: skinConcerns ?? this.skinConcerns,
      allergies: allergies ?? this.allergies,
      avoidGroups: avoidGroups ?? this.avoidGroups,
      notes: notes ?? this.notes,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      fullName: json['full_name'] as String? ?? '',
      ageGroup: json['age_group'] as String? ?? '25-34',
      skinType: json['skin_type'] as String? ?? 'normal',
      skinConcerns: (json['skin_concerns'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      allergies: (json['allergies'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      avoidGroups: (json['avoid_groups'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      notes: json['notes'] as String? ?? '',
      updatedAt: json['updated_at'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'full_name': fullName,
        'age_group': ageGroup,
        'skin_type': skinType,
        'skin_concerns': skinConcerns,
        'allergies': allergies,
        'avoid_groups': avoidGroups,
        'notes': notes,
      };
}

class AuthSession {
  final String token;
  final UserInfo user;
  final UserProfile profile;

  const AuthSession({
    required this.token,
    required this.user,
    required this.profile,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      token: json['token'] as String,
      user: UserInfo.fromJson(json['user'] as Map<String, dynamic>),
      profile: UserProfile.fromJson(json['profile'] as Map<String, dynamic>),
    );
  }
}

class ProductCatalogItem {
  final String barcode;
  final String productName;
  final String? brands;
  final String ingredientsText;
  final int ingredientCount;
  final String? source;
  final String? imageUrl;
  final String? category;

  const ProductCatalogItem({
    required this.barcode,
    required this.productName,
    this.brands,
    required this.ingredientsText,
    required this.ingredientCount,
    this.source,
    this.imageUrl,
    this.category,
  });

  String get displayTitle {
    if (brands != null && brands!.trim().isNotEmpty) {
      return '${brands!.trim()} - $productName';
    }
    return productName;
  }

  factory ProductCatalogItem.fromJson(Map<String, dynamic> json) {
    return ProductCatalogItem(
      barcode: json['barcode'] as String? ?? '',
      productName: json['product_name'] as String? ?? 'Product',
      brands: json['brands'] as String?,
      ingredientsText: json['ingredients_text'] as String? ?? '',
      ingredientCount: json['ingredient_count'] as int? ?? 0,
      source: json['source'] as String?,
      imageUrl: json['image_url'] as String?,
      category: json['category'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'barcode': barcode,
        'product_name': productName,
        'brands': brands,
        'ingredients_text': ingredientsText,
        'ingredient_count': ingredientCount,
        'source': source,
        'image_url': imageUrl,
        'category': category,
      };
}

class ProductCatalogPage {
  final List<ProductCatalogItem> items;
  final int totalMatches;

  const ProductCatalogPage({
    required this.items,
    required this.totalMatches,
  });
}

class ScanHistoryItem {
  final int id;
  final String? productName;
  final String? brands;
  final String? barcode;
  final String rawText;
  final int? compatibilityScore;
  final String? verdictLevel;
  final int allergyHits;
  final int analyzedCount;
  final int totalParsed;
  final bool isFavorite;
  final String createdAt;

  const ScanHistoryItem({
    required this.id,
    this.productName,
    this.brands,
    this.barcode,
    required this.rawText,
    this.compatibilityScore,
    this.verdictLevel,
    required this.allergyHits,
    required this.analyzedCount,
    required this.totalParsed,
    required this.isFavorite,
    required this.createdAt,
  });

  String get displayTitle {
    final p = productName?.trim();
    final b = brands?.trim();
    if (p != null && p.isNotEmpty && b != null && b.isNotEmpty) {
      return '$b - $p';
    }
    if (p != null && p.isNotEmpty) return p;
    final firstFew = rawText.split(',').take(3).map((e) => e.trim()).join(', ');
    return firstFew.isNotEmpty ? firstFew : 'Scan #$id';
  }

  factory ScanHistoryItem.fromJson(Map<String, dynamic> json) {
    return ScanHistoryItem(
      id: json['id'] as int,
      productName: json['product_name'] as String?,
      brands: json['brands'] as String?,
      barcode: json['barcode'] as String?,
      rawText: json['raw_text'] as String? ?? '',
      compatibilityScore: json['compatibility_score'] as int?,
      verdictLevel: json['verdict_level'] as String?,
      allergyHits: json['allergy_hits'] as int? ?? 0,
      analyzedCount: json['analyzed_count'] as int? ?? 0,
      totalParsed: json['total_parsed'] as int? ?? 0,
      isFavorite: json['is_favorite'] as bool? ?? false,
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

class ComparedProductMetrics {
  final String name;
  final int totalParsed;
  final int analyzedCount;
  final int unmappedCount;
  final int inDomainCount;
  final double inDomainRatio;
  final int compatibilityScore;
  final String verdictLevel;
  final int allergyHitsCount;
  final int avoidHitsCount;
  final int highSignalCount;
  final int moderateHighCount;
  final double nrPeakProbability;
  final double srPeakProbability;
  final Map<String, double> pathwayPeaks;
  final Map<String, int> functionBreakdown;
  final List<String> ingredientsInci;

  const ComparedProductMetrics({
    required this.name,
    required this.totalParsed,
    required this.analyzedCount,
    required this.unmappedCount,
    required this.inDomainCount,
    required this.inDomainRatio,
    required this.compatibilityScore,
    required this.verdictLevel,
    required this.allergyHitsCount,
    required this.avoidHitsCount,
    required this.highSignalCount,
    required this.moderateHighCount,
    required this.nrPeakProbability,
    required this.srPeakProbability,
    required this.pathwayPeaks,
    required this.functionBreakdown,
    required this.ingredientsInci,
  });

  factory ComparedProductMetrics.fromJson(Map<String, dynamic> json) {
    final rawPeaks = json['pathway_peaks'] as Map<String, dynamic>? ?? {};
    final rawFuncs = json['function_breakdown'] as Map<String, dynamic>? ?? {};
    return ComparedProductMetrics(
      name: json['name'] as String? ?? '',
      totalParsed: json['total_parsed'] as int? ?? 0,
      analyzedCount: json['analyzed_count'] as int? ?? 0,
      unmappedCount: json['unmapped_count'] as int? ?? 0,
      inDomainCount: json['in_domain_count'] as int? ?? 0,
      inDomainRatio: (json['in_domain_ratio'] as num?)?.toDouble() ?? 0.0,
      compatibilityScore: json['compatibility_score'] as int? ?? 100,
      verdictLevel: json['verdict_level'] as String? ?? 'suitable',
      allergyHitsCount: json['allergy_hits_count'] as int? ?? 0,
      avoidHitsCount: json['avoid_hits_count'] as int? ?? 0,
      highSignalCount: json['high_signal_count'] as int? ?? 0,
      moderateHighCount: json['moderate_high_count'] as int? ?? 0,
      nrPeakProbability:
          (json['nr_peak_probability'] as num?)?.toDouble() ?? 0.0,
      srPeakProbability:
          (json['sr_peak_probability'] as num?)?.toDouble() ?? 0.0,
      pathwayPeaks: rawPeaks.map((k, v) => MapEntry(k, (v as num).toDouble())),
      functionBreakdown:
          rawFuncs.map((k, v) => MapEntry(k, (v as num).toInt())),
      ingredientsInci: (json['ingredients_inci'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class CompareResponse {
  final ComparedProductMetrics productA;
  final ComparedProductMetrics productB;
  final List<String> sharedIngredients;
  final List<String> onlyAIngredients;
  final List<String> onlyBIngredients;
  final String recommendedPick; // "A" | "B" | "tie"
  final String summaryReasonEn;
  final String summaryReasonTr;

  const CompareResponse({
    required this.productA,
    required this.productB,
    required this.sharedIngredients,
    required this.onlyAIngredients,
    required this.onlyBIngredients,
    required this.recommendedPick,
    required this.summaryReasonEn,
    required this.summaryReasonTr,
  });

  String localizedReason(bool tr) => tr ? summaryReasonTr : summaryReasonEn;

  factory CompareResponse.fromJson(Map<String, dynamic> json) {
    return CompareResponse(
      productA: ComparedProductMetrics.fromJson(
          json['product_a'] as Map<String, dynamic>),
      productB: ComparedProductMetrics.fromJson(
          json['product_b'] as Map<String, dynamic>),
      sharedIngredients: (json['shared_ingredients'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      onlyAIngredients: (json['only_a_ingredients'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      onlyBIngredients: (json['only_b_ingredients'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      recommendedPick: json['recommended_pick'] as String? ?? 'tie',
      summaryReasonEn: json['summary_reason_en'] as String? ?? '',
      summaryReasonTr: json['summary_reason_tr'] as String? ?? '',
    );
  }
}
