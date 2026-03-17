class TopPrediction {
  const TopPrediction({
    required this.label,
    required this.displayName,
    required this.confidence,
  });

  final String label;
  final String displayName;
  final double confidence;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'label': label,
      'displayName': displayName,
      'confidence': confidence,
    };
  }

  factory TopPrediction.fromMap(Map<String, dynamic> map) {
    return TopPrediction(
      label: (map['label'] as String?) ?? 'unknown',
      displayName: (map['displayName'] as String?) ?? 'Unknown',
      confidence: (map['confidence'] as num?)?.toDouble() ?? 0,
    );
  }
}

class ClassificationResult {
  const ClassificationResult({
    required this.isConfident,
    required this.top3,
    this.topLabel,
    this.displayName,
    this.topConfidence,
  });

  factory ClassificationResult.confident({
    required String topLabel,
    required String displayName,
    required double topConfidence,
    required List<TopPrediction> top3,
  }) {
    return ClassificationResult(
      isConfident: true,
      topLabel: topLabel,
      displayName: displayName,
      topConfidence: topConfidence,
      top3: top3,
    );
  }

  final bool isConfident;
  final String? topLabel;
  final String? displayName;
  final double? topConfidence;
  final List<TopPrediction> top3;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'isConfident': isConfident,
      'topLabel': topLabel,
      'displayName': displayName,
      'topConfidence': topConfidence,
      'top3': top3.map((item) => item.toMap()).toList(),
    };
  }

  factory ClassificationResult.fromMap(Map<String, dynamic> map) {
    final top3Raw = map['top3'] as List<dynamic>?;
    final top3 = top3Raw
            ?.whereType<Map<String, dynamic>>()
            .map(TopPrediction.fromMap)
            .toList() ??
        const <TopPrediction>[];

    return ClassificationResult(
      isConfident: (map['isConfident'] as bool?) ?? false,
      topLabel: map['topLabel'] as String?,
      displayName: map['displayName'] as String?,
      topConfidence: (map['topConfidence'] as num?)?.toDouble(),
      top3: top3,
    );
  }
}
