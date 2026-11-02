/// Commercial-grade real-time document boundary detector written in pure Dart.
///
/// Designed to run on downsampled grayscale frames (≈ 240–420 px on the long
/// side) at 30+ FPS inside a background isolate with zero native dependencies,
/// as well as on high-resolution still images.
///
/// Multi-hypothesis + RANSAC verification pipeline:
///   1. 5×5 Gaussian blur → 3×3 Sobel gradients → 4-axis non-maximum suppression.
///   2. Dominant 4-side Hough boundary line detection (handles occluded corners,
///      thumbs holding the sheet, and touching desk clutter).
///   3. Multi-threshold Canny hysteresis connected components + convex hulls.
///   4. Morphologically-opened Otsu region segmentation around frame center
///      (severs thin touching clutter such as pens, cables, or table seams).
///   5. Coarse-to-fine polarity-locked RANSAC + sub-pixel PCA line snapping
///      along each of the 4 sides, intersecting fitted lines for exact corners.
///   6. Signed-gradient & interior/exterior contrast polarity verification.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// Result of a successful document quad detection. Coordinates are normalized (0..1).
class DetectedQuad {
  /// `[tlX, tlY, trX, trY, brX, brY, blX, blY]`, normalized to `[0.0, 1.0]`.
  final Float64List points;

  /// Fraction (0..1) of the boundary backed by verified directional edge evidence.
  final double confidence;

  /// Normalized area of the quad relative to the frame (0..1).
  final double area;

  const DetectedQuad({
    required this.points,
    required this.confidence,
    required this.area,
  });

  double get tlX => points[0];
  double get tlY => points[1];
  double get trX => points[2];
  double get trY => points[3];
  double get brX => points[4];
  double get brY => points[5];
  double get blX => points[6];
  double get blY => points[7];

  /// Serializes to a sendable list for isolate messaging.
  List<Object> toMessage() => [points, confidence, area];

  static DetectedQuad? fromMessage(Object? msg) {
    if (msg is! List || msg.length < 3 || msg[0] == null) return null;
    return DetectedQuad(
      points: msg[0] as Float64List,
      confidence: (msg[1] as num).toDouble(),
      area: (msg[2] as num).toDouble(),
    );
  }
}

/// A compact upright grayscale frame ready for edge detection.
class GrayFrame {
  final Uint8List data;
  final int width;
  final int height;

  /// Mean luminance (0..255), useful for low-light torch hints & scene change checks.
  final double meanLuma;

  const GrayFrame(this.data, this.width, this.height, this.meanLuma);
}

class _P {
  final double x;
  final double y;
  const _P(this.x, this.y);
}

class _Line {
  final double px;
  final double py;
  final double dx;
  final double dy;
  const _Line(this.px, this.py, this.dx, this.dy);
}

class _HoughPeak {
  final double cosT;
  final double sinT;
  final double rho;
  final double weight;
  const _HoughPeak(this.cosT, this.sinT, this.rho, this.weight);

  /// Converts normal-form `(x - cx)*cosT + (y - cy)*sinT = rho` to `_Line`.
  _Line toLine(double cx, double cy) {
    final px = cx + rho * cosT;
    final py = cy + rho * sinT;
    return _Line(px, py, -sinT, cosT);
  }
}

class DocumentEdgeDetector {
  DocumentEdgeDetector._();

  /// Optional diagnostics sink for tests / debugging.
  static void Function(String message)? debugLog;

  static const List<List<double>> _levels = [
    [96, 40],
    [48, 20],
    [22, 9],
  ];

  /// Converts a raw camera Y-plane (or BGRA/RGBA buffer) to a small, upright
  /// grayscale frame.
  ///
  /// [rotation] is the clockwise rotation (0/90/180/270) needed to make the
  /// sensor frame upright on screen. If [mirrorHorizontal] is true (front camera),
  /// mirrors X after rotation.
  static GrayFrame prepareFrame({
    required Uint8List bytes,
    required int width,
    required int height,
    required int rowStride,
    int pixelStride = 1,
    int rotation = 0,
    bool mirrorHorizontal = false,
    int targetLongSide = 340,
  }) {
    final longSide = math.max(width, height);
    final factor = math.max(1, (longSide / targetLongSide).round());
    final ow = width ~/ factor;
    final oh = height ~/ factor;
    final rot = ((rotation % 360) + 360) % 360;
    final dstW = (rot == 90 || rot == 270) ? oh : ow;
    final dstH = (rot == 90 || rot == 270) ? ow : oh;
    final out = Uint8List(dstW * dstH);
    final half = factor > 1 ? factor ~/ 2 : 0;
    final maxIndex = bytes.length - 1;
    int sum = 0;

    int lumaAt(int x, int y) {
      final idx = y * rowStride + x * pixelStride;
      if (idx < 0 || idx + (pixelStride >= 3 ? 2 : 0) > maxIndex) return 0;
      if (pixelStride >= 3) {
        return (bytes[idx] + (bytes[idx + 1] << 1) + bytes[idx + 2]) >> 2;
      }
      return bytes[idx];
    }

    for (int oy = 0; oy < oh; oy++) {
      final sy = oy * factor;
      final sy2 = math.min(height - 1, sy + half);
      for (int ox = 0; ox < ow; ox++) {
        final sx = ox * factor;
        final sx2 = math.min(width - 1, sx + half);
        final v = (lumaAt(sx, sy) +
                lumaAt(sx2, sy) +
                lumaAt(sx, sy2) +
                lumaAt(sx2, sy2)) >>
            2;
        sum += v;
        int dx, dy;
        switch (rot) {
          case 90:
            dx = oh - 1 - oy;
            dy = ox;
            break;
          case 180:
            dx = ow - 1 - ox;
            dy = oh - 1 - oy;
            break;
          case 270:
            dx = oy;
            dy = ow - 1 - ox;
            break;
          default:
            dx = ox;
            dy = oy;
        }
        if (mirrorHorizontal) {
          dx = dstW - 1 - dx;
        }
        out[dy * dstW + dx] = v;
      }
    }
    final mean = (ow * oh) > 0 ? sum / (ow * oh) : 0.0;
    return GrayFrame(out, dstW, dstH, mean);
  }

  /// Detects the primary document quadrilateral in [gray].
  /// Returns `null` when no confident document sheet is visible.
  static DetectedQuad? detect(
    Uint8List gray,
    int width,
    int height, {
    double minAreaRatio = 0.09,
  }) {
    if (width < 32 || height < 32 || gray.length < width * height) return null;
    final d = _Detector(gray, width, height, minAreaRatio);
    return d.run();
  }
}

class _Detector {
  final Uint8List src;
  final int w;
  final int h;
  final double minAreaRatio;

  late final Uint8List blur;
  late final Int16List gx;
  late final Int16List gy;
  late final Float32List mag;
  late final Float32List nms;
  late final double minDim;
  String _lastSides = '';

  String _fmt(List<_P> q) =>
      q.map((p) => '(${p.x.toStringAsFixed(0)},${p.y.toStringAsFixed(0)})').join(' ');

  _Detector(this.src, this.w, this.h, this.minAreaRatio) {
    minDim = math.min(w, h).toDouble();
  }

  DetectedQuad? run() {
    blur = _gaussianBlur(src);
    _sobel();
    _nonMaxSuppression();

    final candidates = <List<_P>>[];

    // 1. Dominant 4-side Hough line intersections (excels under clutter & occluded corners)
    candidates.addAll(_houghQuadCandidates());

    // 2. Multi-threshold Canny hysteresis components & convex hulls
    for (final level in DocumentEdgeDetector._levels) {
      final edges = _hysteresis(level[0], level[1]);
      final dil = _dilate(edges);
      final hulls = _componentHulls(dil);
      for (final hull in hulls) {
        final q = _quadFromHull(hull);
        if (q != null) candidates.add(q);
      }
      final top = math.min(4, hulls.length);
      for (int i = 0; i < top; i++) {
        for (int j = i + 1; j < top; j++) {
          final q = _quadFromHull(_convexHull([...hulls[i], ...hulls[j]]));
          if (q != null) candidates.add(q);
        }
      }
      if (hulls.length >= 3) {
        final q = _quadFromHull(
          _convexHull([...hulls[0], ...hulls[1], ...hulls[2]]),
        );
        if (q != null) candidates.add(q);
      }
    }

    // 3. Morphologically-opened Otsu region segmentation
    candidates.addAll(_regionCandidates());

    // Deduplicate coarse candidates before refinement to keep frame budget tight
    final uniqueCandidates = <List<_P>>[];
    for (final c in candidates) {
      final ordered = _orderClockwise(c);
      if (!_isRoughlyValid(ordered)) continue;
      bool dup = false;
      for (final u in uniqueCandidates) {
        double maxD = 0;
        for (int i = 0; i < 4; i++) {
          final d = (ordered[i].x - u[i].x).abs() + (ordered[i].y - u[i].y).abs();
          if (d > maxD) maxD = d;
        }
        if (maxD < 5.0) {
          dup = true;
          break;
        }
      }
      if (!dup) uniqueCandidates.add(ordered);
    }

    List<_P>? best;
    double bestScore = -1;
    double bestConf = 0;
    double bestArea = 0;

    final log = DocumentEdgeDetector.debugLog;

    for (final ordered in uniqueCandidates) {
      final refined = _refine(ordered);
      final refinedOrdered = refined != null ? _orderClockwise(refined) : null;
      final options = <List<_P>>[
        if (refinedOrdered != null && _isValid(refinedOrdered))
          refinedOrdered
        else
          ordered,
      ];
      // Also keep unrefined as fallback only if refined failed evidence
      if (refinedOrdered != null && _isValid(refinedOrdered)) {
        options.add(ordered);
      }
      for (int oi = 0; oi < options.length; oi++) {
        final q = options[oi];
        if (!_isValid(q)) {
          log?.call('invalid ${_fmt(q)}');
          continue;
        }
        final conf = _evidence(q);
        log?.call('cand ${_fmt(q)} conf=${conf.toStringAsFixed(2)} $_lastSides');
        if (conf < 0) continue;
        final area = _area(q) / (w * h);
        final reg = _regularityBonus(q);
        // Slight preference for RANSAC-snapped quad over raw hull
        final snapBonus = (oi == 0 && refinedOrdered != null) ? 1.04 : 1.0;
        final score = conf * conf * (0.42 + area) * reg * snapBonus;
        if (score > bestScore) {
          bestScore = score;
          best = q;
          bestConf = conf;
          bestArea = area;
        }
        // If refined version already passed strongly, skip unrefined duplicate
        if (oi == 0 && refinedOrdered != null && conf >= 0.72) break;
      }
    }

    if (best == null) return null;
    final pts = Float64List(8);
    for (int i = 0; i < 4; i++) {
      pts[i * 2] = (best[i].x / (w - 1)).clamp(0.0, 1.0);
      pts[i * 2 + 1] = (best[i].y / (h - 1)).clamp(0.0, 1.0);
    }
    return DetectedQuad(points: pts, confidence: bestConf, area: bestArea);
  }

  // ---------------------------------------------------------------------------
  // 1. Dominant 4-Side Hough Line Quad Generator
  // ---------------------------------------------------------------------------

  List<List<_P>> _houghQuadCandidates() {
    const int nTheta = 90; // 2-degree bins across [0, pi)
    const int nRho = 101;
    final cx = (w - 1) * 0.5;
    final cy = (h - 1) * 0.5;
    final maxRho = 0.5 * math.sqrt((w * w + h * h).toDouble()) + 2.0;
    final rhoScale = (nRho - 1) / (2.0 * maxRho);

    final cosTab = Float64List(nTheta);
    final sinTab = Float64List(nTheta);
    for (int t = 0; t < nTheta; t++) {
      final ang = t * math.pi / nTheta;
      cosTab[t] = math.cos(ang);
      sinTab[t] = math.sin(ang);
    }

    final acc = Float32List(nTheta * nRho);

    // Vote from NMS gradient peaks across the full valid 1px Sobel interior
    // so close-up documents near the frame border still form strong Hough lines.
    for (int y = 1; y < h - 1; y++) {
      final row = y * w;
      for (int x = 1; x < w - 1; x++) {
        final i = row + x;
        final m = nms[i];
        if (m < 14.0) continue;

        double ang = math.atan2(gy[i].toDouble(), gx[i].toDouble());
        if (ang < 0) ang += math.pi;
        if (ang >= math.pi) ang -= math.pi;

        int tBin = (ang * nTheta / math.pi).floor();
        if (tBin >= nTheta) tBin = nTheta - 1;

        final rho = (x - cx) * cosTab[tBin] + (y - cy) * sinTab[tBin];
        final rBin = ((rho + maxRho) * rhoScale).round();
        if (rBin >= 0 && rBin < nRho) {
          acc[tBin * nRho + rBin] += math.min(m, 120.0);
        }
      }
    }

    // Local 5x5 maxima extraction in (theta, rho)
    final minVote = minDim * 4.5;
    final peaks = <_HoughPeak>[];

    double accAt(int t, int r) {
      int tt = t;
      int rr = r;
      if (tt < 0) {
        tt += nTheta;
        rr = nRho - 1 - rr;
      } else if (tt >= nTheta) {
        tt -= nTheta;
        rr = nRho - 1 - rr;
      }
      if (rr < 0 || rr >= nRho) return 0.0;
      return acc[tt * nRho + rr];
    }

    for (int t = 0; t < nTheta; t++) {
      for (int r = 1; r < nRho - 1; r++) {
        final v = acc[t * nRho + r];
        if (v < minVote) continue;
        bool isMax = true;
        for (int dt = -2; dt <= 2 && isMax; dt++) {
          for (int dr = -2; dr <= 2; dr++) {
            if (dt == 0 && dr == 0) continue;
            final nv = accAt(t + dt, r + dr);
            if (nv > v || (nv == v && (dt < 0 || (dt == 0 && dr < 0)))) {
              isMax = false;
              break;
            }
          }
        }
        if (isMax) {
          // Sub-bin rho refinement
          final vm = accAt(t, r - 1);
          final vp = accAt(t, r + 1);
          final denom = vm - 2 * v + vp;
          final dr = denom.abs() > 1e-3 ? 0.5 * (vm - vp) / denom : 0.0;
          final rho = ((r + dr.clamp(-0.5, 0.5)) / rhoScale) - maxRho;
          peaks.add(_HoughPeak(cosTab[t], sinTab[t], rho, v));
        }
      }
    }

    if (peaks.length < 4) return const [];
    peaks.sort((a, b) => b.weight.compareTo(a.weight));
    final topPeaks = peaks.take(28).toList();

    // Find up to 2 dominant orthogonal angle pairs (handles axis-aligned & rotated docs)
    const halfTheta = nTheta ~/ 2; // 45 bins = 90 degrees
    final orthoEnergy = Float64List(halfTheta);
    for (int base = 0; base < halfTheta; base++) {
      final bAng = base * math.pi / nTheta;
      final bCos = math.cos(bAng), bSin = math.sin(bAng);
      double e1 = 0, e2 = 0;
      for (final p in topPeaks) {
        final dot1 = (p.cosT * bCos + p.sinT * bSin).abs(); // |cos(dTheta)|
        if (dot1 > 0.866) {
          // within 30 deg of base
          e1 += p.weight;
        } else if (dot1 < 0.5) {
          // within 30 deg of base + 90 deg
          e2 += p.weight;
        }
      }
      if (e1 > 0 && e2 > 0) {
        orthoEnergy[base] = math.sqrt(e1 * e2);
      }
    }

    int bestBase1 = 0;
    double maxE1 = 0;
    for (int i = 0; i < halfTheta; i++) {
      if (orthoEnergy[i] > maxE1) {
        maxE1 = orthoEnergy[i];
        bestBase1 = i;
      }
    }
    if (maxE1 <= 0) return const [];

    final bases = <int>[bestBase1];
    int bestBase2 = -1;
    double maxE2 = 0;
    for (int i = 0; i < halfTheta; i++) {
      final diff = (i - bestBase1).abs();
      final circDiff = math.min(diff, halfTheta - diff);
      if (circDiff >= 10 && orthoEnergy[i] > maxE2) {
        maxE2 = orthoEnergy[i];
        bestBase2 = i;
      }
    }
    if (bestBase2 >= 0 && maxE2 > maxE1 * 0.65) {
      bases.add(bestBase2);
    }

    final quads = <List<_P>>[];
    final minSep = minDim * 0.14;

    for (final base in bases) {
      final bAng = base * math.pi / nTheta;
      final aCos = math.cos(bAng), aSin = math.sin(bAng);
      final bCos = -aSin, bSin = aCos; // orthogonal axis (+90 deg)

      final aNeg = <_HoughPeak>[];
      final aPos = <_HoughPeak>[];
      final bNeg = <_HoughPeak>[];
      final bPos = <_HoughPeak>[];

      for (final p in topPeaks) {
        final dotA = p.cosT * aCos + p.sinT * aSin;
        final dotB = p.cosT * bCos + p.sinT * bSin;
        if (dotA.abs() >= 0.84) {
          final signedRho = dotA >= 0 ? p.rho : -p.rho;
          if (signedRho < -minDim * 0.04) {
            aNeg.add(p);
          } else if (signedRho > minDim * 0.04) {
            aPos.add(p);
          }
        } else if (dotB.abs() >= 0.84) {
          final signedRho = dotB >= 0 ? p.rho : -p.rho;
          if (signedRho < -minDim * 0.04) {
            bNeg.add(p);
          } else if (signedRho > minDim * 0.04) {
            bPos.add(p);
          }
        }
      }

      final laNeg = aNeg.take(4).toList();
      final laPos = aPos.take(4).toList();
      final lbNeg = bNeg.take(4).toList();
      final lbPos = bPos.take(4).toList();

      for (final pAN in laNeg) {
        final l1 = pAN.toLine(cx, cy);
        final rAN = (pAN.cosT * aCos + pAN.sinT * aSin) >= 0 ? pAN.rho : -pAN.rho;
        for (final pAP in laPos) {
          final rAP = (pAP.cosT * aCos + pAP.sinT * aSin) >= 0 ? pAP.rho : -pAP.rho;
          if (rAP - rAN < minSep) continue;
          final l3 = pAP.toLine(cx, cy);
          for (final pBN in lbNeg) {
            final rBN = (pBN.cosT * bCos + pBN.sinT * bSin) >= 0 ? pBN.rho : -pBN.rho;
            final l4 = pBN.toLine(cx, cy);
            final c0 = _intersect(l4, l1);
            final c3 = _intersect(l3, l4);
            if (c0 == null || c3 == null) continue;
            for (final pBP in lbPos) {
              final rBP = (pBP.cosT * bCos + pBP.sinT * bSin) >= 0 ? pBP.rho : -pBP.rho;
              if (rBP - rBN < minSep) continue;
              final l2 = pBP.toLine(cx, cy);
              final c1 = _intersect(l1, l2);
              final c2 = _intersect(l2, l3);
              if (c1 == null || c2 == null) continue;
              quads.add([c0, c1, c2, c3]);
            }
          }
        }
      }
    }

    return quads;
  }

  // ---------------------------------------------------------------------------
  // Low-level image operations
  // ---------------------------------------------------------------------------

  Uint8List _gaussianBlur(Uint8List s) {
    final tmp = Uint16List(w * h);
    for (int y = 0; y < h; y++) {
      final row = y * w;
      for (int x = 0; x < w; x++) {
        final x0 = x < 2 ? 0 : x - 2;
        final x1 = x < 1 ? 0 : x - 1;
        final x3 = x >= w - 1 ? w - 1 : x + 1;
        final x4 = x >= w - 2 ? w - 1 : x + 2;
        tmp[row + x] = s[row + x0] +
            4 * s[row + x1] +
            6 * s[row + x] +
            4 * s[row + x3] +
            s[row + x4];
      }
    }
    final out = Uint8List(w * h);
    for (int y = 0; y < h; y++) {
      final y0 = (y < 2 ? 0 : y - 2) * w;
      final y1 = (y < 1 ? 0 : y - 1) * w;
      final y2 = y * w;
      final y3 = (y >= h - 1 ? h - 1 : y + 1) * w;
      final y4 = (y >= h - 2 ? h - 1 : y + 2) * w;
      for (int x = 0; x < w; x++) {
        final v = tmp[y0 + x] +
            4 * tmp[y1 + x] +
            6 * tmp[y2 + x] +
            4 * tmp[y3 + x] +
            tmp[y4 + x];
        out[y2 + x] = (v + 128) >> 8;
      }
    }
    return out;
  }

  void _sobel() {
    gx = Int16List(w * h);
    gy = Int16List(w * h);
    mag = Float32List(w * h);
    for (int y = 1; y < h - 1; y++) {
      for (int x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final tl = blur[i - w - 1], tc = blur[i - w], tr = blur[i - w + 1];
        final ml = blur[i - 1], mr = blur[i + 1];
        final bl = blur[i + w - 1], bc = blur[i + w], br = blur[i + w + 1];
        final sx = (tr + 2 * mr + br) - (tl + 2 * ml + bl);
        final sy = (bl + 2 * bc + br) - (tl + 2 * tc + tr);
        gx[i] = sx;
        gy[i] = sy;
        mag[i] = math.sqrt((sx * sx + sy * sy).toDouble());
      }
    }
  }

  void _nonMaxSuppression() {
    nms = Float32List(w * h);
    const t = 0.41421356; // tan(22.5°)
    for (int y = 1; y < h - 1; y++) {
      for (int x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final m = mag[i];
        if (m < 6) continue;
        final ax = gx[i].abs().toDouble();
        final ay = gy[i].abs().toDouble();
        double n1, n2;
        if (ay <= ax * t) {
          n1 = mag[i - 1];
          n2 = mag[i + 1];
        } else if (ax <= ay * t) {
          n1 = mag[i - w];
          n2 = mag[i + w];
        } else if ((gx[i] > 0) == (gy[i] > 0)) {
          n1 = mag[i - w - 1];
          n2 = mag[i + w + 1];
        } else {
          n1 = mag[i - w + 1];
          n2 = mag[i + w - 1];
        }
        if (m >= n1 && m > n2) nms[i] = m;
      }
    }
  }

  Uint8List _hysteresis(double high, double low) {
    final out = Uint8List(w * h);
    final stack = Int32List(w * h);
    int sp = 0;
    for (int i = 0; i < w * h; i++) {
      if (nms[i] >= high && out[i] == 0) {
        out[i] = 1;
        stack[sp++] = i;
        while (sp > 0) {
          final c = stack[--sp];
          final cx = c % w;
          final cy = c ~/ w;
          for (int dy = -1; dy <= 1; dy++) {
            final ny = cy + dy;
            if (ny < 0 || ny >= h) continue;
            for (int dx = -1; dx <= 1; dx++) {
              final nx = cx + dx;
              if (nx < 0 || nx >= w) continue;
              final n = ny * w + nx;
              if (out[n] == 0 && nms[n] >= low) {
                out[n] = 1;
                stack[sp++] = n;
              }
            }
          }
        }
      }
    }
    return out;
  }

  Uint8List _dilate(Uint8List e) {
    final out = Uint8List(w * h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        if (e[y * w + x] == 0) continue;
        final y0 = y > 0 ? y - 1 : 0;
        final y1 = y < h - 1 ? y + 1 : h - 1;
        final x0 = x > 0 ? x - 1 : 0;
        final x1 = x < w - 1 ? x + 1 : w - 1;
        for (int yy = y0; yy <= y1; yy++) {
          for (int xx = x0; xx <= x1; xx++) {
            out[yy * w + xx] = 1;
          }
        }
      }
    }
    return out;
  }

  Uint8List _erode(Uint8List e) {
    final out = Uint8List(w * h);
    for (int y = 1; y < h - 1; y++) {
      final row = y * w;
      for (int x = 1; x < w - 1; x++) {
        final i = row + x;
        if (e[i] == 1 &&
            e[i - 1] == 1 &&
            e[i + 1] == 1 &&
            e[i - w] == 1 &&
            e[i + w] == 1) {
          out[i] = 1;
        }
      }
    }
    return out;
  }

  /// Returns convex hulls of large connected components, largest first.
  List<List<_P>> _componentHulls(Uint8List map) {
    final visited = Uint8List(w * h);
    final stack = Int32List(w * h);
    final rowMin = Int32List(h);
    final rowMax = Int32List(h);
    final results = <MapEntry<double, List<_P>>>[];
    final minBW = w * 0.18;
    final minBH = h * 0.18;

    for (int start = 0; start < w * h; start++) {
      if (map[start] == 0 || visited[start] == 1) continue;
      int sp = 0;
      stack[sp++] = start;
      visited[start] = 1;
      int minX = w, maxX = -1, minY = h, maxY = -1;
      for (int i = 0; i < h; i++) {
        rowMin[i] = w;
        rowMax[i] = -1;
      }
      while (sp > 0) {
        final c = stack[--sp];
        final cx = c % w;
        final cy = c ~/ w;
        if (cx < minX) minX = cx;
        if (cx > maxX) maxX = cx;
        if (cy < minY) minY = cy;
        if (cy > maxY) maxY = cy;
        if (cx < rowMin[cy]) rowMin[cy] = cx;
        if (cx > rowMax[cy]) rowMax[cy] = cx;
        for (int dy = -1; dy <= 1; dy++) {
          final ny = cy + dy;
          if (ny < 0 || ny >= h) continue;
          for (int dx = -1; dx <= 1; dx++) {
            final nx = cx + dx;
            if (nx < 0 || nx >= w) continue;
            final n = ny * w + nx;
            if (map[n] == 1 && visited[n] == 0) {
              visited[n] = 1;
              stack[sp++] = n;
            }
          }
        }
      }
      final bw = maxX - minX + 1;
      final bh = maxY - minY + 1;
      if (bw < minBW || bh < minBH) continue;
      final pts = <_P>[];
      for (int y = minY; y <= maxY; y++) {
        if (rowMax[y] < 0) continue;
        pts.add(_P(rowMin[y].toDouble(), y.toDouble()));
        if (rowMax[y] != rowMin[y]) {
          pts.add(_P(rowMax[y].toDouble(), y.toDouble()));
        }
      }
      final hull = _convexHull(pts);
      if (hull.length >= 4) {
        results.add(MapEntry((bw * bh).toDouble(), hull));
      }
    }
    results.sort((a, b) => b.key.compareTo(a.key));
    return results.take(6).map((e) => e.value).toList();
  }

  /// Region hypotheses from Otsu segmentation with morphological opening
  /// so thin touching clutter (pens, wires, fingers) is cleanly detached.
  List<List<_P>> _regionCandidates() {
    final hist = List<int>.filled(256, 0);
    for (final v in blur) {
      hist[v]++;
    }
    final total = w * h;
    double sum = 0;
    for (int t = 0; t < 256; t++) {
      sum += t * hist[t];
    }
    double sumB = 0, varMax = 0;
    int wB = 0, threshold = 128;
    for (int t = 0; t < 256; t++) {
      wB += hist[t];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;
      sumB += t * hist[t];
      final mB = sumB / wB;
      final mF = (sum - sumB) / wF;
      final v = wB.toDouble() * wF.toDouble() * (mB - mF) * (mB - mF);
      if (v > varMax) {
        varMax = v;
        threshold = t;
      }
    }

    final out = <List<_P>>[];
    for (final bright in [true, false]) {
      final mask = Uint8List(total);
      for (int i = 0; i < total; i++) {
        if (bright ? blur[i] > threshold : blur[i] <= threshold) {
          mask[i] = 1;
        }
      }
      // 2-step erosion severs thin touching clutter (up to ~4px thick)
      final eroded = _erode(_erode(mask));

      int seed = -1;
      final cx = w ~/ 2, cy = h ~/ 2;
      final maxR = (minDim / 3.5).round();
      for (int r = 0; r <= maxR && seed < 0; r += 2) {
        for (int k = 0; k < 8 && seed < 0; k++) {
          final ang = k * math.pi / 4;
          final x = (cx + r * math.cos(ang)).round().clamp(0, w - 1);
          final y = (cy + r * math.sin(ang)).round().clamp(0, h - 1);
          if (eroded[y * w + x] == 1) seed = y * w + x;
        }
      }
      if (seed < 0) continue;

      final comp = Uint8List(total);
      final stack = Int32List(total);
      int sp = 0, count = 0;
      stack[sp++] = seed;
      comp[seed] = 1;
      while (sp > 0) {
        final c = stack[--sp];
        count++;
        final x = c % w, y = c ~/ w;
        if (x > 0 && comp[c - 1] == 0 && eroded[c - 1] == 1) {
          comp[c - 1] = 1;
          stack[sp++] = c - 1;
        }
        if (x < w - 1 && comp[c + 1] == 0 && eroded[c + 1] == 1) {
          comp[c + 1] = 1;
          stack[sp++] = c + 1;
        }
        if (y > 0 && comp[c - w] == 0 && eroded[c - w] == 1) {
          comp[c - w] = 1;
          stack[sp++] = c - w;
        }
        if (y < h - 1 && comp[c + w] == 0 && eroded[c + w] == 1) {
          comp[c + w] = 1;
          stack[sp++] = c + w;
        }
      }
      if (count < total * 0.06) continue;

      // Restore true boundary radius with matching 2-step dilation
      final opened = _dilate(_dilate(comp));
      final rowMin = Int32List(h)..fillRange(0, h, w);
      final rowMax = Int32List(h)..fillRange(0, h, -1);
      for (int y = 0; y < h; y++) {
        final row = y * w;
        for (int x = 0; x < w; x++) {
          if (opened[row + x] == 1) {
            if (x < rowMin[y]) rowMin[y] = x;
            if (x > rowMax[y]) rowMax[y] = x;
          }
        }
      }
      final pts = <_P>[];
      for (int y = 0; y < h; y++) {
        if (rowMax[y] < 0) continue;
        pts.add(_P(rowMin[y].toDouble(), y.toDouble()));
        if (rowMax[y] != rowMin[y]) {
          pts.add(_P(rowMax[y].toDouble(), y.toDouble()));
        }
      }
      final q = _quadFromHull(_convexHull(pts));
      if (q != null) out.add(q);
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Geometry
  // ---------------------------------------------------------------------------

  static List<_P> _convexHull(List<_P> points) {
    if (points.length < 3) return List.of(points);
    final pts = List<_P>.of(points)
      ..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
    double cross(_P o, _P a, _P b) =>
        (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
    final lower = <_P>[];
    for (final p in pts) {
      while (lower.length >= 2 &&
          cross(lower[lower.length - 2], lower.last, p) <= 0) {
        lower.removeLast();
      }
      lower.add(p);
    }
    final upper = <_P>[];
    for (final p in pts.reversed) {
      while (upper.length >= 2 &&
          cross(upper[upper.length - 2], upper.last, p) <= 0) {
        upper.removeLast();
      }
      upper.add(p);
    }
    lower.removeLast();
    upper.removeLast();
    return lower..addAll(upper);
  }

  /// Best (max-area) quadrilateral inscribed in a convex hull.
  List<_P>? _quadFromHull(List<_P> hull) {
    if (hull.length < 4) return null;
    final pts = List<_P>.of(hull);
    while (pts.length > 14) {
      int minI = 0;
      double minA = double.infinity;
      final n = pts.length;
      for (int i = 0; i < n; i++) {
        final a = pts[(i - 1 + n) % n], b = pts[i], c = pts[(i + 1) % n];
        final ar = ((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)).abs();
        if (ar < minA) {
          minA = ar;
          minI = i;
        }
      }
      pts.removeAt(minI);
    }
    final n = pts.length;
    double bestA = -1;
    List<_P>? best;
    for (int i = 0; i < n; i++) {
      for (int j = i + 1; j < n; j++) {
        for (int k = j + 1; k < n; k++) {
          for (int l = k + 1; l < n; l++) {
            final q = [pts[i], pts[j], pts[k], pts[l]];
            final a = _area(q);
            if (a > bestA) {
              bestA = a;
              best = q;
            }
          }
        }
      }
    }
    if (best == null || bestA < minAreaRatio * w * h) return null;
    return best;
  }

  static double _signedArea(List<_P> q) {
    double s = 0;
    for (int i = 0; i < q.length; i++) {
      final a = q[i], b = q[(i + 1) % q.length];
      s += a.x * b.y - b.x * a.y;
    }
    return s / 2;
  }

  static double _area(List<_P> q) => _signedArea(q).abs();

  /// Orders vertices clockwise on screen (y-down), starting at top-left.
  static List<_P> _orderClockwise(List<_P> q) {
    var pts = List<_P>.of(q);
    if (_signedArea(pts) < 0) pts = pts.reversed.toList();
    double cx = 0, cy = 0;
    for (final p in pts) {
      cx += p.x;
      cy += p.y;
    }
    cx *= 0.25;
    cy *= 0.25;

    int start = 0;
    double bestProj = double.infinity;
    for (int i = 0; i < 4; i++) {
      final proj = (pts[i].x - cx) + (pts[i].y - cy);
      if (proj < bestProj) {
        bestProj = proj;
        start = i;
      }
    }
    return [for (int i = 0; i < 4; i++) pts[(start + i) % 4]];
  }

  bool _isRoughlyValid(List<_P> q) {
    if (q.length != 4) return false;
    final margin = minDim * 0.15;
    for (final p in q) {
      if (p.x < -margin || p.y < -margin || p.x > w + margin || p.y > h + margin) {
        return false;
      }
    }
    for (int i = 0; i < 4; i++) {
      final a = q[i], b = q[(i + 1) % 4], c = q[(i + 2) % 4];
      final cr = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
      if (cr <= 0) return false;
    }
    final area = _area(q);
    return area >= minAreaRatio * 0.75 * w * h && area <= 1.05 * w * h;
  }

  bool _isValid(List<_P> q) {
    if (q.length != 4) return false;
    for (final p in q) {
      if (p.x < -2 || p.y < -2 || p.x > w + 1 || p.y > h + 1) return false;
    }
    for (int i = 0; i < 4; i++) {
      final a = q[i], b = q[(i + 1) % 4], c = q[(i + 2) % 4];
      final cr = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
      if (cr <= 0) return false;
    }
    final area = _area(q);
    if (area < minAreaRatio * w * h || area > 0.992 * w * h) return false;

    final minSide = minDim * 0.12;
    final lens = <double>[];
    for (int i = 0; i < 4; i++) {
      final a = q[i], b = q[(i + 1) % 4];
      final l = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
      if (l < minSide) return false;
      lens.add(l);
    }
    if (math.min(lens[0], lens[2]) / math.max(lens[0], lens[2]) < 0.34) {
      return false;
    }
    if (math.min(lens[1], lens[3]) / math.max(lens[1], lens[3]) < 0.34) {
      return false;
    }
    for (int i = 0; i < 4; i++) {
      final p = q[(i + 3) % 4], c = q[i], n = q[(i + 1) % 4];
      final ax = p.x - c.x, ay = p.y - c.y, bx = n.x - c.x, by = n.y - c.y;
      final cosA = (ax * bx + ay * by) /
          (math.sqrt(ax * ax + ay * ay) * math.sqrt(bx * bx + by * by));
      if (cosA.abs() > 0.88) return false;
    }
    return true;
  }

  /// Perspective plausibility multiplier (rewards rectangular / foreshortened paper shapes).
  double _regularityBonus(List<_P> q) {
    double cosPenalty = 0;
    for (int i = 0; i < 4; i++) {
      final p = q[(i + 3) % 4], c = q[i], n = q[(i + 1) % 4];
      final ax = p.x - c.x, ay = p.y - c.y, bx = n.x - c.x, by = n.y - c.y;
      final cosA = (ax * bx + ay * by) /
          (math.sqrt(ax * ax + ay * ay) * math.sqrt(bx * bx + by * by));
      cosPenalty += cosA.abs();
    }
    return (1.08 - 0.10 * (cosPenalty / 4.0)).clamp(0.88, 1.08);
  }

  // ---------------------------------------------------------------------------
  // Coarse-to-Fine Polarity-Locked RANSAC Edge Snapping
  // ---------------------------------------------------------------------------

  double _estimatePolaritySign(List<_P> q) {
    final off = math.max(4.0, minDim * 0.025);
    double sum = 0;
    for (int s = 0; s < 4; s++) {
      final a = q[s], b = q[(s + 1) % 4];
      final len = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
      if (len < 1) continue;
      final nx = -(b.y - a.y) / len, ny = (b.x - a.x) / len;
      for (int k = 0; k < 12; k++) {
        final f = 0.18 + 0.64 * k / 11;
        final px = a.x + (b.x - a.x) * f;
        final py = a.y + (b.y - a.y) * f;
        final ix = (px + nx * off).round(), iy = (py + ny * off).round();
        final ox = (px - nx * off).round().clamp(0, w - 1);
        final oy = (py - ny * off).round().clamp(0, h - 1);
        final extSep = (px - ox) * nx + (py - oy) * ny;
        if (ix >= 0 && iy >= 0 && ix < w && iy < h && extSep >= 1.0) {
          sum += blur[iy * w + ix] - blur[oy * w + ox];
        }
      }
    }
    return sum >= 0 ? 1.0 : -1.0;
  }

  List<_P>? _refine(List<_P> initial) {
    List<_P> cur = initial;
    final sign = _estimatePolaritySign(cur);
    final radii = [
      math.max(7, (minDim * 0.065).round()),
      math.max(3, (minDim * 0.022).round()),
    ];

    for (final radius in radii) {
      final next = _refinePass(cur, radius, sign);
      if (next == null) break;
      cur = next;
    }
    return cur;
  }

  List<_P>? _refinePass(List<_P> q, int radius, double sign) {
    final lines = <_Line>[];
    for (int s = 0; s < 4; s++) {
      final a = q[s], b = q[(s + 1) % 4];
      final len = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
      if (len < 1) return null;
      final tx = (b.x - a.x) / len, ty = (b.y - a.y) / len;
      final nx = -ty, ny = tx; // inward normal
      final xs = <double>[], ys = <double>[];
      const samples = 28;

      for (int k = 0; k < samples; k++) {
        final f = 0.12 + 0.76 * k / (samples - 1);
        final px = a.x + (b.x - a.x) * f;
        final py = a.y + (b.y - a.y) * f;
        double bestR = 0;
        int bestO = 0;

        double respAt(int o) {
          final sx = (px + nx * o).round();
          final sy = (py + ny * o).round();
          if (sx < 1 || sy < 1 || sx >= w - 1 || sy >= h - 1) return 0;
          final i = sy * w + sx;
          return (gx[i] * nx + gy[i] * ny) * sign;
        }

        for (int o = -radius; o <= radius; o++) {
          final r = respAt(o);
          if (r > bestR) {
            bestR = r;
            bestO = o;
          }
        }
        if (bestR >= 15) {
          double subO = bestO.toDouble();
          if (bestO > -radius && bestO < radius) {
            final rm = respAt(bestO - 1);
            final rp = respAt(bestO + 1);
            final denom = rm - 2 * bestR + rp;
            if (denom.abs() > 1e-3) {
              subO += (0.5 * (rm - rp) / denom).clamp(-0.5, 0.5);
            }
          }
          xs.add(px + nx * subO);
          ys.add(py + ny * subO);
        }
      }

      _Line? line;
      if (xs.length >= 7) {
        line = _ransacFitLine(xs, ys);
      }
      lines.add(line ?? _Line(a.x, a.y, tx, ty));
    }

    final diag = math.sqrt((w * w + h * h).toDouble());
    final out = <_P>[];
    for (int i = 0; i < 4; i++) {
      final l1 = lines[(i + 3) % 4];
      final l2 = lines[i];
      final p = _intersect(l1, l2);
      final orig = q[i];
      if (p == null ||
          math.sqrt((p.x - orig.x) * (p.x - orig.x) + (p.y - orig.y) * (p.y - orig.y)) >
              diag * 0.18) {
        out.add(orig);
      } else {
        out.add(p);
      }
    }
    return out;
  }

  /// Deterministic strided RANSAC + total-least-squares inlier refit.
  static _Line? _ransacFitLine(List<double> xs, List<double> ys) {
    final n = xs.length;
    if (n < 2) return null;

    int bestInliers = -1;
    double bestCost = double.infinity;
    double bestP1x = 0, bestP1y = 0, bestDx = 1, bestDy = 0;

    final minGap = math.max(2, n ~/ 4);
    for (int i = 0; i < n - minGap; i += 2) {
      for (int j = i + minGap; j < n; j += 2) {
        final dx = xs[j] - xs[i];
        final dy = ys[j] - ys[i];
        final len = math.sqrt(dx * dx + dy * dy);
        if (len < 1e-3) continue;
        final ux = dx / len, uy = dy / len;

        int inliers = 0;
        double cost = 0;
        for (int k = 0; k < n; k++) {
          final dist = ((xs[k] - xs[i]) * uy - (ys[k] - ys[i]) * ux).abs();
          if (dist <= 1.35) {
            inliers++;
            cost += dist;
          }
        }
        if (inliers > bestInliers || (inliers == bestInliers && cost < bestCost)) {
          bestInliers = inliers;
          bestCost = cost;
          bestP1x = xs[i];
          bestP1y = ys[i];
          bestDx = ux;
          bestDy = uy;
        }
      }
    }

    if (bestInliers < 5) return _fitLine(xs, ys);

    final fx = <double>[], fy = <double>[];
    for (int k = 0; k < n; k++) {
      final dist = ((xs[k] - bestP1x) * bestDy - (ys[k] - bestP1y) * bestDx).abs();
      if (dist <= 1.5) {
        fx.add(xs[k]);
        fy.add(ys[k]);
      }
    }
    return _fitLine(fx, fy);
  }

  static _Line? _fitLine(List<double> xs, List<double> ys) {
    final n = xs.length;
    if (n < 2) return null;
    double mx = 0, my = 0;
    for (int i = 0; i < n; i++) {
      mx += xs[i];
      my += ys[i];
    }
    mx /= n;
    my /= n;
    double sxx = 0, syy = 0, sxy = 0;
    for (int i = 0; i < n; i++) {
      final dx = xs[i] - mx, dy = ys[i] - my;
      sxx += dx * dx;
      syy += dy * dy;
      sxy += dx * dy;
    }
    final theta = 0.5 * math.atan2(2 * sxy, sxx - syy);
    return _Line(mx, my, math.cos(theta), math.sin(theta));
  }

  static _P? _intersect(_Line a, _Line b) {
    final denom = a.dx * b.dy - a.dy * b.dx;
    if (denom.abs() < 0.18) return null;
    final t = ((b.px - a.px) * b.dy - (b.py - a.py) * b.dx) / denom;
    return _P(a.px + a.dx * t, a.py + a.dy * t);
  }

  // ---------------------------------------------------------------------------
  // Signed-Gradient & Polarity Verification
  // ---------------------------------------------------------------------------

  double _evidence(List<_P> q) {
    const samples = 28;
    final off = math.max(3.0, minDim * 0.015);
    final offMacro = math.max(8.0, minDim * 0.045);
    final diffs = Float64List(4 * samples);
    final macroDiffs = Float64List(4 * samples);
    final grads = Float64List(4 * samples);
    final valid = Uint8List(4 * samples);
    final macroValid = Uint8List(4 * samples);
    double total = 0;

    for (int s = 0; s < 4; s++) {
      final a = q[s], b = q[(s + 1) % 4];
      final len = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
      final tx = (b.x - a.x) / len, ty = (b.y - a.y) / len;
      final nx = -ty, ny = tx; // inward normal for clockwise order
      for (int k = 0; k < samples; k++) {
        final idx = s * samples + k;
        final f = 0.10 + 0.80 * k / (samples - 1);
        final px = a.x + (b.x - a.x) * f;
        final py = a.y + (b.y - a.y) * f;
        final ix = (px + nx * off).round(), iy = (py + ny * off).round();
        if (ix < 0 || iy < 0 || ix >= w || iy >= h) continue;
        // Clamp exterior sample to the frame border when the document is held
        // close to the camera, provided the clamped sample still lies strictly
        // outside the candidate edge by >= 1.0 px along the outward normal.
        final ox = (px - nx * off).round().clamp(0, w - 1);
        final oy = (py - ny * off).round().clamp(0, h - 1);
        if ((px - ox) * nx + (py - oy) * ny < 1.0) continue;
        final dv = blur[iy * w + ix].toDouble() - blur[oy * w + ox].toDouble();
        double gPos = -1e9;
        double gNeg = -1e9;
        for (int o = -2; o <= 2; o++) {
          final sx = (px + nx * o).round(), sy = (py + ny * o).round();
          if (sx < 1 || sy < 1 || sx >= w - 1 || sy >= h - 1) continue;
          final i = sy * w + sx;
          // Prefer edges centered directly on the candidate line (o == 0)
          final alignWeight = o == 0 ? 1.0 : (o.abs() == 1 ? 0.94 : 0.78);
          final r = (gx[i] * nx + gy[i] * ny) * alignWeight;
          if (r > gPos) gPos = r;
          if (-r > gNeg) gNeg = -r;
        }
        diffs[idx] = dv;
        grads[idx] = dv >= 0 ? gPos : -gNeg;
        valid[idx] = 1;
        total += dv;

        // Macro interior-vs-exterior check beyond text line spacing
        final mix = (px + nx * offMacro).round();
        final miy = (py + ny * offMacro).round();
        final mox = (px - nx * offMacro).round().clamp(0, w - 1);
        final moy = (py - ny * offMacro).round().clamp(0, h - 1);
        if (mix >= 0 && miy >= 0 && mix < w && miy < h &&
            (px - mox) * nx + (py - moy) * ny >= 1.5) {
          macroDiffs[idx] =
              blur[miy * w + mix].toDouble() - blur[moy * w + mox].toDouble();
          macroValid[idx] = 1;
        }
      }
    }

    final sign = total >= 0 ? 1.0 : -1.0;
    final sideSupports = <double>[];
    final sides = <String>[];
    double sumSupport = 0;

    for (int s = 0; s < 4; s++) {
      int ok = 0;
      int macroChecked = 0;
      int macroOk = 0;
      for (int k = 0; k < samples; k++) {
        final idx = s * samples + k;
        if (valid[idx] == 1 &&
            diffs[idx] * sign >= 6.5 &&
            grads[idx] * sign >= 13.0) {
          ok++;
        }
        if (macroValid[idx] == 1) {
          macroChecked++;
          if (macroDiffs[idx] * sign >= 5.5) macroOk++;
        }
      }
      double support = ok / samples;
      // Penalize internal text/table lines whose macro exterior is still paper
      if (macroChecked >= 8) {
        final macroRatio = macroOk / macroChecked;
        if (macroRatio < 0.35) {
          support *= 0.45;
        } else {
          support = 0.78 * support + 0.22 * macroRatio;
        }
      }
      sideSupports.add(support);
      sides.add(support.toStringAsFixed(2));
      sumSupport += support;
    }

    _lastSides = sides.join('/');
    sideSupports.sort();
    final minSupport = sideSupports[0];
    final secondMin = sideSupports[1];
    final mean = sumSupport / 4.0;

    if (minSupport < 0.34 || secondMin < 0.50 || mean < 0.62) return -1;
    return mean;
  }
}
