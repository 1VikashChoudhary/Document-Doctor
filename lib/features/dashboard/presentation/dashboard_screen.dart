import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/file_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../common/widgets/app_card.dart';
import '../../common/widgets/drop_target_zone.dart';
import '../../common/widgets/metric_badge.dart';
import '../../history/data/history_repository.dart';
import '../../settings/data/settings_controller.dart';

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
    final savedBytes = totalOriginalBytes > totalConvertedBytes
        ? totalOriginalBytes - totalConvertedBytes
        : 0;

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, outerConstraints) {
          final isCompactPage = outerConstraints.maxWidth < 600;
          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: isCompactPage ? 16 : 26,
              vertical: isCompactPage ? 18 : 26,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1320),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Flagship Obsidian Studio Hero Banner
                    _buildObsidianHeroBanner(
                      context,
                      isCompact: isCompactPage,
                      totalJobs: history.length,
                      savedBytes: savedBytes,
                    ),

                    const SizedBox(height: 22),

                    // 2. Drag & Drop Studio Import Canvas
                    DropTargetZone(
                      onFilesDropped: (paths) {
                        if (paths.isNotEmpty) {
                          onQuickImport(paths);
                          onNavigate(2); // Navigate to Image to PDF
                        }
                      },
                    ),

                    const SizedBox(height: 26),

                    // 3. Quick Feature Actions Bento Grid
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 4,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryBlue,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Flexible(
                                child: Text(
                                  'Quick Feature Actions',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'PRO SUITE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    _buildResponsiveFeatureBento(context),

                    const SizedBox(height: 26),

                    // 4. Workspace Telemetry & Supported Formats Row
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth > 720;
                        return isWide
                            ? IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: _buildStorageCard(
                                        context,
                                        settings,
                                        totalConvertedBytes,
                                        savedBytes,
                                        history.length,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child:
                                          _buildSupportedFormatsCard(context),
                                    ),
                                  ],
                                ),
                              )
                            : Column(
                                children: [
                                  _buildStorageCard(
                                    context,
                                    settings,
                                    totalConvertedBytes,
                                    savedBytes,
                                    history.length,
                                  ),
                                  const SizedBox(height: 14),
                                  _buildSupportedFormatsCard(context),
                                ],
                              );
                      },
                    ),

                    const SizedBox(height: 26),

                    // 5. Recent Conversions Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 4,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: AppColors.accentCyan,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Flexible(
                                child: Text(
                                  'Recent Conversions',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (history.isNotEmpty)
                          TextButton.icon(
                            onPressed: () => onNavigate(5),
                            icon: const Icon(Icons.arrow_forward_rounded,
                                size: 16),
                            label: const Text('View All'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (history.isEmpty)
                      AppCard(
                        padding: const EdgeInsets.symmetric(
                          vertical: 34,
                          horizontal: 20,
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: (isDark
                                          ? Colors.white
                                          : AppColors.primaryBlue)
                                      .withValues(alpha: 0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.history_toggle_off_rounded,
                                  size: 32,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No conversions yet',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.8),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Your processed documents, scans, and optimized images will appear here.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.55),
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
                        separatorBuilder: (ctx, idx) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = history[index];
                          final exists = File(item.outputFile).existsSync();
                          final opStyle =
                              _operationVisualStyle(item.operationType);

                          return AppCard(
                            onTap: exists
                                ? () => OpenFilex.open(item.outputFile)
                                : null,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color:
                                        opStyle.color.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(
                                    opStyle.icon,
                                    color: opStyle.color,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        FileUtils.getFileName(item.outputFile),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                          letterSpacing: -0.15,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 5),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          MetricBadge(
                                            label: item.operationType,
                                            color: opStyle.color
                                                .withValues(alpha: 0.11),
                                            textColor: opStyle.color,
                                          ),
                                          MetricBadge(
                                            label: FileUtils.formatBytes(
                                              item.outputBytes,
                                            ),
                                          ),
                                          if (item.reductionPercentage > 0)
                                            MetricBadge(
                                              label:
                                                  '-${item.reductionPercentage.toStringAsFixed(1)}%',
                                              color: AppColors.successGreen
                                                  .withValues(alpha: 0.12),
                                              textColor: AppColors.successGreen,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (exists)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 18,
                                    ),
                                    tooltip: 'Open File',
                                    onPressed: () =>
                                        OpenFilex.open(item.outputFile),
                                  ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.folder_open_outlined,
                                    size: 18,
                                  ),
                                  tooltip: 'Open Output Directory',
                                  onPressed: () async {
                                    final parentDir =
                                        File(item.outputFile).parent.path;
                                    if (Directory(parentDir).existsSync()) {
                                      FileService.openDirectory(parentDir);
                                    } else {
                                      final outDir = await FileService
                                          .getEffectiveOutputDirectory(
                                        settings.defaultOutputDirectory,
                                      );
                                      FileService.openDirectory(outDir);
                                    }
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.share_outlined,
                                    size: 18,
                                  ),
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
            ),
          );
        },
      ),
    );
  }

  Widget _buildObsidianHeroBanner(
    BuildContext context, {
    required bool isCompact,
    required int totalJobs,
    required int savedBytes,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0B1120),
            Color(0xFF131E33),
            Color(0xFF0F252E),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.20),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: CustomPaint(
          painter: _DashboardHeroBackdropPainter(),
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Telemetry & Trust Pills
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successGreen.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.successGreen.withValues(alpha: 0.38),
                        ),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.shield_outlined,
                              size: 13,
                              color: Color(0xFF34D399),
                            ),
                            SizedBox(width: 5),
                            Text(
                              '100% LOCAL & OFFLINE • ZERO CLOUD',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.45,
                                color: Color(0xFF6EE7B7),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (totalJobs > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Text(
                          savedBytes > 0
                              ? '$totalJobs JOBS • ${FileUtils.formatBytes(savedBytes)} SAVED'
                              : '$totalJobs JOBS PROCESSED',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.35,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 18),

                // Main Brand Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            AppColors.primaryBlue,
                            AppColors.accentCyan,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color:
                                AppColors.primaryBlue.withValues(alpha: 0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Container(
                          width: isCompact ? 50 : 60,
                          height: isCompact ? 50 : 60,
                          padding: const EdgeInsets.all(3),
                          color: Colors.white,
                          child: Image.asset(
                            'asset/icon.png',
                            fit: BoxFit.contain,
                            errorBuilder: (ctx, err, stack) => Icon(
                              Icons.document_scanner_rounded,
                              size: isCompact ? 28 : 34,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppConstants.appName,
                            style: TextStyle(
                              fontSize: isCompact ? 21 : 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Commercial-grade smart document scanning, target-size PDF engineering, biometric ID studio & batch imaging.',
                            style: TextStyle(
                              fontSize: isCompact ? 12.5 : 13.8,
                              height: 1.38,
                              color: Colors.white.withValues(alpha: 0.74),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // Quick Studio Launch Bar (Horizontal side-by-side on mobile & desktop)
                _HeroStudioLaunchBar(
                  onNavigate: onNavigate,
                  isCompact: isCompact,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResponsiveFeatureBento(BuildContext context) {
    final items = <_FeatureItemData>[
      _FeatureItemData(
        title: 'Doc Scanner',
        subtitle:
            'Auto-edge detection, perspective deskew & Magic Color whitening',
        badge: 'AUTO-CAPTURE',
        icon: Icons.document_scanner_rounded,
        color: const Color(0xFF10B981),
        onTap: () => onNavigate(1),
      ),
      _FeatureItemData(
        title: 'Image to PDF',
        subtitle: 'Exact target KB optimizer, page layouts, margins & OCR',
        badge: 'CORE',
        icon: Icons.picture_as_pdf_outlined,
        color: AppColors.primaryBlue,
        onTap: () => onNavigate(2),
      ),
      _FeatureItemData(
        title: 'PDF Tools Suite',
        subtitle:
            'Merge, split, compress, sign, protect, Bates & 15+ utilities',
        badge: '15+ TOOLS',
        icon: Icons.handyman_outlined,
        color: const Color(0xFF6366F1),
        onTap: () => onNavigate(4),
      ),
      _FeatureItemData(
        title: 'Passport Studio',
        subtitle: 'ICAO biometric guides, 300/600 DPI, 4R & A4 print grids',
        badge: 'STUDIO',
        icon: Icons.badge_outlined,
        color: AppColors.warningOrange,
        onTap: () => onNavigate(3, subTab: 3),
      ),
      _FeatureItemData(
        title: 'Image Converter',
        subtitle: 'Batch convert PNG, JPG, WEBP, BMP, TIFF & GIF formats',
        badge: 'BATCH',
        icon: Icons.transform_outlined,
        color: AppColors.accentCyan,
        onTap: () => onNavigate(3, subTab: 0),
      ),
      _FeatureItemData(
        title: 'Image Resizer',
        subtitle: 'Exact W×H, percentage, social presets & Lanczos scaling',
        badge: 'LANCZOS',
        icon: Icons.aspect_ratio_outlined,
        color: AppColors.accentPurple,
        onTap: () => onNavigate(3, subTab: 1),
      ),
      _FeatureItemData(
        title: 'Image Compressor',
        subtitle: 'Strict KB/MB target size reduction & visual quality tuning',
        badge: 'OPTIMIZER',
        icon: Icons.compress_outlined,
        color: AppColors.successGreen,
        onTap: () => onNavigate(3, subTab: 2),
      ),
      _FeatureItemData(
        title: 'Activity History',
        subtitle: 'Inspect completed jobs, space savings, open folder & share',
        badge: 'LOGS',
        icon: Icons.history_rounded,
        color: const Color(0xFFEC4899),
        onTap: () => onNavigate(5),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 1060
            ? 4
            : constraints.maxWidth >= 560
                ? 2
                : 1;

        if (cols == 1) {
          return Column(
            children: [
              for (int i = 0; i < items.length; i++) ...[
                _FeatureQuickCard(data: items[i], isHorizontal: true),
                if (i < items.length - 1) const SizedBox(height: 10),
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (int r = 0; r < items.length; r += cols) {
          final slice = items.skip(r).take(cols).toList();
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int c = 0; c < cols; c++) ...[
                    Expanded(
                      child: c < slice.length
                          ? _FeatureQuickCard(
                              data: slice[c],
                              isHorizontal: false,
                            )
                          : const SizedBox.shrink(),
                    ),
                    if (c < cols - 1) const SizedBox(width: 14),
                  ],
                ],
              ),
            ),
          );
          if (r + cols < items.length) {
            rows.add(const SizedBox(height: 14));
          }
        }
        return Column(children: rows);
      },
    );
  }

  Widget _buildStorageCard(
    BuildContext context,
    AppSettings settings,
    int totalConverted,
    int savedBytes,
    int jobCount,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.folder_outlined,
                  color: AppColors.primaryBlue,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Storage & Output',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              MetricBadge(
                label: '$jobCount Jobs',
                color: AppColors.primaryBlue.withValues(alpha: 0.10),
                textColor: AppColors.primaryBlue,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkSurfaceSecondary.withValues(alpha: 0.55)
                  : AppColors.lightSurfaceSecondary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'Processed Total:',
                        style: TextStyle(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.65),
                          fontSize: 12.8,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      FileUtils.formatBytes(totalConverted),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'Saved Data Space:',
                        style: TextStyle(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.65),
                          fontSize: 12.8,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      savedBytes > 0 ? FileUtils.formatBytes(savedBytes) : '0 B',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.successGreen,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.save_alt_rounded,
                size: 14,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Default Folder: ${settings.defaultOutputDirectory.isNotEmpty ? settings.defaultOutputDirectory : 'Resolving default location...'}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSupportedFormatsCard(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.accentCyan.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.check_circle_outline_rounded,
                      color: AppColors.accentCyan,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Supported Formats',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ...AppConstants.supportedImageExtensions.map(
                    (ext) => MetricBadge(label: ext.toUpperCase()),
                  ),
                  MetricBadge(
                    label: 'PDF',
                    color: AppColors.primaryBlue.withValues(alpha: 0.12),
                    textColor: AppColors.primaryBlue,
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Hardware-isolated native decoders for camera photos, scans & vector PDFs.',
              style: TextStyle(
                fontSize: 11.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
              ),
            ),
          ),
        ],
      ),
    );
  }

  ({IconData icon, Color color}) _operationVisualStyle(String op) {
    final lower = op.toLowerCase();
    if (lower.contains('scan')) {
      return (
        icon: Icons.document_scanner_rounded,
        color: const Color(0xFF10B981),
      );
    }
    if (lower.contains('passport')) {
      return (icon: Icons.badge_outlined, color: AppColors.warningOrange);
    }
    if (lower.contains('convert')) {
      return (icon: Icons.transform_outlined, color: AppColors.accentCyan);
    }
    if (lower.contains('resize')) {
      return (icon: Icons.aspect_ratio_outlined, color: AppColors.accentPurple);
    }
    if (lower.contains('compress')) {
      return (icon: Icons.compress_outlined, color: AppColors.successGreen);
    }
    return (icon: Icons.picture_as_pdf_outlined, color: AppColors.primaryBlue);
  }
}

class _FeatureItemData {
  final String title;
  final String subtitle;
  final String badge;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _FeatureItemData({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}

class _FeatureQuickCard extends StatelessWidget {
  final _FeatureItemData data;
  final bool isHorizontal;

  const _FeatureQuickCard({
    required this.data,
    required this.isHorizontal,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (isHorizontal) {
      return AppCard(
        onTap: data.onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: data.color.withValues(alpha: isDark ? 0.20 : 0.11),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(data.icon, color: data.color, size: 22),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          data.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: data.color.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          data.badge,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: data.color,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    data.subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.62),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.38),
            ),
          ],
        ),
      );
    }

    return AppCard(
      onTap: data.onTap,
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
                  color: data.color.withValues(alpha: isDark ? 0.20 : 0.11),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(data.icon, color: data.color, size: 22),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: data.color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  data.badge,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: data.color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      data.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        letterSpacing: -0.25,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.38),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                data.subtitle,
                style: TextStyle(
                  fontSize: 12.2,
                  height: 1.35,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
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

class _DashboardHeroBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 1;

    const step = 30.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Subtle radial emerald/blue studio glow on top-right
    final glowRect = Rect.fromCircle(
      center: Offset(size.width * 0.88, size.height * 0.18),
      radius: size.width * 0.35,
    );
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.accentCyan.withValues(alpha: 0.16),
          Colors.transparent,
        ],
      ).createShader(glowRect);
    canvas.drawRect(Offset.zero & size, glowPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HeroStudioLaunchBar extends StatelessWidget {
  final void Function(int index, {int subTab}) onNavigate;
  final bool isCompact;

  const _HeroStudioLaunchBar({
    required this.onNavigate,
    required this.isCompact,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 560;

        final scannerButton = _HeroStudioActionButton(
          title: 'Doc Scanner',
          badgeText: 'AUTO-CAPTURE',
          icon: Icons.document_scanner_rounded,
          gradientColors: const [
            Color(0xFF047857),
            Color(0xFF059669),
            Color(0xFF10B981),
          ],
          borderColor: const Color(0xFF34D399).withValues(alpha: 0.55),
          shadowColor: const Color(0xFF10B981).withValues(alpha: 0.38),
          iconBgColor: Colors.white.withValues(alpha: 0.22),
          iconBorderColor: Colors.white.withValues(alpha: 0.40),
          iconColor: Colors.white,
          badgeBgColor: Colors.black.withValues(alpha: 0.24),
          badgeTextColor: const Color(0xFFA7F3D0),
          isCompact: isCompact,
          onTap: () => onNavigate(1),
        );

        final pdfToolsButton = _HeroStudioActionButton(
          title: 'PDF Tools',
          badgeText: '15+ UTILITIES',
          icon: Icons.handyman_rounded,
          gradientColors: [
            const Color(0xFF1E293B).withValues(alpha: 0.92),
            const Color(0xFF0F172A).withValues(alpha: 0.98),
          ],
          borderColor: const Color(0xFF818CF8).withValues(alpha: 0.45),
          shadowColor: const Color(0xFF6366F1).withValues(alpha: 0.28),
          iconBgColor: const Color(0xFF6366F1).withValues(alpha: 0.30),
          iconBorderColor: const Color(0xFFA5B4FC).withValues(alpha: 0.40),
          iconColor: const Color(0xFFA5B4FC),
          badgeBgColor: const Color(0xFF6366F1).withValues(alpha: 0.28),
          badgeTextColor: const Color(0xFFC7D2FE),
          isCompact: isCompact,
          onTap: () => onNavigate(4),
        );

        if (isMobile) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: scannerButton),
                const SizedBox(width: 10),
                Expanded(child: pdfToolsButton),
              ],
            ),
          );
        }

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 220, child: scannerButton),
            const SizedBox(width: 12),
            SizedBox(width: 215, child: pdfToolsButton),
          ],
        );
      },
    );
  }
}

class _HeroStudioActionButton extends StatelessWidget {
  final String title;
  final String badgeText;
  final IconData icon;
  final List<Color> gradientColors;
  final Color borderColor;
  final Color shadowColor;
  final Color iconBgColor;
  final Color iconBorderColor;
  final Color iconColor;
  final Color badgeBgColor;
  final Color badgeTextColor;
  final bool isCompact;
  final VoidCallback onTap;

  const _HeroStudioActionButton({
    required this.title,
    required this.badgeText,
    required this.icon,
    required this.gradientColors,
    required this.borderColor,
    required this.shadowColor,
    required this.iconBgColor,
    required this.iconBorderColor,
    required this.iconColor,
    required this.badgeBgColor,
    required this.badgeTextColor,
    required this.isCompact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          splashColor: Colors.white.withValues(alpha: 0.20),
          highlightColor: Colors.white.withValues(alpha: 0.08),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 10 : 13,
              vertical: isCompact ? 10 : 12,
            ),
            child: Row(
              children: [
                // Glowing Icon Pod
                Container(
                  width: isCompact ? 32 : 36,
                  height: isCompact ? 32 : 36,
                  decoration: BoxDecoration(
                    color: iconBgColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: iconBorderColor,
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: isCompact ? 17 : 19,
                    color: iconColor,
                  ),
                ),
                SizedBox(width: isCompact ? 8 : 10),

                // Labels: Title + Micro Badge
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isCompact ? 12.5 : 14,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBgColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          badgeText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: isCompact ? 8 : 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.45,
                            color: badgeTextColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 4),

                // Subtle chevron arrow
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: isCompact ? 10 : 12,
                  color: Colors.white.withValues(alpha: 0.60),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
