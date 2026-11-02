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
        preferredSize: const Size.fromHeight(58),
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
          alignment: Alignment.center,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 10 : 20,
              vertical: 7,
            ),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkBg.withValues(alpha: 0.7)
                    : AppColors.lightSurfaceSecondary,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildTabPill(
                    index: 0,
                    icon: Icons.transform_rounded,
                    label: isCompact ? l10n.convert : l10n.imageConverter,
                    accent: AppColors.accentCyan,
                    isSelected: _selectedTab == 0,
                    isDark: isDark,
                    theme: theme,
                  ),
                  const SizedBox(width: 4),
                  _buildTabPill(
                    index: 1,
                    icon: Icons.aspect_ratio_rounded,
                    label: isCompact ? l10n.resize : l10n.imageResizer,
                    accent: AppColors.accentPurple,
                    isSelected: _selectedTab == 1,
                    isDark: isDark,
                    theme: theme,
                  ),
                  const SizedBox(width: 4),
                  _buildTabPill(
                    index: 2,
                    icon: Icons.compress_rounded,
                    label: isCompact ? l10n.compress : l10n.imageCompressor,
                    accent: AppColors.successGreen,
                    isSelected: _selectedTab == 2,
                    isDark: isDark,
                    theme: theme,
                  ),
                  const SizedBox(width: 4),
                  _buildTabPill(
                    index: 3,
                    icon: Icons.badge_outlined,
                    label: isCompact ? l10n.passport : l10n.passportPhoto,
                    accent: AppColors.warningOrange,
                    isSelected: _selectedTab == 3,
                    isDark: isDark,
                    theme: theme,
                  ),
                ],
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

  Widget _buildTabPill({
    required int index,
    required IconData icon,
    required String label,
    required Color accent,
    required bool isSelected,
    required bool isDark,
    required ThemeData theme,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          setState(() => _selectedTab = index);
          HapticService.selection();
        },
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? AppColors.darkSurface : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isSelected
                ? Border.all(
                    color: accent.withValues(alpha: 0.45),
                    width: 1,
                  )
                : null,
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected
                    ? accent
                    : (isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? (isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary)
                      : (isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary),
                  letterSpacing: -0.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
