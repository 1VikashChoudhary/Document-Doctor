import 'package:flutter/material.dart';

/// Represents 4 normalized quadrilateral corner coordinates (range 0.0 to 1.0)
/// in an image for perspective homography warping.
class DocumentQuadCorners {
  final Offset topLeft;
  final Offset topRight;
  final Offset bottomRight;
  final Offset bottomLeft;

  const DocumentQuadCorners({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
  });

  /// Default comfortable 5% inset inside image bounds
  static const defaultInset = DocumentQuadCorners(
    topLeft: Offset(0.05, 0.05),
    topRight: Offset(0.95, 0.05),
    bottomRight: Offset(0.95, 0.95),
    bottomLeft: Offset(0.05, 0.95),
  );

  /// Snaps tightly to the full outer boundaries (0.0 to 1.0)
  static const fullBounds = DocumentQuadCorners(
    topLeft: Offset(0.0, 0.0),
    topRight: Offset(1.0, 0.0),
    bottomRight: Offset(1.0, 1.0),
    bottomLeft: Offset(0.0, 1.0),
  );

  DocumentQuadCorners copyWith({
    Offset? topLeft,
    Offset? topRight,
    Offset? bottomRight,
    Offset? bottomLeft,
  }) {
    return DocumentQuadCorners(
      topLeft: topLeft ?? this.topLeft,
      topRight: topRight ?? this.topRight,
      bottomRight: bottomRight ?? this.bottomRight,
      bottomLeft: bottomLeft ?? this.bottomLeft,
    );
  }

  /// Clamps all corner coordinates to [0.0, 1.0] range
  DocumentQuadCorners clamped() {
    return DocumentQuadCorners(
      topLeft: Offset(topLeft.dx.clamp(0.0, 1.0), topLeft.dy.clamp(0.0, 1.0)),
      topRight: Offset(topRight.dx.clamp(0.0, 1.0), topRight.dy.clamp(0.0, 1.0)),
      bottomRight: Offset(bottomRight.dx.clamp(0.0, 1.0), bottomRight.dy.clamp(0.0, 1.0)),
      bottomLeft: Offset(bottomLeft.dx.clamp(0.0, 1.0), bottomLeft.dy.clamp(0.0, 1.0)),
    );
  }

  /// Verifies that the quadrilateral is strictly non-self-intersecting and convex.
  bool get isConvex {
    double crossProduct(Offset a, Offset b, Offset c) {
      final abX = b.dx - a.dx;
      final abY = b.dy - a.dy;
      final bcX = c.dx - b.dx;
      final bcY = c.dy - b.dy;
      return abX * bcY - abY * bcX;
    }

    final cp0 = crossProduct(topLeft, topRight, bottomRight);
    final cp1 = crossProduct(topRight, bottomRight, bottomLeft);
    final cp2 = crossProduct(bottomRight, bottomLeft, topLeft);
    final cp3 = crossProduct(bottomLeft, topLeft, topRight);

    return (cp0 > 0 && cp1 > 0 && cp2 > 0 && cp3 > 0) ||
        (cp0 < 0 && cp1 < 0 && cp2 < 0 && cp3 < 0);
  }

  /// Calculates normalized quadrilateral area using Shoelace formula
  double get normalizedArea {
    final area = 0.5 *
        ((topLeft.dx * topRight.dy - topLeft.dy * topRight.dx) +
                (topRight.dx * bottomRight.dy - topRight.dy * bottomRight.dx) +
                (bottomRight.dx * bottomLeft.dy -
                    bottomRight.dy * bottomLeft.dx) +
                (bottomLeft.dx * topLeft.dy - bottomLeft.dy * topLeft.dx))
            .abs();
    return area;
  }

  /// Rotates corners 90 degrees clockwise (for rotated documents)
  DocumentQuadCorners rotate90Clockwise() {
    Offset rot(Offset p) => Offset(1.0 - p.dy, p.dx);
    return DocumentQuadCorners(
      topLeft: rot(bottomLeft),
      topRight: rot(topLeft),
      bottomRight: rot(topRight),
      bottomLeft: rot(bottomRight),
    );
  }

  /// Rotates corners 90 degrees counter-clockwise
  DocumentQuadCorners rotate90CounterClockwise() {
    Offset rot(Offset p) => Offset(p.dy, 1.0 - p.dx);
    return DocumentQuadCorners(
      topLeft: rot(topRight),
      topRight: rot(bottomRight),
      bottomRight: rot(bottomLeft),
      bottomLeft: rot(topLeft),
    );
  }

  /// Returns corners scaled to absolute pixel dimensions
  List<Offset> toAbsolute(double width, double height) {
    return [
      Offset(topLeft.dx * width, topLeft.dy * height),
      Offset(topRight.dx * width, topRight.dy * height),
      Offset(bottomRight.dx * width, bottomRight.dy * height),
      Offset(bottomLeft.dx * width, bottomLeft.dy * height),
    ];
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DocumentQuadCorners &&
          runtimeType == other.runtimeType &&
          topLeft == other.topLeft &&
          topRight == other.topRight &&
          bottomRight == other.bottomRight &&
          bottomLeft == other.bottomLeft;

  @override
  int get hashCode => Object.hash(topLeft, topRight, bottomRight, bottomLeft);
}
