# Flutter Integration Guide for Paddy Disease Classifier

## 6.1 `pubspec.yaml` dependencies

```yaml
dependencies:
  tflite_flutter: ^0.10.4
  image: ^4.1.3
  camera: ^0.10.5+9
```

## 6.2 Assets section

```yaml
flutter:
  assets:
    - assets/tflite/paddy_mobilenetv3_int8.tflite
    - assets/tflite/labels.txt
```

## 6.3 Full Dart inference code snippet

```dart
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class Prediction {
  final String label;
  final double confidence;
  Prediction(this.label, this.confidence);
}

class PaddyClassifier {
  static const int inputSize = 224;
  late Interpreter _interpreter;
  late List<String> _labels;

  Future<void> load() async {
    _interpreter = await Interpreter.fromAsset(
      'tflite/paddy_mobilenetv3_int8.tflite',
      options: InterpreterOptions()..threads = 4,
    );

    final labelsRaw = await rootBundle.loadString('assets/tflite/labels.txt');
    _labels = labelsRaw
        .split('
')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  List<List<List<List<double>>>> _preprocess(Uint8List imageBytes) {
    final decoded = img.decodeImage(imageBytes)!;
    final resized = img.copyResize(
      decoded,
      width: inputSize,
      height: inputSize,
      interpolation: img.Interpolation.linear,
    );

    final input = List.generate(
      1,
      (_) => List.generate(
        inputSize,
        (y) => List.generate(
          inputSize,
          (x) {
            final pixel = resized.getPixel(x, y);
            final r = pixel.r.toDouble() / 255.0;
            final g = pixel.g.toDouble() / 255.0;
            final b = pixel.b.toDouble() / 255.0;
            return [r, g, b];
          },
        ),
      ),
    );

    return input;
  }

  Future<Map<String, dynamic>> predict(Uint8List imageBytes) async {
    final input = _preprocess(imageBytes);
    final output = List.generate(1, (_) => List<double>.filled(_labels.length, 0.0));

    _interpreter.run(input, output);
    final probs = output[0];

    final indexed = probs.asMap().entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final top1 = indexed.first;
    final top3 = indexed.take(3).map((entry) {
      return Prediction(_labels[entry.key], entry.value);
    }).toList();

    return {
      'top1': Prediction(_labels[top1.key], top1.value),
      'top3': top3,
      'scores': probs,
    };
  }

  void close() {
    _interpreter.close();
  }
}

/*
Usage in UI:
1) Load model once (e.g., initState)
2) Capture image from camera package
3) Call classifier.predict(bytes)
4) Display top1 + top3 results:

final result = await classifier.predict(bytes);
final top1 = result['top1'] as Prediction;
final top3 = result['top3'] as List<Prediction>;

Text('Top-1: ${top1.label} (${(top1.confidence * 100).toStringAsFixed(1)}%)');
for (final p in top3) {
  Text('${p.label}: ${(p.confidence * 100).toStringAsFixed(1)}%');
}
*/
```

## 6.4 Android `build.gradle` settings

```gradle
android {
    aaptOptions {
        noCompress "tflite"
    }
}
```

## 6.5 Permissions in `AndroidManifest.xml`

```xml
<uses-permission android:name="android.permission.CAMERA"/>
```

## 6.6 Recommended model for production

Use `paddy_mobilenetv3_int8.tflite` for production Flutter apps.

- Smallest model size, easiest to ship and update.
- Fastest on-device inference on most Android phones.
- Usually very close to float32 accuracy; verify on your validation/test set.

Tradeoff summary:
- Float32: best numerical fidelity, largest size, slower inference.
- Dynamic quant: medium size/speed, often minimal accuracy drop.
- INT8: smallest and fastest, potential slight accuracy reduction.
