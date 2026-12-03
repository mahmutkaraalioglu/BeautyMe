import 'ingredient_result.dart';

class PersonalizedHighlight {
  final String severity;
  final String messageEn;
  final String messageTr;

  const PersonalizedHighlight({
    required this.severity,
    required this.messageEn,
    required this.messageTr,
  });

  String localized(bool tr) => tr ? messageTr : messageEn;

  factory PersonalizedHighlight.fromJson(Map<String, dynamic> json) {
    return PersonalizedHighlight(
      severity: json['severity'] as String? ?? 'info',
      messageEn: json['message_en'] as String? ?? '',
      messageTr: json['message_tr'] as String? ?? '',
    );
  }
}

class PersonalizedSummary {
  final bool profileActive;
  final String skinType;
  final int compatibilityScore;
  final String verdictLevel; // suitable | caution | avoid
  final int allergyHitsCount;
  final int avoidHitsCount;
  final int skinConcernHitsCount;
  final List<PersonalizedHighlight> highlights;

  const PersonalizedSummary({
    required this.profileActive,
    required this.skinType,
    required this.compatibilityScore,
    required this.verdictLevel,
    required this.allergyHitsCount,
    required this.avoidHitsCount,
    required this.skinConcernHitsCount,
    required this.highlights,
  });

  factory PersonalizedSummary.fromJson(Map<String, dynamic> json) {
    final rawHighlights = json['highlights'] as List<dynamic>? ?? [];
    return PersonalizedSummary(
      profileActive: json['profile_active'] as bool? ?? false,
      skinType: json['skin_type'] as String? ?? 'normal',
      compatibilityScore: json['compatibility_score'] as int? ?? 100,
      verdictLevel: json['verdict_level'] as String? ?? 'suitable',
      allergyHitsCount: json['allergy_hits_count'] as int? ?? 0,
      avoidHitsCount: json['avoid_hits_count'] as int? ?? 0,
      skinConcernHitsCount: json['skin_concern_hits_count'] as int? ?? 0,
      highlights: rawHighlights
          .map((e) => PersonalizedHighlight.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AnalyzeSummary {
  final int totalParsed;
  final int analyzedCount;
  final int unmappedCount;
  final String disclaimer;
  final PersonalizedSummary? personalized;
  final Map<String, int> functionBreakdown;
  final Map<String, double> pathwayPeaks;
  final int? scanId;

  const AnalyzeSummary({
    required this.totalParsed,
    required this.analyzedCount,
    required this.unmappedCount,
    required this.disclaimer,
    this.personalized,
    this.functionBreakdown = const {},
    this.pathwayPeaks = const {},
    this.scanId,
  });

  factory AnalyzeSummary.fromJson(Map<String, dynamic> json) {
    final rawBreakdown =
        json['function_breakdown'] as Map<String, dynamic>? ?? {};
    final rawPeaks = json['pathway_peaks'] as Map<String, dynamic>? ?? {};

    return AnalyzeSummary(
      totalParsed: json['total_parsed'] as int,
      analyzedCount: json['analyzed_count'] as int,
      unmappedCount: json['unmapped_count'] as int,
      disclaimer: json['disclaimer'] as String,
      personalized: json['personalized'] != null
          ? PersonalizedSummary.fromJson(
              json['personalized'] as Map<String, dynamic>)
          : null,
      functionBreakdown:
          rawBreakdown.map((k, v) => MapEntry(k, (v as num).toInt())),
      pathwayPeaks: rawPeaks.map((k, v) => MapEntry(k, (v as num).toDouble())),
      scanId: json['scan_id'] as int?,
    );
  }
}

class AnalyzeResponse {
  final AnalyzeSummary summary;
  final List<IngredientResult> ingredients;

  const AnalyzeResponse({
    required this.summary,
    required this.ingredients,
  });

  factory AnalyzeResponse.fromJson(Map<String, dynamic> json) {
    final rawList = json['ingredients'] as List<dynamic>? ?? [];
    return AnalyzeResponse(
      summary: AnalyzeSummary.fromJson(json['summary'] as Map<String, dynamic>),
      ingredients: rawList
          .map((e) => IngredientResult.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class IngredientSearchItem {
  final String inciName;
  final String? casNumber;
  final bool hasStructure;

  const IngredientSearchItem({
    required this.inciName,
    this.casNumber,
    required this.hasStructure,
  });

  factory IngredientSearchItem.fromJson(Map<String, dynamic> json) {
    return IngredientSearchItem(
      inciName: json['inci_name'] as String,
      casNumber: json['cas_number'] as String?,
      hasStructure: json['has_structure'] as bool,
    );
  }
}
