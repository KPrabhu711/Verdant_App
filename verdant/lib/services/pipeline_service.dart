import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../config/app_constants.dart';
import '../models/classification_result.dart';
import '../models/quality_result.dart';
import 'classifier_service.dart';
import 'image_quality_service.dart';
import 'leaf_localization_service.dart';

enum PipelineStatus { qualityFail, confident }

class PipelineResult {
  const PipelineResult({
    required this.status,
    this.qualityFailReason,
    this.qualityMessage,
    this.classificationResult,
    this.leafCrop,
  });

  factory PipelineResult.qualityFail(QualityResult qualityResult) {
    return PipelineResult(
      status: PipelineStatus.qualityFail,
      qualityFailReason: qualityResult.failReason,
      qualityMessage: qualityResult.userMessage,
      classificationResult: null,
      leafCrop: null,
    );
  }

  factory PipelineResult.confident(
    ClassificationResult classificationResult,
    img.Image leafCrop,
  ) {
    return PipelineResult(
      status: PipelineStatus.confident,
      qualityFailReason: null,
      qualityMessage: null,
      classificationResult: classificationResult,
      leafCrop: leafCrop,
    );
  }

  final PipelineStatus status;
  final QualityFailReason? qualityFailReason;
  final String? qualityMessage;
  final ClassificationResult? classificationResult;
  final img.Image? leafCrop;
}

class PipelineProcessingException implements Exception {
  const PipelineProcessingException();
}

class PipelineService {
  PipelineService({ClassifierService? classifierService})
      : _classifierService = classifierService ?? ClassifierService();

  final ClassifierService _classifierService;

  Future<PipelineResult> run(File imageFile) async {
    await _classifierService.loadModel();

    try {
      var imageBytes = await imageFile.readAsBytes();

      if (imageBytes.lengthInBytes > AppConstants.maxImageSizeBytes) {
        imageBytes = await compute(_resizeLargeImageInBackground, imageBytes);
      }

      final qualityMap = await compute(_runQualityGateInBackground, imageBytes);
      final qualityResult = QualityResult.fromMap(
        qualityMap.map((key, value) => MapEntry(key.toString(), value)),
      );

      if (!qualityResult.passed) {
        return PipelineResult.qualityFail(qualityResult);
      }

      final decodedImage = img.decodeImage(imageBytes);
      if (decodedImage == null) {
        throw const FormatException('Could not decode source image');
      }

      final cropBytes = await compute(_extractLeafCropInBackground, imageBytes);
      final leafCrop = img.decodeImage(cropBytes);
      if (leafCrop == null) {
        throw const FormatException('Could not decode crop image');
      }

      final cropClassification = await _classifierService.classify(
        leafCrop,
        debugContext: 'localized_crop',
      );

      var classificationResult = cropClassification;
      if (AppConstants.runDualInference) {
        final fullImageClassification = await _classifierService.classify(
          decodedImage,
          debugContext: 'full_frame',
        );
        classificationResult = _selectClassificationResult(
          cropClassification,
          fullImageClassification,
        );
      }

      return PipelineResult.confident(classificationResult, leafCrop);
    } catch (_) {
      throw const PipelineProcessingException();
    }
  }

  void dispose() {
    _classifierService.dispose();
  }

  ClassificationResult _selectClassificationResult(
    ClassificationResult localizedCropResult,
    ClassificationResult fullImageResult,
  ) {
    final cropConfidence = localizedCropResult.topConfidence ?? 0;
    final fullConfidence = fullImageResult.topConfidence ?? 0;

    if (fullConfidence >=
        cropConfidence + AppConstants.fullImageOverrideMargin) {
      if (kDebugMode) {
        debugPrint(
          'Pipeline selected full_frame result '
          '(${(fullConfidence * 100).toStringAsFixed(1)}% vs '
          '${(cropConfidence * 100).toStringAsFixed(1)}%).',
        );
      }
      return fullImageResult;
    }

    if (kDebugMode) {
      debugPrint(
        'Pipeline selected localized_crop result '
        '(${(cropConfidence * 100).toStringAsFixed(1)}% vs '
        '${(fullConfidence * 100).toStringAsFixed(1)}%).',
      );
    }

    return localizedCropResult;
  }
}

Future<Map<String, dynamic>> _runQualityGateInBackground(
  Uint8List imageBytes,
) async {
  final qualityGate = QualityGateService();
  final result = await qualityGate.check(imageBytes);
  return result.toMap();
}

Future<Uint8List> _extractLeafCropInBackground(Uint8List imageBytes) async {
  final decoded = img.decodeImage(imageBytes);
  if (decoded == null) {
    throw const FormatException('Unable to decode image for localization');
  }

  final localizationService = LeafLocalizationService();
  final crop = await localizationService.extractLeafCrop(decoded);
  return Uint8List.fromList(img.encodePng(crop));
}

Uint8List _resizeLargeImageInBackground(Uint8List imageBytes) {
  final decoded = img.decodeImage(imageBytes);
  if (decoded == null) {
    throw const FormatException('Unable to decode image for resize');
  }

  final longest = math.max(decoded.width, decoded.height);
  if (longest <= AppConstants.maxImageLongSide) {
    return imageBytes;
  }

  final scale = AppConstants.maxImageLongSide / longest;
  final width = math.max(1, (decoded.width * scale).round());
  final height = math.max(1, (decoded.height * scale).round());
  final resized = img.copyResize(
    decoded,
    width: width,
    height: height,
    interpolation: img.Interpolation.linear,
  );

  return Uint8List.fromList(img.encodeJpg(resized, quality: 92));
}
