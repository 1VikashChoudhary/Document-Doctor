import 'dart:io';
import 'dart:math';
import 'package:path/path.dart' as p;
import '../constants/app_constants.dart';

class FileUtils {
  static String formatBytes(int bytes, [int decimals = 2]) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
    final i = (log(bytes) / log(1024)).floor();
    final clampedI = i < suffixes.length ? i : suffixes.length - 1;
    final size = bytes / pow(1024, clampedI);
    return '${size.toStringAsFixed(decimals)} ${suffixes[clampedI]}';
  }

  static String getFileExtension(String path) {
    final ext = p.extension(path).toLowerCase();
    if (ext.startsWith('.')) {
      return ext.substring(1);
    }
    return ext;
  }

  static String getFileName(String path) {
    return p.basename(path);
  }

  static String getFileNameWithoutExtension(String path) {
    return p.basenameWithoutExtension(path);
  }

  static bool isImageFile(String path) {
    final ext = getFileExtension(path);
    return AppConstants.supportedImageExtensions.contains(ext);
  }

  static bool isPdfFile(String path) {
    final ext = getFileExtension(path);
    return ext == 'pdf';
  }

  /// Ensures unique filename in directory without overwriting existing files
  static String getSafeUniquePath(String directoryPath, String baseName, String extension) {
    final ext = extension.startsWith('.') ? extension : '.$extension';
    var candidatePath = p.join(directoryPath, '$baseName$ext');
    var counter = 1;

    while (File(candidatePath).existsSync()) {
      candidatePath = p.join(directoryPath, '${baseName}_$counter$ext');
      counter++;
    }

    return candidatePath;
  }
}
