import 'dart:io';
import 'package:in_app_review/in_app_review.dart';

class ReviewService {
  static final InAppReview _inAppReview = InAppReview.instance;

  /// Checks if in-app review milestone is met and requests a review
  static Future<void> checkAndPromptReview(int count) async {
    // Non-intrusively prompt on 3rd and 10th successful conversions
    if (count != 3 && count != 10) return;

    try {
      if (Platform.isAndroid || Platform.isIOS || Platform.isWindows || Platform.isMacOS) {
        if (await _inAppReview.isAvailable()) {
          await _inAppReview.requestReview();
        }
      }
    } catch (_) {}
  }
}
