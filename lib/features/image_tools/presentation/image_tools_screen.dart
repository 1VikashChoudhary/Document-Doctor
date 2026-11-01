import 'package:flutter/material.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../image_compressor/presentation/image_compressor_screen.dart';
import '../../image_converter/presentation/image_converter_screen.dart';
import '../../image_resizer/presentation/image_resizer_screen.dart';
import '../../passport_photo/presentation/passport_photo_screen.dart';

/// Unified Hub for Image Manipulation Tools:
/// - Image Converter (Batch format conversion)
/// - Image Resizer (Dimension and resolution adjustment)
/// - Image Compressor (Target file size optimization)
/// - Passport & ID Photo Studio (Biometric framing, 300/600 DPI, print grids)
class ImageToolsScreen extends StatefulWidget {
  final int initialTabIndex;
  final VoidCallback? onInitialTabConsumed;

  const ImageToolsScreen({
    super.key,
    this.initialTabIndex = 0,
    this.onInitialTabConsumed,
  });

  @override
  State<ImageToolsScreen> createState() => _ImageToolsScreenState();
}

class _ImageToolsScreenState extends State<ImageToolsScreen> {
  late int _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTabIndex.clamp(0, 3);
    widget.onInitialTabConsumed?.call();
  }

  @override
  void didUpdateWidget(covariant ImageToolsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTabIndex != oldWidget.initialTabIndex) {
      setState(() {
        _selectedTab = widget.initialTabIndex.clamp(0, 3);
      });
      widget.onInitialTabConsumed?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final size = MediaQuery.of(context).size;
    final isCompact = size.width < 760;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(isCompact ? 54 : 58),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            border: Border(
              bottom: BorderSide(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                width: 1,
              ),
            ),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 8 : 20,
            vertical: 8,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: SegmentedButton<int>(
                segments: [
                  ButtonSegment<int>(
                    value: 0,
                    icon: const Icon(Icons.transform_outlined, size: 18),
                    label: Text(
                      isCompact ? l10n.convert : l10n.imageConverter,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    icon: const Icon(Icons.aspect_ratio_outlined, size: 18),
                    label: Text(
                      isCompact ? l10n.resize : l10n.imageResizer,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  ButtonSegment<int>(
                    value: 2,
                    icon: const Icon(Icons.compress_outlined, size: 18),
                    label: Text(
                      isCompact ? l10n.compress : l10n.imageCompressor,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  ButtonSegment<int>(
                    value: 3,
                    icon: const Icon(Icons.badge_outlined, size: 18),
                    label: Text(
                      isCompact ? l10n.passport : l10n.passportPhoto,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
                selected: {_selectedTab},
                onSelectionChanged: (newSelection) {
                  setState(() {
                    _selectedTab = newSelection.first;
                  });
                  HapticService.selection();
                },
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: isCompact
                      ? VisualDensity.compact
                      : VisualDensity.standard,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ),
        ),
      ),
      body: IndexedStack(
        index: _selectedTab,
        children: const [
          ImageConverterScreen(),
          ImageResizerScreen(),
          ImageCompressorScreen(),
          PassportPhotoScreen(),
        ],
      ),
    );
  }
}
