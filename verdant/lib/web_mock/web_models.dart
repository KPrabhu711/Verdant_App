import 'dart:typed_data';

import '../models/classification_result.dart';
import '../models/disease_info.dart';
import '../models/quality_result.dart';

enum WebCaptureSource { camera, gallery }

enum DemoOutcome { auto, qualityFail, confident }

class WebCaptureArgs {
  const WebCaptureArgs({
    required this.source,
    required this.outcome,
  });

  final WebCaptureSource source;
  final DemoOutcome outcome;
}

class WebProcessingArgs {
  const WebProcessingArgs({
    required this.source,
    required this.outcome,
    this.imageBytes,
  });

  final WebCaptureSource source;
  final DemoOutcome outcome;
  final Uint8List? imageBytes;
}

class WebQualityFailArgs {
  const WebQualityFailArgs({
    required this.qualityResult,
    required this.source,
    required this.outcome,
  });

  final QualityResult qualityResult;
  final WebCaptureSource source;
  final DemoOutcome outcome;
}

class WebResultsArgs {
  const WebResultsArgs({
    required this.classificationResult,
    required this.diseaseInfo,
    required this.source,
    required this.outcome,
    this.imageBytes,
  });

  final ClassificationResult classificationResult;
  final DiseaseInfo diseaseInfo;
  final WebCaptureSource source;
  final DemoOutcome outcome;
  final Uint8List? imageBytes;
}
