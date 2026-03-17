enum QualityFailReason { tooSmall, blurry, tooDark, tooBright, glare }

class QualityResult {
  const QualityResult({
    required this.passed,
    this.failReason,
    this.userMessage,
    this.retakeTip,
  });

  const QualityResult.passed()
      : passed = true,
        failReason = null,
        userMessage = null,
        retakeTip = null;

  factory QualityResult.failed(QualityFailReason reason) {
    switch (reason) {
      case QualityFailReason.tooSmall:
        return const QualityResult(
          passed: false,
          failReason: QualityFailReason.tooSmall,
          userMessage: 'Image too small. Move closer to the leaf.',
          retakeTip: 'Move closer until one leaf fills most of the frame.',
        );
      case QualityFailReason.blurry:
        return const QualityResult(
          passed: false,
          failReason: QualityFailReason.blurry,
          userMessage:
              'Image is blurry. Hold your phone steady and tap to focus.',
          retakeTip: 'Rest your hand, tap focus on the leaf, then retake.',
        );
      case QualityFailReason.tooDark:
        return const QualityResult(
          passed: false,
          failReason: QualityFailReason.tooDark,
          userMessage: 'Too dark. Move to a well-lit area or turn on flash.',
          retakeTip:
              'Use daylight or flashlight and avoid shadows on the leaf.',
        );
      case QualityFailReason.tooBright:
        return const QualityResult(
          passed: false,
          failReason: QualityFailReason.tooBright,
          userMessage: 'Too bright. Avoid direct sunlight or move to shade.',
          retakeTip: 'Move to partial shade so leaf veins are clearly visible.',
        );
      case QualityFailReason.glare:
        return const QualityResult(
          passed: false,
          failReason: QualityFailReason.glare,
          userMessage:
              'Glare detected. Tilt the leaf slightly to avoid reflections.',
          retakeTip:
              'Change angle so shiny white spots disappear from the leaf.',
        );
    }
  }

  final bool passed;
  final QualityFailReason? failReason;
  final String? userMessage;
  final String? retakeTip;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'passed': passed,
      'failReason': failReason?.name,
      'userMessage': userMessage,
      'retakeTip': retakeTip,
    };
  }

  factory QualityResult.fromMap(Map<String, dynamic> map) {
    final failReasonName = map['failReason'] as String?;
    final reason = failReasonName == null
        ? null
        : QualityFailReason.values.firstWhere(
            (item) => item.name == failReasonName,
            orElse: () => QualityFailReason.blurry,
          );

    return QualityResult(
      passed: (map['passed'] as bool?) ?? false,
      failReason: reason,
      userMessage: map['userMessage'] as String?,
      retakeTip: map['retakeTip'] as String?,
    );
  }
}

extension QualityFailReasonX on QualityFailReason {
  String get title {
    switch (this) {
      case QualityFailReason.tooSmall:
        return 'Image Too Small';
      case QualityFailReason.blurry:
        return 'Image Is Blurry';
      case QualityFailReason.tooDark:
        return 'Image Too Dark';
      case QualityFailReason.tooBright:
        return 'Image Too Bright';
      case QualityFailReason.glare:
        return 'Glare Detected';
    }
  }
}
