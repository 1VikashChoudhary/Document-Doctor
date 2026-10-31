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

  /// Natural human/alphanumeric comparison (e.g. 1.jpg, 2.jpg ... 10.jpg, 11.jpg)
  static int naturalCompare(String a, String b) {
    final regex = RegExp(r'(\d+|\D+)');
    final matchesA = regex.allMatches(a).map((m) => m.group(0)!).toList();
    final matchesB = regex.allMatches(b).map((m) => m.group(0)!).toList();

    final minLength = matchesA.length < matchesB.length
        ? matchesA.length
        : matchesB.length;

    for (int i = 0; i < minLength; i++) {
      final tokenA = matchesA[i];
      final tokenB = matchesB[i];

      final numA = BigInt.tryParse(tokenA);
      final numB = BigInt.tryParse(tokenB);

      if (numA != null && numB != null) {
        final comp = numA.compareTo(numB);
        if (comp != 0) return comp;
      } else {
        final comp = tokenA.toLowerCase().compareTo(tokenB.toLowerCase());
        if (comp != 0) return comp;
      }
    }

    return matchesA.length.compareTo(matchesB.length);
  }

  /// Ensures unique filename in directory without overwriting existing files,
  /// and guarantees that the target directory exists on disk.
  static String getSafeUniquePath(
    String directoryPath,
    String baseName,
    String extension,
  ) {
    if (directoryPath.trim().isNotEmpty) {
      try {
        final dir = Directory(directoryPath);
        if (!dir.existsSync()) {
          dir.createSync(recursive: true);
        }
      } catch (_) {}
    }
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
