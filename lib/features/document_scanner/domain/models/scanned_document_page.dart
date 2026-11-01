import 'document_quad_corners.dart';
import '../services/document_scanner_service.dart';

/// Represents a single document page in a multi-page scanning session
class ScannedDocumentPage {
  final String id;
  final String originalImagePath;
  final DocumentQuadCorners corners;
  final DocumentScanFilter filter;
  final int rotationDegrees; // 0, 90, 180, 270
  final int originalWidth;
  final int originalHeight;
  final String? processedPreviewPath;

  const ScannedDocumentPage({
    required this.id,
    required this.originalImagePath,
    required this.corners,
    this.filter = DocumentScanFilter.magicColor,
    this.rotationDegrees = 0,
    this.originalWidth = 0,
    this.originalHeight = 0,
    this.processedPreviewPath,
  });

  ScannedDocumentPage copyWith({
    String? id,
    String? originalImagePath,
    DocumentQuadCorners? corners,
    DocumentScanFilter? filter,
    int? rotationDegrees,
    int? originalWidth,
    int? originalHeight,
    String? processedPreviewPath,
  }) {
    return ScannedDocumentPage(
      id: id ?? this.id,
      originalImagePath: originalImagePath ?? this.originalImagePath,
      corners: corners ?? this.corners,
      filter: filter ?? this.filter,
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
      originalWidth: originalWidth ?? this.originalWidth,
      originalHeight: originalHeight ?? this.originalHeight,
      processedPreviewPath: processedPreviewPath ?? this.processedPreviewPath,
    );
  }
}
