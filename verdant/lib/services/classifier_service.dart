import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../config/app_constants.dart';
import '../models/classification_result.dart';

class ModelLoadException implements Exception {
  const ModelLoadException({
    required this.userMessage,
    required this.debugCause,
  });

  final String userMessage;
  final String debugCause;

  @override
  String toString() {
    return 'ModelLoadException($debugCause)';
  }
}

class ClassifierService {
  Uint8List? _modelBytes;
  Map<int, String> _indexToLabel = const <int, String>{};
  bool _loaded = false;

  Future<void> loadModel() async {
    if (_loaded) {
      return;
    }

    try {
      final modelData = await rootBundle.load(AppConstants.modelPath);
      _modelBytes = modelData.buffer.asUint8List();

      final bytes = _modelBytes!;
      final hasTfliteIdentifier = bytes.lengthInBytes >= 8 &&
          String.fromCharCodes(bytes.sublist(4, 8)) == 'TFL3';
      if (!hasTfliteIdentifier) {
        throw const FormatException(
          'Model file is not a valid TFLite flatbuffer (missing TFL3 header).',
        );
      }

      final validationInterpreter = Interpreter.fromBuffer(_modelBytes!);
      validationInterpreter.close();

      final labelMapRaw = await rootBundle.loadString(
        AppConstants.labelMapPath,
      );
      final decoded = jsonDecode(labelMapRaw);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('label_map.json must be a JSON object');
      }

      _indexToLabel = _parseIndexLabelMap(decoded);
      if (_indexToLabel.isEmpty) {
        throw const FormatException('label_map.json has no labels');
      }

      _loaded = true;
    } catch (error, stackTrace) {
      final debugCause = error.toString();
      debugPrint('Classifier model load failed: $debugCause');
      debugPrintStack(stackTrace: stackTrace);

      throw ModelLoadException(
        userMessage: _friendlyModelLoadMessage(debugCause),
        debugCause: debugCause,
      );
    }
  }

  Future<ClassificationResult> classify(
    img.Image cropImage, {
    String debugContext = 'image',
  }) async {
    if (!_loaded || _modelBytes == null) {
      await loadModel();
    }

    final encodedCrop = Uint8List.fromList(img.encodePng(cropImage));
    final payload = <String, dynamic>{
      'modelBytes': _modelBytes!,
      'indexToLabel': _indexToLabel,
      'imageBytes': encodedCrop,
      'inputSize': AppConstants.inputSize,
      'confidenceThreshold': AppConstants.confidenceThreshold,
      'marginThreshold': AppConstants.marginThreshold,
      'debugContext': debugContext,
    };

    final rawResult = await compute(_classifyInBackground, payload);
    final top3Raw = (rawResult['top3'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (item) => TopPrediction.fromMap(
            item.map((key, value) => MapEntry(key.toString(), value)),
          ),
        )
        .toList();

    final result = ClassificationResult.confident(
      topLabel: (rawResult['topLabel'] as String?) ?? 'unknown',
      displayName: (rawResult['displayName'] as String?) ?? 'Unknown',
      topConfidence: (rawResult['topConfidence'] as num?)?.toDouble() ?? 0,
      top3: top3Raw,
    );

    if (kDebugMode) {
      final top3Debug = result.top3
          .map(
            (item) =>
                '${item.label}:${(item.confidence * 100).toStringAsFixed(1)}%',
          )
          .join(', ');
      debugPrint('Inference[$debugContext] => $top3Debug');
    }

    return result;
  }

  void dispose() {
    _modelBytes = null;
    _indexToLabel = const <int, String>{};
    _loaded = false;
  }

  Map<int, String> _parseIndexLabelMap(Map<String, dynamic> jsonMap) {
    final valuesAreInt = jsonMap.values.every((value) => value is int);
    if (valuesAreInt) {
      final output = <int, String>{};
      for (final entry in jsonMap.entries) {
        output[entry.value as int] = _normalizeLabel(entry.key);
      }
      return output;
    }

    final output = <int, String>{};
    for (final entry in jsonMap.entries) {
      final index = int.tryParse(entry.key);
      if (index == null) {
        continue;
      }
      output[index] = _normalizeLabel(entry.value.toString());
    }
    return output;
  }
}

Future<Map<String, dynamic>> _classifyInBackground(
  Map<String, dynamic> payload,
) async {
  final modelBytes = payload['modelBytes'] as Uint8List;
  final imageBytes = payload['imageBytes'] as Uint8List;
  final inputSize = (payload['inputSize'] as num).toInt();
  final confidenceThreshold =
      (payload['confidenceThreshold'] as num).toDouble();
  final marginThreshold = (payload['marginThreshold'] as num).toDouble();

  final indexMapRaw = payload['indexToLabel'] as Map<dynamic, dynamic>;
  final indexToLabel = <int, String>{};
  for (final entry in indexMapRaw.entries) {
    final key = entry.key;
    final index = key is int ? key : int.tryParse(key.toString());
    if (index == null) {
      continue;
    }
    indexToLabel[index] = entry.value.toString();
  }

  final decoded = img.decodeImage(imageBytes);
  if (decoded == null) {
    throw const FormatException('Unable to decode crop image');
  }

  final resized = img.copyResize(
    decoded,
    width: inputSize,
    height: inputSize,
    interpolation: img.Interpolation.average,
  );

  final input = List.generate(
    1,
    (_) => List.generate(
      inputSize,
      (y) => List.generate(inputSize, (x) {
        final pixel = resized.getPixel(x, y);
        return <double>[
          pixel.r / 255.0,
          pixel.g / 255.0,
          pixel.b / 255.0,
        ];
      }, growable: false),
      growable: false,
    ),
    growable: false,
  );

  final interpreter = Interpreter.fromBuffer(modelBytes);
  try {
    final outputShape = interpreter.getOutputTensor(0).shape;
    final classes = outputShape.isNotEmpty
        ? outputShape.last
        : math.max(1, indexToLabel.length);
    final output = List.generate(
      1,
      (_) => List<double>.filled(classes, 0),
      growable: false,
    );

    interpreter.run(input, output);
    final rawOutput = output.first;
    final probabilities = _ensureProbabilities(rawOutput);

    final scored = <MapEntry<int, double>>[];
    for (var i = 0; i < probabilities.length; i++) {
      scored.add(MapEntry(i, probabilities[i]));
    }
    scored.sort((a, b) => b.value.compareTo(a.value));

    final top3 = scored.take(math.min(3, scored.length)).map((entry) {
      final label = indexToLabel[entry.key] ?? 'unknown_${entry.key}';
      final normalized = _normalizeLabel(label);
      return <String, dynamic>{
        'label': normalized,
        'displayName': _toDisplayName(normalized),
        'confidence': entry.value,
      };
    }).toList();

    final p1 = scored.isNotEmpty ? scored.first.value : 0.0;
    final p2 = scored.length > 1 ? scored[1].value : 0.0;
    final lowConfidence =
        p1 < confidenceThreshold || (p1 - p2) < marginThreshold;

    var chosenRank = 0;
    if (lowConfidence && scored.length > 1) {
      final nearTie = (p1 - p2) <= 0.05;
      chosenRank = nearTie ? 1 : 0;
    }

    final chosenPrediction = scored[chosenRank];
    final topLabelRaw = indexToLabel[chosenPrediction.key] ?? 'unknown';
    final topLabel = _normalizeLabel(topLabelRaw);
    final topConfidence = chosenPrediction.value;

    return <String, dynamic>{
      'isConfident': true,
      'topLabel': topLabel,
      'displayName': _toDisplayName(topLabel),
      'topConfidence': topConfidence,
      'top3': top3,
    };
  } finally {
    interpreter.close();
  }
}

List<double> _ensureProbabilities(List<double> raw) {
  if (raw.isEmpty) {
    return List<double>.empty(growable: false);
  }

  var minValue = raw.first;
  var maxValue = raw.first;
  var sum = 0.0;

  for (final value in raw) {
    if (value < minValue) {
      minValue = value;
    }
    if (value > maxValue) {
      maxValue = value;
    }
    sum += value;
  }

  final looksLikeProbabilities =
      minValue >= 0.0 && maxValue <= 1.0 && (sum - 1.0).abs() <= 1e-3;
  if (looksLikeProbabilities) {
    return raw;
  }

  final expValues = List<double>.filled(raw.length, 0.0, growable: false);
  var expSum = 0.0;
  for (var i = 0; i < raw.length; i++) {
    final value = math.exp(raw[i] - maxValue);
    expValues[i] = value;
    expSum += value;
  }

  if (expSum <= 0 || expSum.isNaN || expSum.isInfinite) {
    return List<double>.filled(raw.length, 0.0, growable: false);
  }

  return expValues.map((value) => value / expSum).toList(growable: false);
}

String _normalizeLabel(String raw) {
  final lower = raw.toLowerCase();
  final withUnderscores = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  final compact = withUnderscores.replaceAll(RegExp(r'_+'), '_');
  return compact.replaceAll(RegExp(r'^_|_$'), '');
}

String _toDisplayName(String label) {
  const riceDisplayNameOverrides = <String, String>{
    'bacterial_leaf_blight': 'Rice Bacterial Leaf Blight',
    'brown_spot': 'Rice Brown Spot',
    'healthy': 'Healthy Rice Leaf',
    'leaf_blast': 'Rice Leaf Blast',
    'leaf_scald': 'Rice Leaf Scald',
    'narrow_brown_spot': 'Rice Narrow Brown Spot',
    'neck_blast': 'Rice Neck Blast',
    'rice_hispa': 'Rice Hispa',
    'sheath_blight': 'Rice Sheath Blight',
    'tungro': 'Rice Tungro',
  };

  final override = riceDisplayNameOverrides[label];
  if (override != null) {
    return override;
  }

  final words = label.split('_').where((word) => word.isNotEmpty);
  return words.map((word) {
    if (word.length == 1) {
      return word.toUpperCase();
    }
    return '${word[0].toUpperCase()}${word.substring(1)}';
  }).join(' ');
}

String _friendlyModelLoadMessage(String rawError) {
  final lower = rawError.toLowerCase();

  if (lower.contains('unable to load asset') || lower.contains('asset')) {
    return 'Model file is missing from app assets. Rebuild the app with the model in assets/models.';
  }

  if (lower.contains('label_map') || lower.contains('json')) {
    return 'Label map could not be read. Check assets/data/label_map.json and rebuild.';
  }

  if (lower.contains('op') ||
      lower.contains('resolver') ||
      lower.contains('interpreter') ||
      lower.contains('tensor')) {
    return 'Model appears incompatible with this TensorFlow Lite runtime. Re-export a float32 TFLite model with builtin ops only.';
  }

  return 'Model could not be loaded. Ensure you are running on Android API 26+ and rebuild after copying model assets.';
}
