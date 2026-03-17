import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../config/app_constants.dart';
import '../models/quality_result.dart';

class QualityGateService {
  Future<QualityResult> check(Uint8List imageBytes) async {
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw const FormatException('Unable to decode image bytes');
    }

    if (decoded.width < AppConstants.minImageSize ||
        decoded.height < AppConstants.minImageSize) {
      return QualityResult.failed(QualityFailReason.tooSmall);
    }

    final analysisImage = _downscaleForAnalysis(decoded, maxSide: 256);
    final grayscale = _grayscalePixels(analysisImage);

    final variance = _laplacianVariance(
      grayscale,
      analysisImage.width,
      analysisImage.height,
    );
    if (variance < AppConstants.blurThreshold) {
      return QualityResult.failed(QualityFailReason.blurry);
    }

    final meanBrightness = _meanBrightness(grayscale);
    if (meanBrightness < AppConstants.minBrightness) {
      return QualityResult.failed(QualityFailReason.tooDark);
    }
    if (meanBrightness > AppConstants.maxBrightness) {
      return QualityResult.failed(QualityFailReason.tooBright);
    }

    final glareRatio = _glareRatio(analysisImage);
    if (glareRatio > AppConstants.glareRatio) {
      return QualityResult.failed(QualityFailReason.glare);
    }

    return const QualityResult.passed();
  }

  img.Image _downscaleForAnalysis(img.Image image, {required int maxSide}) {
    final longest = math.max(image.width, image.height);
    if (longest <= maxSide) {
      return image;
    }

    final scale = maxSide / longest;
    final width = (image.width * scale).round().clamp(1, image.width);
    final height = (image.height * scale).round().clamp(1, image.height);

    return img.copyResize(
      image,
      width: width,
      height: height,
      interpolation: img.Interpolation.average,
    );
  }

  List<int> _grayscalePixels(img.Image image) {
    final grayscale = List<int>.filled(image.width * image.height, 0);
    var index = 0;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final pixel = image.getPixel(x, y);
        final value =
            (0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b).round();
        grayscale[index] = value;
        index++;
      }
    }
    return grayscale;
  }

  double _laplacianVariance(List<int> gray, int width, int height) {
    if (width < 3 || height < 3) {
      return 0;
    }

    var sum = 0.0;
    var sumSquares = 0.0;
    var count = 0;

    for (var y = 1; y < height - 1; y++) {
      for (var x = 1; x < width - 1; x++) {
        final centerIndex = y * width + x;
        final laplacian = gray[centerIndex - 1] +
            gray[centerIndex + 1] +
            gray[centerIndex - width] +
            gray[centerIndex + width] -
            4 * gray[centerIndex];
        final value = laplacian.toDouble();
        sum += value;
        sumSquares += value * value;
        count++;
      }
    }

    if (count == 0) {
      return 0;
    }

    final mean = sum / count;
    return (sumSquares / count) - (mean * mean);
  }

  double _meanBrightness(List<int> gray) {
    if (gray.isEmpty) {
      return 0;
    }
    var sum = 0.0;
    for (final value in gray) {
      sum += value;
    }
    return sum / gray.length;
  }

  double _glareRatio(img.Image image) {
    final total = image.width * image.height;
    if (total == 0) {
      return 0;
    }

    var glareCount = 0;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final pixel = image.getPixel(x, y);
        if (pixel.r > 240 && pixel.g > 240 && pixel.b > 240) {
          glareCount++;
        }
      }
    }

    return glareCount / total;
  }
}
