import 'prediction_item.dart';

class RegulatoryInfo {
  final List<String> functions;
  final String euCosingNote;

  const RegulatoryInfo({
    required this.functions,
    required this.euCosingNote,
  });

  factory RegulatoryInfo.fromJson(Map<String, dynamic> json) {
    final rawFuncs = json['functions'] as List<dynamic>? ?? [];
    return RegulatoryInfo(
      functions: rawFuncs.map((e) => e.toString()).toList(),
      euCosingNote: json['eu_cosing_note'] as String? ??
          'No specific annex restrictions recorded.',
    );
  }
}

class ApplicabilityDomainInfo {
  final bool inDomain;
  final double maxTanimotoSimilarity;
  final String confidenceLevel;
  final String? warningMessage;

  const ApplicabilityDomainInfo({
    required this.inDomain,
    required this.maxTanimotoSimilarity,
    required this.confidenceLevel,
    this.warningMessage,
  });

  factory ApplicabilityDomainInfo.fromJson(Map<String, dynamic> json) {
    return ApplicabilityDomainInfo(
      inDomain: json['in_domain'] as bool,
      maxTanimotoSimilarity:
          (json['max_tanimoto_similarity'] as num).toDouble(),
      confidenceLevel: json['confidence_level'] as String,
      warningMessage: json['warning_message'] as String?,
    );
  }
}

class PersonalAlert {
  final String severity; // critical | warning | caution
  final String category; // allergy | avoid_group | skin_type | endocrine
  final String code;
  final String matchedRule;
  final String messageEn;
  final String messageTr;

  const PersonalAlert({
    required this.severity,
    required this.category,
    required this.code,
    required this.matchedRule,
    required this.messageEn,
    required this.messageTr,
  });

  String localizedMessage(bool tr) => tr ? messageTr : messageEn;

  bool get isCritical => severity == 'critical';

  factory PersonalAlert.fromJson(Map<String, dynamic> json) {
    return PersonalAlert(
      severity: json['severity'] as String? ?? 'caution',
      category: json['category'] as String? ?? 'skin_type',
      code: json['code'] as String? ?? '',
      matchedRule: json['matched_rule'] as String? ?? '',
      messageEn: json['message_en'] as String? ?? '',
      messageTr: json['message_tr'] as String? ?? '',
    );
  }
}

class IngredientResult {
  final String inputName;
  final String? inciName;
  final String? casNumber;
  final String status;
  final String? canonicalSmiles;
  final RegulatoryInfo? regulatoryInfo;
  final ApplicabilityDomainInfo? applicabilityDomain;
  final List<PredictionItem> predictions;
  final String? reason;
  final List<PersonalAlert> personalAlerts;

  const IngredientResult({
    required this.inputName,
    this.inciName,
    this.casNumber,
    required this.status,
    this.canonicalSmiles,
    this.regulatoryInfo,
    this.applicabilityDomain,
    required this.predictions,
    this.reason,
    this.personalAlerts = const [],
  });

  bool get isAnalyzed => status == 'analyzed';

  bool get hasPersonalAlerts => personalAlerts.isNotEmpty;

  bool get hasCriticalAllergy =>
      personalAlerts.any((a) => a.severity == 'critical');

  String get displayName => inciName ?? inputName.toUpperCase();

  PredictionItem? get topPrediction =>
      predictions.isNotEmpty ? predictions.first : null;

  factory IngredientResult.fromJson(Map<String, dynamic> json) {
    final rawPreds = json['predictions'] as List<dynamic>? ?? [];
    final rawAlerts = json['personal_alerts'] as List<dynamic>? ?? [];
    return IngredientResult(
      inputName: json['input_name'] as String,
      inciName: json['inci_name'] as String?,
      casNumber: json['cas_number'] as String?,
      status: json['status'] as String,
      canonicalSmiles: json['canonical_smiles'] as String?,
      regulatoryInfo: json['regulatory_info'] != null
          ? RegulatoryInfo.fromJson(
              json['regulatory_info'] as Map<String, dynamic>)
          : null,
      applicabilityDomain: json['applicability_domain'] != null
          ? ApplicabilityDomainInfo.fromJson(
              json['applicability_domain'] as Map<String, dynamic>)
          : null,
      predictions: rawPreds
          .map((e) => PredictionItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      reason: json['reason'] as String?,
      personalAlerts: rawAlerts
          .map((e) => PersonalAlert.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
