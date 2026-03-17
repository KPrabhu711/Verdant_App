class DiseaseInfo {
  const DiseaseInfo({
    required this.displayName,
    required this.crop,
    required this.type,
    required this.symptoms,
    required this.causes,
    required this.howToConfirm,
    required this.immediateActions,
    required this.treatment,
    required this.safetyNote,
    required this.prevention,
    required this.whenToEscalate,
    required this.severity,
    required this.seasonRisk,
    required this.isFallback,
  });

  final String displayName;
  final String crop;
  final String type;
  final List<String> symptoms;
  final String causes;
  final String howToConfirm;
  final List<String> immediateActions;
  final TreatmentInfo treatment;
  final String safetyNote;
  final List<String> prevention;
  final String whenToEscalate;
  final String severity;
  final String seasonRisk;
  final bool isFallback;

  factory DiseaseInfo.fromJson(Map<String, dynamic> json) {
    return DiseaseInfo(
      displayName: (json['display_name'] as String?)?.trim().isNotEmpty == true
          ? (json['display_name'] as String).trim()
          : 'Unknown Condition',
      crop: (json['crop'] as String?)?.trim().isNotEmpty == true
          ? (json['crop'] as String).trim()
          : 'general',
      type: (json['type'] as String?)?.trim().isNotEmpty == true
          ? (json['type'] as String).trim()
          : 'disease',
      symptoms: _toStringList(json['symptoms']),
      causes: (json['causes'] as String?)?.trim().isNotEmpty == true
          ? (json['causes'] as String).trim()
          : 'This condition can happen due to multiple environmental or biological reasons.',
      howToConfirm:
          (json['how_to_confirm'] as String?)?.trim().isNotEmpty == true
              ? (json['how_to_confirm'] as String).trim()
              : 'Compare symptoms on multiple leaves and observe for 2-3 days.',
      immediateActions: _toStringList(json['immediate_actions']),
      treatment: TreatmentInfo.fromJson(
        (json['treatment'] as Map<String, dynamic>?) ??
            const <String, dynamic>{},
      ),
      safetyNote: (json['safety_note'] as String?)?.trim().isNotEmpty == true
          ? (json['safety_note'] as String).trim()
          : 'Wear gloves, mask, and eye protection while spraying any input.',
      prevention: _toStringList(json['prevention']),
      whenToEscalate: (json['when_to_escalate'] as String?)
                  ?.trim()
                  .isNotEmpty ==
              true
          ? (json['when_to_escalate'] as String).trim()
          : 'If symptoms spread quickly or yield is at risk, consult a KVK expert.',
      severity: (json['severity'] as String?)?.trim().isNotEmpty == true
          ? (json['severity'] as String).trim().toLowerCase()
          : 'medium',
      seasonRisk: (json['season_risk'] as String?)?.trim().isNotEmpty == true
          ? (json['season_risk'] as String).trim()
          : 'Risk depends on crop stage, weather, and field hygiene.',
      isFallback: false,
    );
  }

  factory DiseaseInfo.fallback({required String displayName, String? detail}) {
    return DiseaseInfo(
      displayName: displayName,
      crop: 'general',
      type: 'disease',
      symptoms: const <String>[
        'Look for unusual spots, discoloration, wilting, or pest activity.',
      ],
      causes: detail ??
          'Detailed expert advice could not be loaded. Weather, pests, nutrient stress, or infection may all be involved.',
      howToConfirm:
          'Check 5-10 plants across the field and compare symptoms on old and new leaves.',
      immediateActions: const <String>[
        'Isolate severely affected leaves or plants where possible.',
        'Avoid over-irrigation and improve field airflow.',
        'Consult your nearest KVK or agriculture officer for exact treatment.',
      ],
      treatment: const TreatmentInfo(
        organic: <String>[
          'Use neem-based or biocontrol options as a first step when suitable.',
        ],
        chemical: null,
      ),
      safetyNote:
          'Follow local agricultural guidance. Wear PPE during any chemical handling.',
      prevention: const <String>[
        'Use healthy seed material and maintain field sanitation.',
        'Scout fields weekly and act early on first symptoms.',
      ],
      whenToEscalate:
          'If spread is rapid, multiple inputs fail, or crop loss risk is high, contact KVK immediately.',
      severity: 'medium',
      seasonRisk:
          'Higher during humid or stressed crop periods; monitor after weather changes.',
      isFallback: true,
    );
  }

  static List<String> _toStringList(dynamic value) {
    if (value is List) {
      return value
          .whereType<dynamic>()
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }
    return const <String>[];
  }
}

class TreatmentInfo {
  const TreatmentInfo({required this.organic, required this.chemical});

  final List<String> organic;
  final ChemicalTreatment? chemical;

  factory TreatmentInfo.fromJson(Map<String, dynamic> json) {
    final organicRaw = json['organic'];
    final organic = organicRaw is List
        ? organicRaw
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList()
        : const <String>[];

    final chemicalRaw = json['chemical'];
    final chemical = chemicalRaw is Map<String, dynamic>
        ? ChemicalTreatment.fromJson(chemicalRaw)
        : null;

    return TreatmentInfo(organic: organic, chemical: chemical);
  }
}

class ChemicalTreatment {
  const ChemicalTreatment({
    required this.activeIngredient,
    required this.formulationType,
    required this.dosage,
  });

  final String activeIngredient;
  final String formulationType;
  final String dosage;

  factory ChemicalTreatment.fromJson(Map<String, dynamic> json) {
    return ChemicalTreatment(
      activeIngredient: (json['active_ingredient'] as String?)?.trim() ??
          'Consult local recommendation',
      formulationType: (json['formulation_type'] as String?)?.trim() ??
          'As advised by agriculture expert',
      dosage:
          (json['dosage'] as String?)?.trim() ?? 'Use label instructions only',
    );
  }
}
