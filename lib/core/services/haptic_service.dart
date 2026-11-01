import 'dart:io';
import 'package:flutter/services.dart';

class HapticService {
  /// Subtle click for item selection or segmented buttons
  static void selection() {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        HapticFeedback.selectionClick();
      } catch (_) {}
    }
  }

  /// Light impact for button taps and list reordering
  static void light() {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        HapticFeedback.lightImpact();
      } catch (_) {}
    }
  }

  /// Medium impact for deletions and critical toggles
  static void medium() {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        HapticFeedback.mediumImpact();
      } catch (_) {}
    }
  }

  /// Celebratory or heavy feedback for task completion
  static void success() {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        HapticFeedback.heavyImpact();
      } catch (_) {}
    }
  }
}
