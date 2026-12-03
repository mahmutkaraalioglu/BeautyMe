class ShapContribution {
  final String feature;
  final String featureLabel;
  final double value;
  final double shapValue;

  const ShapContribution({
    required this.feature,
    required this.featureLabel,
    required this.value,
    required this.shapValue,
  });

  factory ShapContribution.fromJson(Map<String, dynamic> json) {
    return ShapContribution(
      feature: json['feature'] as String,
      featureLabel: json['feature_label'] as String,
      value: (json['value'] as num).toDouble(),
      shapValue: (json['shap_value'] as num).toDouble(),
    );
  }
}

class PredictionItem {
  final String target;
  final String targetDescription;
  final double probability;
  final String signalLevel;
  final double threshold;
  final double? baseValue;
  final List<ShapContribution> shapContributions;

  const PredictionItem({
    required this.target,
    required this.targetDescription,
    required this.probability,
    required this.signalLevel,
    required this.threshold,
    this.baseValue,
    required this.shapContributions,
  });

  factory PredictionItem.fromJson(Map<String, dynamic> json) {
    final rawShap = json['shap_contributions'] as List<dynamic>? ?? [];
    return PredictionItem(
      target: json['target'] as String,
      targetDescription: json['target_description'] as String,
      probability: (json['probability'] as num).toDouble(),
      signalLevel: json['signal_level'] as String,
      threshold: (json['threshold'] as num).toDouble(),
      baseValue: (json['base_value'] as num?)?.toDouble(),
      shapContributions: rawShap
          .map((e) => ShapContribution.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
