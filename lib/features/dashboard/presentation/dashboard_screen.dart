import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/file_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../common/widgets/app_card.dart';
import '../../common/widgets/drop_target_zone.dart';
import '../../common/widgets/metric_badge.dart';
import '../../history/data/history_repository.dart';
import '../../settings/data/settings_controller.dart';
import '../../document_scanner/domain/services/document_scanner_service.dart';
import '../../document_scanner/presentation/document_scanner_dialog.dart';

class DashboardScreen extends ConsumerWidget {
  final void Function(int tabIndex, {int subTab}) onNavigate;
  final Function(List<String> paths) onQuickImport;

  const DashboardScreen({
    super.key,
    required this.onNavigate,
    required this.onQuickImport,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final history = ref.watch(historyListProvider);
    final settings = ref.watch(settingsProvider);

    final totalConvertedBytes = history.fold<int>(
      0,
      (sum, e) => sum + e.outputBytes,
    );
    final totalOriginalBytes = history.fold<int>(
      0,
      (sum, e) => sum + e.inputTotalBytes,
    );

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero Welcome Banner
            LayoutBuilder(
              builder: (context, heroConstraints) {
                final isCompactHero = heroConstraints.maxWidth < 600;
                return Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(isCompactHero ? 18 : 28),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                          : [const Color(0xFFEFF6FF), Colors.white],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                    ),
                  ),
                  child: isCompactHero
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    color: AppColors.primaryBlue.withOpacity(0.08),
                                    child: Image.asset(
                                      'asset/icon.png',
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.picture_as_pdf_rounded,
                                        size: 28,
                                        color: AppColors.primaryBlue,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    '${AppConstants.appName} Pro',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryBlue.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.shield_outlined,
                                      size: 13,
                                      color: AppColors.primaryBlue,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      '100% Local & Offline • Zero Cloud Uploads',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primaryBlue,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Professional PDF creation, exact target-size compression, format conversion, and multi-file batch processing.',
                              style: TextStyle(
                                fontSize: 13,
                                color: theme.colorScheme.onSurface.withOpacity(0.65),
                              ),
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                width: 64,
                                height: 64,
                                color: AppColors.primaryBlue.withOpacity(0.08),
                                child: Image.asset(
                                  'asset/icon.png',
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.picture_as_pdf_rounded,
                                    size: 36,
                                    color: AppColors.primaryBlue,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 20),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.primaryBlue.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.shield_outlined,
                                              size: 13,
                                              color: AppColors.primaryBlue,
                                            ),
                                            SizedBox(width: 5),
                                            Text(
                                              '100% Local & Offline • Zero Cloud Uploads',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.primaryBlue,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '${AppConstants.appName} Pro',
                                    style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Professional PDF creation, exact target-size compression, format conversion, and multi-file batch processing.',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: theme.colorScheme.onSurface.withOpacity(
                                        0.65,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                );
              },
            ),

            const SizedBox(height: 24),

            // Drag and Drop Upload Canvas
            DropTargetZone(
              onFilesDropped: (paths) {
                if (paths.isNotEmpty) {
                  onQuickImport(paths);
                  onNavigate(1);
                } // Navigate to Image to PDF
              },
            ),

            const SizedBox(height: 28),

            // Quick Action Cards Grid
            Text(
              'Quick Feature Actions',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 14),

            LayoutBuilder(
              builder: (context, constraints) {
                final crossAxisCount = constraints.maxWidth > 1150
                    ? 5
                    : constraints.maxWidth > 850
                    ? 3
                    : constraints.maxWidth > 550
                    ? 2
                    : 1;

                return GridView.count(
                  crossAxisCount: crossAxisCount,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: crossAxisCount == 1 ? 2.05 : 1.30,
                  children: [
                    _FeatureQuickCard(
                      title: 'Image to PDF',
                      subtitle:
                          'Target size optimizer, layouts, margins & metadata',
                      icon: Icons.picture_as_pdf_outlined,
                      color: AppColors.primaryBlue,
                      onTap: () => onNavigate(1),
                    ),
                    _FeatureQuickCard(
                      title: 'Image Converter',
                      subtitle: 'Batch convert PNG, JPG, WEBP, BMP, TIFF, GIF',
                      icon: Icons.transform_outlined,
                      color: AppColors.accentCyan,
                      onTap: () => onNavigate(2, subTab: 0),
                    ),
                    _FeatureQuickCard(
                      title: 'Image Resizer',
                      subtitle: 'Exact W×H, %, presets, Lanczos interpolation',
                      icon: Icons.aspect_ratio_outlined,
                      color: AppColors.accentPurple,
                      onTap: () => onNavigate(2, subTab: 1),
                    ),
                    _FeatureQuickCard(
                      title: 'Image Compressor',
                      subtitle:
                          'Strict target KB/MB reduction & quality tuning',
                      icon: Icons.compress_outlined,
                      color: AppColors.successGreen,
                      onTap: () => onNavigate(2, subTab: 2),
                    ),
                    _FeatureQuickCard(
                      title: 'Passport Studio',
                      subtitle:
                          'Biometric 300/600 DPI, 4R/A4 print grids & presets',
                      icon: Icons.badge_outlined,
                      color: AppColors.warningOrange,
                      onTap: () => onNavigate(2, subTab: 3),
                    ),
                    _FeatureQuickCard(
                      title: 'Document Scanner',
                      subtitle:
                          '4-corner perspective crop, deskew & clean document filters',
                      icon: Icons.crop_free_rounded,
                      color: const Color(0xFF10B981),
                      onTap: () async {
                        final images = await FileService.pickImages();
                        if (images.isNotEmpty && context.mounted) {
                          final outDir = await FileService.getEffectiveOutputDirectory(
                            ref.read(settingsProvider).defaultOutputDirectory,
                          );
                          if (!context.mounted) return;
                          final result = await showDialog<DocumentScannerResult>(
                            context: context,
                            barrierDismissible: false,
                            builder: (ctx) => DocumentScannerDialog(
                              imagePath: images.first,
                              defaultOutputDirectory: outDir,
                            ),
                          );
                          if (result != null && result.isSuccess) {
                            onQuickImport([result.outputPath]);
                            onNavigate(1);
                          }
                        }
                      },
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 28),

            // Statistics & Storage Info Row
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth > 700;
                return isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildStorageCard(
                              context,
                              settings,
                              totalConvertedBytes,
                              totalOriginalBytes,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: _buildSupportedFormatsCard(context)),
                        ],
                      )
                    : Column(
                        children: [
                          _buildStorageCard(
                            context,
                            settings,
                            totalConvertedBytes,
                            totalOriginalBytes,
                          ),
                          const SizedBox(height: 16),
                          _buildSupportedFormatsCard(context),
                        ],
                      );
              },
            ),

            const SizedBox(height: 28),

            // Recent Conversions Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Conversions',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (history.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => onNavigate(4), // History tab
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    label: const Text('View All'),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            if (history.isEmpty)
              AppCard(
                padding: const EdgeInsets.symmetric(
                  vertical: 36,
                  horizontal: 20,
                ),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.history_toggle_off,
                        size: 40,
                        color: theme.colorScheme.onSurface.withOpacity(0.3),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No conversions yet',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface.withOpacity(0.7),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Your processed documents and images will appear here.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurface.withOpacity(0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: history.take(4).length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = history[index];
                  return AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.description_outlined,
                            color: AppColors.primaryBlue,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                FileUtils.getFileName(item.outputFile),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  MetricBadge(label: item.operationType),
                                  MetricBadge(
                                    label: FileUtils.formatBytes(
                                      item.outputBytes,
                                    ),
                                  ),
                                  if (item.reductionPercentage > 0)
                                    MetricBadge(
                                      label:
                                          '-${item.reductionPercentage.toStringAsFixed(1)}%',
                                      color: Colors.green.withOpacity(0.12),
                                      textColor: Colors.green.shade700,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.folder_open_outlined,
                            size: 18,
                          ),
                          tooltip: 'Open Output Directory',
                          onPressed: () async {
                            final outDir =
                                await FileService.getEffectiveOutputDirectory(
                              settings.defaultOutputDirectory,
                            );
                            FileService.openDirectory(outDir);
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.share_outlined, size: 18),
                          tooltip: 'Share File',
                          onPressed: () =>
                              FileService.shareFile(item.outputFile),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStorageCard(
    BuildContext context,
    AppSettings settings,
    int totalConverted,
    int totalOriginal,
  ) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.folder_outlined,
                color: AppColors.primaryBlue,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Storage & Output',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Processed Total:',
                style: TextStyle(
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                  fontSize: 13,
                ),
              ),
              Text(
                FileUtils.formatBytes(totalConverted),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Saved Data Space:',
                style: TextStyle(
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                  fontSize: 13,
                ),
              ),
              Text(
                totalOriginal > totalConverted
                    ? FileUtils.formatBytes(totalOriginal - totalConverted)
                    : '0 B',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.successGreen,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Text(
            'Default Folder: ${settings.defaultOutputDirectory.isNotEmpty ? settings.defaultOutputDirectory : 'Resolving default location...'}',
            style: TextStyle(
              fontSize: 11.5,
              color: theme.colorScheme.onSurface.withOpacity(0.55),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildSupportedFormatsCard(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.check_circle_outline,
                color: AppColors.accentCyan,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Supported Formats',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: AppConstants.supportedImageExtensions.map((ext) {
              return MetricBadge(label: ext.toUpperCase());
            }).toList(),
          ),
          const SizedBox(height: 12),
          Text(
            'Native decoders for all standard camera & raster images.',
            style: TextStyle(
              fontSize: 11.5,
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureQuickCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _FeatureQuickCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              Icon(
                Icons.arrow_forward_rounded,
                size: 16,
                color: theme.colorScheme.onSurface.withOpacity(0.4),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurface.withOpacity(0.6),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
