import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/features/document_scanner/domain/services/document_edge_detector.dart';

/// Renders a synthetic camera-like scene: textured background, a paper
/// quadrilateral with text lines, illumination gradient and sensor noise.
Uint8List renderScene({
  required int w,
  required int h,
  required List<List<double>> quad, // normalized TL, TR, BR, BL
  int paper = 235,
  int background = 70,
  int textureAmp = 25,
  int noiseAmp = 6,
  bool withText = true,
  bool shadowGradient = false,
  int seed = 1,
}) {
  final rnd = math.Random(seed);
  final out = Uint8List(w * h);
  final pts = quad.map((p) => [p[0] * (w - 1), p[1] * (h - 1)]).toList();

  bool inside(double x, double y) {
    bool c = false;
    for (int i = 0, j = 3; i < 4; j = i++) {
      final xi = pts[i][0], yi = pts[i][1], xj = pts[j][0], yj = pts[j][1];
      if (((yi > y) != (yj > y)) &&
          (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) {
        c = !c;
      }
    }
    return c;
  }

  // Bilinear coordinates in the paper for text placement (approximate).
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      double v;
      if (inside(x + 0.5, y + 0.5)) {
        v = paper.toDouble();
        if (withText) {
          // Horizontal-ish text bands relative to the quad's local frame.
          final u = (y - pts[0][1]) / (pts[3][1] - pts[0][1]);
          final lx = (x - pts[0][0]) / (pts[1][0] - pts[0][0]);
          final band = (u * 40).floor();
          if (u > 0.12 && u < 0.88 && lx > 0.12 && lx < 0.85 && band.isEven) {
            if ((x * 7 + y * 3) % 11 < 6) v = 40;
          }
        }
      } else {
        // Wood-like texture
        v = background +
            textureAmp * math.sin(x * 0.21 + math.sin(y * 0.05) * 3) +
            (textureAmp / 2) * math.sin(y * 0.9);
      }
      if (shadowGradient) v *= 0.75 + 0.25 * (x / w);
      v += (rnd.nextDouble() * 2 - 1) * noiseAmp;
      out[y * w + x] = v.round().clamp(0, 255);
    }
  }
  return out;
}

void expectCornersNear(DetectedQuad q, List<List<double>> expected, double tol) {
  final got = [
    [q.tlX, q.tlY],
    [q.trX, q.trY],
    [q.brX, q.brY],
    [q.blX, q.blY],
  ];
  for (int i = 0; i < 4; i++) {
    final dx = got[i][0] - expected[i][0];
    final dy = got[i][1] - expected[i][1];
    final d = math.sqrt(dx * dx + dy * dy);
    expect(d, lessThan(tol), reason: 'corner $i got ${got[i]} expected ${expected[i]}');
  }
}

void main() {
  const w = 240, h = 320;

  test('detects perspective paper on textured dark desk', () {
    final quad = [
      [0.18, 0.14],
      [0.82, 0.18],
      [0.88, 0.86],
      [0.12, 0.82],
    ];
    final img = renderScene(w: w, h: h, quad: quad);
    final r = DocumentEdgeDetector.detect(img, w, h);
    expect(r, isNotNull);
    expectCornersNear(r!, quad, 0.012);
    expect(r.confidence, greaterThan(0.75));
  });

  test('detects white paper on light desk (low contrast)', () {
    final quad = [
      [0.15, 0.12],
      [0.86, 0.10],
      [0.84, 0.90],
      [0.17, 0.88],
    ];
    final img = renderScene(
      w: w,
      h: h,
      quad: quad,
      paper: 230,
      background: 200,
      textureAmp: 4,
      noiseAmp: 4,
    );
    final r = DocumentEdgeDetector.detect(img, w, h);
    expect(r, isNotNull);
    expectCornersNear(r!, quad, 0.012);
  });

  test('detects strongly rotated document with shadow gradient', () {
    // ~25° rotation
    final quad = [
      [0.35, 0.10],
      [0.90, 0.32],
      [0.65, 0.92],
      [0.10, 0.70],
    ];
    final img = renderScene(w: w, h: h, quad: quad, shadowGradient: true, seed: 7);
    final r = DocumentEdgeDetector.detect(img, w, h);
    expect(r, isNotNull);
    expectCornersNear(r!, quad, 0.015);
  });

  test('rejects scenes with no document', () {
    final rnd = math.Random(3);
    final img = Uint8List(w * h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        img[y * w + x] = (90 +
                30 * math.sin(x * 0.21 + math.sin(y * 0.05) * 3) +
                15 * math.sin(y * 0.9) +
                rnd.nextInt(10))
            .round()
            .clamp(0, 255);
      }
    }
    expect(DocumentEdgeDetector.detect(img, w, h), isNull);

    final flat = Uint8List(w * h)..fillRange(0, w * h, 128);
    expect(DocumentEdgeDetector.detect(flat, w, h), isNull);
  });

  test('prepareFrame rotates sensor-landscape frames to portrait', () {
    // 400x300 landscape frame, bright top-left block
    const sw = 400, sh = 300;
    final bytes = Uint8List(sw * sh);
    for (int y = 0; y < 100; y++) {
      for (int x = 0; x < 100; x++) {
        bytes[y * sw + x] = 255;
      }
    }
    final f = DocumentEdgeDetector.prepareFrame(
      bytes: bytes,
      width: sw,
      height: sh,
      rowStride: sw,
      rotation: 90,
      targetLongSide: 200,
    );
    expect(f.width, 150);
    expect(f.height, 200);
    // After 90° CW rotation the top-left block ends up top-right.
    expect(f.data[5 * f.width + (f.width - 5)], 255);
    expect(f.data[5 * f.width + 5], 0);
  });

  test('handles clutter objects and a thumb over one corner', () {
    final quad = [
      [0.20, 0.16],
      [0.80, 0.14],
      [0.84, 0.84],
      [0.16, 0.86],
    ];
    final img = renderScene(w: w, h: h, quad: quad, seed: 11);
    // Dark phone-like object on the desk (top-right, outside paper)
    for (int y = 4; y < 40; y++) {
      for (int x = 170; x < 236; x++) {
        img[y * w + x] = 20;
      }
    }
    // Pen: thin bright diagonal line across the desk
    for (int t = 0; t < 120; t++) {
      final x = 5 + t ~/ 3, y = 200 + t;
      if (y < h && x < w) {
        img[y * w + x] = 250;
        if (x + 1 < w) img[y * w + x + 1] = 250;
      }
    }
    // Skin-tone thumb occluding the bottom-left corner area
    final cx = 0.16 * (w - 1), cy = 0.86 * (h - 1);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final dx = x - cx, dy = (y - cy) * 0.7;
        if (dx * dx + dy * dy < 14 * 14) img[y * w + x] = 150;
      }
    }
    final r = DocumentEdgeDetector.detect(img, w, h);
    expect(r, isNotNull);
    // The occluded corner is recovered by intersecting the fitted side lines.
    expectCornersNear(r!, quad, 0.02);
  });

  test('snaps to outer paper boundary despite internal table grid & dark card', () {
    final quad = [
      [0.14, 0.12],
      [0.86, 0.14],
      [0.88, 0.88],
      [0.12, 0.86],
    ];
    final img = renderScene(w: w, h: h, quad: quad, seed: 19);
    // Draw bold internal table borders inside the paper
    for (int x = 55; x <= 185; x++) {
      img[95 * w + x] = 20;
      img[96 * w + x] = 20;
      img[210 * w + x] = 20;
      img[211 * w + x] = 20;
    }
    for (int y = 95; y <= 211; y++) {
      img[y * w + 55] = 20;
      img[y * w + 185] = 20;
    }
    final r = DocumentEdgeDetector.detect(img, w, h);
    expect(r, isNotNull);
    expectCornersNear(r!, quad, 0.015);

    // Also test dark ID card on bright white paper/desk
    final darkCard = renderScene(
      w: w,
      h: h,
      quad: quad,
      paper: 48,
      background: 225,
      textureAmp: 6,
      withText: false,
      seed: 23,
    );
    final rDark = DocumentEdgeDetector.detect(darkCard, w, h);
    expect(rDark, isNotNull);
    expectCornersNear(rDark!, quad, 0.015);
  });

  test('detects close-up frame-filling documents near camera border', () {
    const m = 0.012;
    final closeQuad = [
      [m, m + 0.004],
      [1 - m, m],
      [1 - m - 0.004, 1 - m],
      [m + 0.003, 1 - m - 0.003],
    ];
    final closePaper = renderScene(w: w, h: h, quad: closeQuad, seed: 31);
    final res = DocumentEdgeDetector.detect(closePaper, w, h);
    expect(res, isNotNull);
    expect(res!.area, greaterThan(0.92));
    expect(res.confidence, greaterThan(0.75));
    expectCornersNear(res, closeQuad, 0.018);

    // Close-up dark passport/card on light desk (tests clamped exterior polarity)
    final closeDark = renderScene(
      w: w,
      h: h,
      quad: closeQuad,
      paper: 46,
      background: 228,
      textureAmp: 6,
      withText: false,
      seed: 37,
    );
    final resDark = DocumentEdgeDetector.detect(closeDark, w, h);
    expect(resDark, isNotNull);
    expect(resDark!.area, greaterThan(0.92));
    expectCornersNear(resDark, closeQuad, 0.018);
  });

  test('runs fast enough for real-time use', () {
    final quad = [
      [0.18, 0.14],
      [0.82, 0.18],
      [0.88, 0.86],
      [0.12, 0.82],
    ];
    final img = renderScene(w: w, h: h, quad: quad);
    // Warm-up
    DocumentEdgeDetector.detect(img, w, h);
    final sw = Stopwatch()..start();
    const runs = 10;
    for (int i = 0; i < runs; i++) {
      DocumentEdgeDetector.detect(img, w, h);
    }
    sw.stop();
    final perFrame = sw.elapsedMilliseconds / runs;
    // JIT test mode is several times slower than AOT release builds.
    expect(perFrame, lessThan(250), reason: 'took ${perFrame}ms per frame');
    // ignore: avoid_print
    print('Edge detection: ${perFrame.toStringAsFixed(1)} ms/frame (JIT)');
  });
}
