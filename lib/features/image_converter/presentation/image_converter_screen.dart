import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import '../../../core/models/app_image_file.dart';
import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/services/review_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../../core/utils/image_utils.dart';
import '../../batch_engine/data/batch_engine_controller.dart';
import '../../batch_engine/domain/models/batch_task.dart';
import '../../common/widgets/app_card.dart';
import '../../common/widgets/drop_target_zone.dart';
import '../../common/widgets/image_preview_dialog.dart';
import '../../common/widgets/metric_badge.dart';
import '../../history/data/history_repository.dart';
import '../../history/domain/models/history_entry.dart';
import '../../settings/data/settings_controller.dart';
import '../domain/models/converter_config.dart';
import '../domain/services/image_converter_service.dart';

class ImageConverterScreen extends ConsumerStatefulWidget {
  const ImageConverterScreen({super.key});

  @override
  ConsumerState<ImageConverterScreen> createState() =>
      _ImageConverterScreenState();
}

class _ImageConverterScreenState extends ConsumerState<ImageConverterScreen> {
  final List<AppImageFile> _images = [];
  bool _isLoadingImages = false;
  bool _isConverting = false;
  double _conversionProgress = 0.0;

  ConverterConfig _config = const ConverterConfig();
  final TextEditingController _prefixController = TextEditingController();
  final TextEditingController _suffixController = TextEditingController();

  @override
  void dispose() {
    _prefixController.dispose();
    _suffixController.dispose();
    super.dispose();
  }

  Future<void> _importFiles(List<String> paths) async {
    setState(() => _isLoadingImages = true);
    try {
      for (final path in paths) {
        if (FileUtils.isImageFile(path)) {
          final img = await ImageUtils.inspectAndLoadImage(path);
          if (mounted) setState(() => _images.add(img));
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingImages = false);
        HapticService.selection();
      }
      final activePaths = _images.map((e) => e.path).toSet();
      FileService.pruneOrphanedCache(activePaths: activePaths).ignore();
    }
  }

  void _rotateImage(int index, int delta) {
    if (index < 0 || index >= _images.length) return;
    HapticService.selection();
    setState(() {
      final cur = _images[index];
      _images[index] = cur.copyWith(
        rotationDegrees: (cur.rotationDegrees + delta) % 360,
      );
    });
  }

  void _removeImage(int index) {
    if (index >= 0 && index < _images.length) {
      final removed = _images.removeAt(index);
      setState(() {});
      FileService.deleteFileIfCached(removed.path).ignore();
    }
  }

  void _clearAll() {
    final paths = _images.map((e) => e.path).toList();
    setState(() => _images.clear());
    for (final path in paths) {
      FileService.deleteFileIfCached(path).ignore();
    }
    FileService.pruneOrphanedCache(activePaths: const {}).ignore();
    FileService.clearTemporaryPickerFiles().ignore();
  }

  Future<void> _startBatchConversion() async {
    if (_images.isEmpty) return;

    final settings = ref.read(settingsProvider);
    final outDir = await FileService.getEffectiveOutputDirectory(
      settings.defaultOutputDirectory,
    );

    final config = _config.copyWith(
      customPrefix: _prefixController.text.trim().isEmpty
          ? null
          : _prefixController.text.trim(),
      customSuffix: _suffixController.text.trim().isEmpty
          ? null
          : _suffixController.text.trim(),
      outputDirectory: outDir,
    );

    setState(() {
      _isConverting = true;
      _conversionProgress = 0.0;
    });

    int successCount = 0;
    int totalInBytes = 0;
    int totalOutBytes = 0;
    String? lastOutputPath;
    final total = _images.length;

    for (int i = 0; i < total; i++) {
      final img = _images[i];
      final taskId = 'conv_${DateTime.now().millisecondsSinceEpoch}_$i';

      ref.read(batchEngineProvider.notifier).addTask(
            BatchTask(
              id: taskId,
              title: img.name,
              inputFilePath: img.path,
              inputSizeBytes: img.sizeBytes,
              outputFormat: config.targetFormat.extension.toUpperCase(),
              createdAt: DateTime.now(),
            ),
          );

      final result = await ImageConverterService.convertImage(
        imageFile: img,
        config: config,
        outputDirectory: outDir,
      );

      if (result.isSuccess) {
        successCount++;
        totalInBytes += result.originalBytes;
        totalOutBytes += result.convertedBytes;
        lastOutputPath = result.outputPath;

        ref.read(batchEngineProvider.notifier).completeTask(
              taskId: taskId,
              outputFilePath: result.outputPath,
              outputSizeBytes: result.convertedBytes,
            );

        await ref.read(historyListProvider.notifier).addEntry(
              HistoryEntry(
                id: taskId,
                operationType:
                    'Format Convert (${config.targetFormat.extension.toUpperCase()})',
                inputFiles: [img.path],
                outputFile: result.outputPath,
                inputTotalBytes: result.originalBytes,
                outputBytes: result.convertedBytes,
                timestamp: DateTime.now(),
                duration: result.duration,
                isSuccess: true,
              ),
            );
      } else {
        ref.read(batchEngineProvider.notifier).failTask(
              taskId: taskId,
              errorMessage: result.errorMessage ?? 'Conversion failed',
            );
      }

      if (mounted) {
        setState(() {
          _conversionProgress = (i + 1) / total;
        });
      }
    }

    if (!mounted) return;
    setState(() => _isConverting = false);
    final activePaths = _images.map((e) => e.path).toSet();
    FileService.pruneOrphanedCache(activePaths: activePaths).ignore();
    FileService.cleanTempProcessingDirectory().ignore();

    if (successCount > 0) {
      HapticService.success();
      if (settings.autoOpenAfterProcessing && lastOutputPath != null) {
        if (successCount == 1) {
          OpenFilex.open(lastOutputPath);
        } else {
          FileService.openDirectory(outDir);
        }
      }
      ref
          .read(settingsProvider.notifier)
          .incrementConversionCount()
          .then(ReviewService.checkAndPromptReview)
          .ignore();

      _showBatchCompletionDialog(
        successCount: successCount,
        totalCount: total,
        targetFormat: config.targetFormat.extension.toUpperCase(),
        totalInBytes: totalInBytes,
        totalOutBytes: totalOutBytes,
        outDir: outDir,
        lastOutputPath: lastOutputPath,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to convert selected images.'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  void _showBatchCompletionDialog({
    required int successCount,
    required int totalCount,
    required String targetFormat,
    required int totalInBytes,
    required int totalOutBytes,
    required String outDir,
    required String? lastOutputPath,
  }) {
    showDialog(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.successGreen.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.successGreen,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Batch Conversion Complete',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Converted $successCount of $totalCount images to $targetFormat.',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceSecondary.withValues(alpha: 0.55)
                        : AppColors.lightSurfaceSecondary,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          isDark ? AppColors.darkBorder : AppColors.lightBorder,
                    ),
                  ),
                  child: Column(
                    children: [
                      _metricLine(
                        'Source Total:',
                        FileUtils.formatBytes(totalInBytes),
                      ),
                      const SizedBox(height: 6),
                      _metricLine(
                        'Converted Total ($targetFormat):',
                        FileUtils.formatBytes(totalOutBytes),
                        accent: AppColors.accentCyan,
                      ),
                      const SizedBox(height: 6),
                      _metricLine(
                        'Saved Location:',
                        FileService.getFriendlyDirectoryLabel(outDir),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Done'),
                ),
                OutlinedButton.icon(
                  onPressed: () => FileService.openDirectory(outDir),
                  icon: const Icon(Icons.folder_open_outlined, size: 16),
                  label: const Text('Open Folder'),
                ),
                if (lastOutputPath != null) ...[
                  if (successCount == 1)
                    OutlinedButton.icon(
                      onPressed: () => FileService.shareFile(lastOutputPath),
                      icon: const Icon(Icons.share_outlined, size: 16),
                      label: const Text('Share'),
                    ),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      OpenFilex.open(lastOutputPath);
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(successCount == 1 ? 'Open Image' : 'View Last'),
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _metricLine(String label, String value, {Color? accent}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: Colors.grey),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.8,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 900;

    if (!isDesktop) {
      return Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildWorkspaceContent(context, false),
              const SizedBox(height: 20),
              AppCard(
                padding: const EdgeInsets.all(18),
                child: _buildConfigContent(context, false),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: _buildWorkspaceContent(context, true),
            ),
          ),
          Container(
            width: 364,
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              border: Border(
                left: BorderSide(
                  color: Theme.of(context).dividerColor,
                  width: 1,
                ),
              ),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: _buildConfigContent(context, true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopActionButtons() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () async {
            final photo = await FileService.captureImageFromCamera();
            if (photo != null) _importFiles([photo]);
          },
          icon: const Icon(Icons.camera_alt_outlined, size: 17),
          label: const Text('Camera'),
        ),
        ElevatedButton.icon(
          onPressed: () async {
            final picked = await FileService.pickImages();
            if (picked.isNotEmpty) _importFiles(picked);
          },
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
          label: const Text('Add Images'),
        ),
        TextButton.icon(
          onPressed: _clearAll,
          style: TextButton.styleFrom(foregroundColor: AppColors.errorRed),
          icon: const Icon(Icons.clear_all_rounded, size: 17),
          label: const Text('Clear All'),
        ),
      ],
    );
  }

  Widget _buildWorkspaceContent(BuildContext context, bool isDesktop) {
    final totalBytes = _images.fold<int>(0, (s, e) => s + e.sizeBytes);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Obsidian Studio Header Card
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(isDesktop ? 22 : 18),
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
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.10),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentCyan.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.accentCyan.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      'TARGET: ${_config.targetFormat.extension.toUpperCase()}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.45,
                        color: Color(0xFF67E8F9),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '${_images.length} FILES • ${FileUtils.formatBytes(totalBytes)}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.accentCyan.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.transform_rounded,
                      color: Color(0xFF67E8F9),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Image Format Converter',
                          style: TextStyle(
                            fontSize: isDesktop ? 21 : 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Batch convert between JPG, PNG, WEBP, BMP, TIFF & GIF with lossless or custom quality encoding.',
                          style: TextStyle(
                            fontSize: 12.2,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (_images.isNotEmpty) ...[
          const SizedBox(height: 14),
          _buildTopActionButtons(),
        ],

        const SizedBox(height: 18),

        DropTargetZone(
          isCompact: _images.isNotEmpty,
          title: 'Drag & Drop Images for Batch Conversion',
          onFilesDropped: _importFiles,
        ),

        if (_isConverting) ...[
          const SizedBox(height: 18),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Conversion in Progress...',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${(_conversionProgress * 100).toInt()}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.accentCyan,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: _conversionProgress,
                  borderRadius: BorderRadius.circular(6),
                ),
              ],
            ),
          ),
        ],

        if (_isLoadingImages)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          ),

        if (_images.isNotEmpty) ...[
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Selected Images (${_images.length})',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                FileUtils.formatBytes(totalBytes),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _images.length,
            separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final img = _images[index];
              return AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () {
                        ImagePreviewDialog.show(
                          context,
                          imageFile: img,
                          onRotateLeft: () => _rotateImage(index, 270),
                          onRotateRight: () => _rotateImage(index, 90),
                          onDelete: () => _removeImage(index),
                        );
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 48,
                          height: 48,
                          color: Colors.black12,
                          child: RotatedBox(
                            quarterTurns: (img.rotationDegrees ~/ 90) % 4,
                            child: img.thumbnailBytes != null
                                ? Image.memory(
                                    img.thumbnailBytes!,
                                    fit: BoxFit.cover,
                                  )
                                : Image.file(
                                    File(img.path),
                                    fit: BoxFit.cover,
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            img.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.3,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              MetricBadge(label: img.format.toUpperCase()),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 12,
                                color: Colors.grey,
                              ),
                              MetricBadge(
                                label: _config.targetFormat.extension
                                    .toUpperCase(),
                                color: AppColors.accentCyan
                                    .withValues(alpha: 0.14),
                                textColor: AppColors.accentCyan,
                              ),
                              MetricBadge(
                                label: FileUtils.formatBytes(img.sizeBytes),
                              ),
                              if (img.width > 0 && img.height > 0)
                                MetricBadge(
                                  label: '${img.width}×${img.height}',
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Colors.grey,
                      ),
                      tooltip: 'Remove',
                      onPressed: () => _removeImage(index),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildConfigContent(BuildContext context, bool isDesktop) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppColors.accentCyan.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.tune_rounded,
                size: 18,
                color: AppColors.accentCyan,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Target Format Settings',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.25,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Quick Format Selector Grid Pills
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: TargetImageFormat.values.map((f) {
            final selected = _config.targetFormat == f;
            return ChoiceChip(
              selected: selected,
              showCheckmark: false,
              label: Text(
                f.extension.toUpperCase(),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : null,
                ),
              ),
              selectedColor: AppColors.accentCyan,
              onSelected: (_) {
                HapticService.selection();
                setState(() => _config = _config.copyWith(targetFormat: f));
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 14),

        DropdownButtonFormField<TargetImageFormat>(
          key: ValueKey(_config.targetFormat),
          isExpanded: true,
          initialValue: _config.targetFormat,
          decoration: const InputDecoration(labelText: 'Convert To Format'),
          items: TargetImageFormat.values.map((f) {
            return DropdownMenuItem(
              value: f,
              child: Text(f.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(targetFormat: val));
            }
          },
        ),
        const SizedBox(height: 16),

        // Format-specific settings
        if (_config.targetFormat == TargetImageFormat.jpg) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkSurfaceSecondary.withValues(alpha: 0.45)
                  : AppColors.lightSurfaceSecondary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'JPEG Quality:',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${_config.jpegQuality}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.accentCyan,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: _config.jpegQuality.toDouble(),
                  min: 10,
                  max: 100,
                  divisions: 90,
                  onChanged: (v) => setState(
                    () => _config = _config.copyWith(jpegQuality: v.round()),
                  ),
                ),
              ],
            ),
          ),
        ] else if (_config.targetFormat == TargetImageFormat.png) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkSurfaceSecondary.withValues(alpha: 0.45)
                  : AppColors.lightSurfaceSecondary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Compression Level (0-9):',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${_config.pngCompressionLevel}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.accentCyan,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: _config.pngCompressionLevel.toDouble(),
                  min: 0,
                  max: 9,
                  divisions: 9,
                  onChanged: (v) => setState(
                    () => _config =
                        _config.copyWith(pngCompressionLevel: v.round()),
                  ),
                ),
              ],
            ),
          ),
        ] else if (_config.targetFormat == TargetImageFormat.webp) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkSurfaceSecondary.withValues(alpha: 0.45)
                  : AppColors.lightSurfaceSecondary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Material(
                  color: Colors.transparent,
                  child: SwitchListTile(
                    dense: true,
                    title: const Text(
                      'Lossless WebP',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    value: _config.webpLossless,
                    onChanged: (v) => setState(
                      () => _config = _config.copyWith(webpLossless: v),
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (!_config.webpLossless) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'WebP Quality:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${_config.webpQuality}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.accentCyan,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: _config.webpQuality.toDouble(),
                    min: 10,
                    max: 100,
                    divisions: 90,
                    onChanged: (v) => setState(
                      () => _config = _config.copyWith(webpQuality: v.round()),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        const SizedBox(height: 18),
        const Divider(height: 1),
        const SizedBox(height: 18),

        const Text(
          'Filename Customization',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _prefixController,
          decoration: const InputDecoration(
            labelText: 'Filename Prefix (Optional)',
            hintText: 'e.g. converted_',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _suffixController,
          decoration: const InputDecoration(
            labelText: 'Filename Suffix (Optional)',
            hintText: 'e.g. _hd',
          ),
        ),

        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            onPressed:
                _isConverting || _images.isEmpty ? null : _startBatchConversion,
            icon: _isConverting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.sync_alt_rounded, size: 20),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _isConverting
                    ? 'Converting...'
                    : 'Convert ${_images.length} Images',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
