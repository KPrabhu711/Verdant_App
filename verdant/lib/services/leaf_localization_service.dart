import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class LeafLocalizationService {
  Future<img.Image> extractLeafCrop(img.Image sourceImage) async {
    final resized = _resizeLongestSide(sourceImage, 512);
    final width = resized.width;
    final height = resized.height;

    final mask = _buildGreenMask(resized);
    var cleaned = _erode(mask, width, height, kernelSize: 3);
    cleaned = _dilate(cleaned, width, height, kernelSize: 5);
    cleaned = _dilate(cleaned, width, height, kernelSize: 5);

    final largest = _findLargestComponent(cleaned, width, height);
    final imageArea = width * height;

    _BoundingBox box;
    if (largest == null || (largest.pixels / imageArea) < 0.05) {
      box = _centerCropBox(width, height, fraction: 0.60);
    } else {
      box = largest;
    }

    box = _padBoundingBox(box, width, height, paddingFraction: 0.10);

    final crop = img.copyCrop(
      resized,
      x: box.left,
      y: box.top,
      width: box.width,
      height: box.height,
    );

    return img.copyResize(
      crop,
      width: 224,
      height: 224,
      interpolation: img.Interpolation.linear,
    );
  }

  img.Image _resizeLongestSide(img.Image image, int longestSide) {
    final currentLongest = math.max(image.width, image.height);
    if (currentLongest <= longestSide) {
      return image;
    }

    final scale = longestSide / currentLongest;
    final newWidth = math.max(1, (image.width * scale).round());
    final newHeight = math.max(1, (image.height * scale).round());

    return img.copyResize(
      image,
      width: newWidth,
      height: newHeight,
      interpolation: img.Interpolation.linear,
    );
  }

  Uint8List _buildGreenMask(img.Image image) {
    final mask = Uint8List(image.width * image.height);
    var index = 0;

    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final pixel = image.getPixel(x, y);
        final hsv = _rgbToHsv(
          pixel.r.toInt(),
          pixel.g.toInt(),
          pixel.b.toInt(),
        );
        final isGreen = hsv.h >= 35 &&
            hsv.h <= 165 &&
            hsv.s > 0.20 &&
            hsv.v >= 0.10 &&
            hsv.v <= 0.92;
        mask[index] = isGreen ? 1 : 0;
        index++;
      }
    }

    return mask;
  }

  Uint8List _erode(
    Uint8List mask,
    int width,
    int height, {
    required int kernelSize,
  }) {
    final output = Uint8List(mask.length);
    final radius = kernelSize ~/ 2;

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        var keep = 1;
        for (var ky = -radius; ky <= radius && keep == 1; ky++) {
          for (var kx = -radius; kx <= radius; kx++) {
            final nx = x + kx;
            final ny = y + ky;
            if (nx < 0 || ny < 0 || nx >= width || ny >= height) {
              keep = 0;
              break;
            }
            if (mask[ny * width + nx] == 0) {
              keep = 0;
              break;
            }
          }
        }
        output[y * width + x] = keep;
      }
    }

    return output;
  }

  Uint8List _dilate(
    Uint8List mask,
    int width,
    int height, {
    required int kernelSize,
  }) {
    final output = Uint8List(mask.length);
    final radius = kernelSize ~/ 2;

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        var value = 0;
        for (var ky = -radius; ky <= radius && value == 0; ky++) {
          for (var kx = -radius; kx <= radius; kx++) {
            final nx = x + kx;
            final ny = y + ky;
            if (nx < 0 || ny < 0 || nx >= width || ny >= height) {
              continue;
            }
            if (mask[ny * width + nx] == 1) {
              value = 1;
              break;
            }
          }
        }
        output[y * width + x] = value;
      }
    }

    return output;
  }

  _BoundingBox? _findLargestComponent(Uint8List mask, int width, int height) {
    final visited = Uint8List(mask.length);
    _BoundingBox? best;

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final index = y * width + x;
        if (mask[index] == 0 || visited[index] == 1) {
          continue;
        }

        final component = _floodFill(mask, visited, width, height, x, y);
        if (best == null || component.pixels > best.pixels) {
          best = component;
        }
      }
    }

    return best;
  }

  _BoundingBox _floodFill(
    Uint8List mask,
    Uint8List visited,
    int width,
    int height,
    int startX,
    int startY,
  ) {
    final queue = ListQueue<int>();
    final startIndex = startY * width + startX;
    queue.add(startIndex);
    visited[startIndex] = 1;

    var minX = startX;
    var maxX = startX;
    var minY = startY;
    var maxY = startY;
    var pixels = 0;

    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      final x = current % width;
      final y = current ~/ width;
      pixels++;

      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;

      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          if (dx == 0 && dy == 0) {
            continue;
          }

          final nx = x + dx;
          final ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= width || ny >= height) {
            continue;
          }

          final neighborIndex = ny * width + nx;
          if (visited[neighborIndex] == 1 || mask[neighborIndex] == 0) {
            continue;
          }

          visited[neighborIndex] = 1;
          queue.add(neighborIndex);
        }
      }
    }

    return _BoundingBox(
      left: minX,
      top: minY,
      right: maxX,
      bottom: maxY,
      pixels: pixels,
    );
  }

  _BoundingBox _centerCropBox(
    int width,
    int height, {
    required double fraction,
  }) {
    final cropWidth = math.max(1, (width * fraction).round());
    final cropHeight = math.max(1, (height * fraction).round());
    final left = ((width - cropWidth) / 2).round();
    final top = ((height - cropHeight) / 2).round();

    return _BoundingBox(
      left: left,
      top: top,
      right: left + cropWidth - 1,
      bottom: top + cropHeight - 1,
      pixels: cropWidth * cropHeight,
    );
  }

  _BoundingBox _padBoundingBox(
    _BoundingBox box,
    int maxWidth,
    int maxHeight, {
    required double paddingFraction,
  }) {
    final padX = (box.width * paddingFraction).round();
    final padY = (box.height * paddingFraction).round();

    final left = math.max(0, box.left - padX);
    final top = math.max(0, box.top - padY);
    final right = math.min(maxWidth - 1, box.right + padX);
    final bottom = math.min(maxHeight - 1, box.bottom + padY);

    return _BoundingBox(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      pixels: box.pixels,
    );
  }

  ({double h, double s, double v}) _rgbToHsv(int r, int g, int b) {
    final rd = r / 255.0;
    final gd = g / 255.0;
    final bd = b / 255.0;

    final maxVal = math.max(rd, math.max(gd, bd));
    final minVal = math.min(rd, math.min(gd, bd));
    final delta = maxVal - minVal;

    var h = 0.0;
    if (delta != 0) {
      if (maxVal == rd) {
        h = 60 * (((gd - bd) / delta) % 6);
      } else if (maxVal == gd) {
        h = 60 * (((bd - rd) / delta) + 2);
      } else {
        h = 60 * (((rd - gd) / delta) + 4);
      }
      if (h < 0) {
        h += 360;
      }
    }

    final s = maxVal == 0 ? 0.0 : delta / maxVal;
    final v = maxVal;
    return (h: h, s: s, v: v);
  }
}

class _BoundingBox {
  const _BoundingBox({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.pixels,
  });

  final int left;
  final int top;
  final int right;
  final int bottom;
  final int pixels;

  int get width => right - left + 1;
  int get height => bottom - top + 1;
}
