import 'dart:typed_data';

class AppImageFile {
  final String id;
  final String path;
  final String name;
  final int sizeBytes;
  final int width;
  final int height;
  final int rotationDegrees; // 0, 90, 180, 270
  final String format;
  final Uint8List? thumbnailBytes;
  final bool isValid;
  final String? errorMessage;

  const AppImageFile({
    required this.id,
    required this.path,
    required this.name,
    required this.sizeBytes,
    this.width = 0,
    this.height = 0,
    this.rotationDegrees = 0,
    required this.format,
    this.thumbnailBytes,
    this.isValid = true,
    this.errorMessage,
  });

  AppImageFile copyWith({
    String? id,
    String? path,
    String? name,
    int? sizeBytes,
    int? width,
    int? height,
    int? rotationDegrees,
    String? format,
    Uint8List? thumbnailBytes,
    bool? isValid,
    String? errorMessage,
  }) {
    return AppImageFile(
      id: id ?? this.id,
      path: path ?? this.path,
      name: name ?? this.name,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      width: width ?? this.width,
      height: height ?? this.height,
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
      format: format ?? this.format,
      thumbnailBytes: thumbnailBytes ?? this.thumbnailBytes,
      isValid: isValid ?? this.isValid,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }

  double get aspectRatio => height > 0 ? width / height : 1.0;
}
