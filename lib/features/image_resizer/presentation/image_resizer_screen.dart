import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import '../../../core/constants/app_constants.dart';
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
import '../domain/models/resizer_config.dart';
import '../domain/services/image_resizer_service.dart';

class ImageResizerScreen extends ConsumerStatefulWidget {
  const ImageResizerScreen({super.key});

  @override
  ConsumerState<ImageResizerScreen> createState() => _ImageResizerScreenState();
}

class _ImageResizerScreenState extends ConsumerState<ImageResizerScreen> {
  final List<AppImageFile> _images = [];
  bool _isLoading = false;
  bool _isResizing = false;
  double _resizeProgress = 0.0;

  ResizerConfig _config = const ResizerConfig();
  final TextEditingController _widthController = TextEditingController(
    text: '1920',
  );
  final TextEditingController _heightController = TextEditingController(
    text: '1080',
  );
  final TextEditingController _percentageController = TextEditingController(
    text: '50',
  );

  @override
  void dispose() {
    _widthController.dispose();
    _heightController.dispose();
    _percentageController.dispose();
    super.dispose();
  }

  /// Syncs `_config` immediately with text input controllers so live output
  /// dimension badges (`oldW×oldH → newW×newH px`) update instantaneously!
  void _syncConfigWithControllers() {
    final parsedW = int.tryParse(_widthController.text.trim());
    final parsedH = int.tryParse(_heightController.text.trim());
    final parsedPct = int.tryParse(_percentageController.text.trim());

    setState(() {
      _config = _config.copyWith(
        targetWidth:
            (parsedW != null && parsedW > 0) ? parsedW : _config.targetWidth,
        targetHeight:
            (parsedH != null && parsedH > 0) ? parsedH : _config.targetHeight,
        percentage: (parsedPct != null && parsedPct > 0)
            ? parsedPct.clamp(1, 500)
            : _config.percentage,
      );
    });
  }

  Future<void> _importFiles(List<String> paths) async {
    setState(() => _isLoading = true);
    try {
      for (final path in paths) {
        if (FileUtils.isImageFile(path)) {
          final img = await ImageUtils.inspectAndLoadImage(path);
          if (mounted) setState(() => _images.add(img));
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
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

  Future<void> _startBatchResize() async {
    if (_images.isEmpty) return;

    final settings = ref.read(settingsProvider);
    final outDir = await FileService.getEffectiveOutputDirectory(
      settings.defaultOutputDirectory,
    );

    final targetW = int.tryParse(_widthController.text) ?? 1920;
    final targetH = int.tryParse(_heightController.text) ?? 1080;
    final pct = int.tryParse(_percentageController.text) ?? 50;

    final config = _config.copyWith(
      targetWidth: targetW,
      targetHeight: targetH,
      percentage: pct,
    );

    setState(() {
      _isResizing = true;
      _resizeProgress = 0.0;
    });

    int successCount = 0;
    int totalInBytes = 0;
    int totalOutBytes = 0;
    String? lastOutputPath;
    final total = _images.length;

    for (int i = 0; i < total; i++) {
      final img = _images[i];
      final taskId = 'resize_${DateTime.now().millisecondsSinceEpoch}_$i';

      ref.read(batchEngineProvider.notifier).addTask(
            BatchTask(
              id: taskId,
              title: img.name,
              inputFilePath: img.path,
              inputSizeBytes: img.sizeBytes,
              outputFormat: img.format.toUpperCase(),
              createdAt: DateTime.now(),
            ),
          );

      final result = await ImageResizerService.resizeImage(
        imageFile: img,
        config: config,
        outputDirectory: outDir,
      );

      if (result.isSuccess) {
        successCount++;
        totalInBytes += result.originalBytes;
        totalOutBytes += result.resizedBytes;
        lastOutputPath = result.outputPath;

        ref.read(batchEngineProvider.notifier).completeTask(
              taskId: taskId,
              outputFilePath: result.outputPath,
              outputSizeBytes: result.resizedBytes,
            );

        await ref.read(historyListProvider.notifier).addEntry(
              HistoryEntry(
                id: taskId,
                operationType:
                    'Resize (${result.newWidth}×${result.newHeight})',
                inputFiles: [img.path],
                outputFile: result.outputPath,
                inputTotalBytes: result.originalBytes,
                outputBytes: result.resizedBytes,
                timestamp: DateTime.now(),
                duration: result.duration,
                isSuccess: true,
              ),
            );
      } else {
        ref.read(batchEngineProvider.notifier).failTask(
              taskId: taskId,
              errorMessage: result.errorMessage ?? 'Resize failed',
            );
      }

      if (mounted) {
        setState(() {
          _resizeProgress = (i + 1) / total;
        });
      }
    }

    if (!mounted) return;
    setState(() => _isResizing = false);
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

      _showBatchResizeDialog(
        successCount: successCount,
        totalCount: total,
        totalInBytes: totalInBytes,
        totalOutBytes: totalOutBytes,
        outDir: outDir,
        lastOutputPath: lastOutputPath,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to resize selected images.'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  void _showBatchResizeDialog({
    required int successCount,
    required int totalCount,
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
                  'Resize Complete',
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
                  'Resized $successCount of $totalCount images using ${_config.interpolation.label} sampling.',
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
                        'Original Total:',
                        FileUtils.formatBytes(totalInBytes),
                      ),
                      const SizedBox(height: 6),
                      _metricLine(
                        'Resized Total:',
                        FileUtils.formatBytes(totalOutBytes),
                        accent: AppColors.accentPurple,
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
    final modePill = _config.mode == ResizeMode.percentage
        ? 'SCALE: ${_config.percentage}%'
        : 'TARGET: ${_config.targetWidth}×${_config.targetHeight} PX';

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
                      color: AppColors.accentPurple.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.accentPurple.withValues(alpha: 0.48),
                      ),
                    ),
                    child: Text(
                      modePill,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.45,
                        color: Color(0xFFD8B4FE),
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
                      color: AppColors.accentPurple.withValues(alpha: 0.24),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.aspect_ratio_rounded,
                      color: Color(0xFFD8B4FE),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Image Resizer & Scaler',
                          style: TextStyle(
                            fontSize: isDesktop ? 21 : 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'High-precision resizing with Lanczos, Bicubic & Bilinear interpolation, aspect-ratio lock & post-sharpening.',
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
          title: 'Drag & Drop Images to Resize',
          onFilesDropped: _importFiles,
        ),

        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: LinearProgressIndicator(),
          ),

        if (_isResizing) ...[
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
                      'Resizing Images...',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${(_resizeProgress * 100).toInt()}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.accentPurple,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: _resizeProgress,
                  borderRadius: BorderRadius.circular(6),
                ),
              ],
            ),
          ),
        ],

        if (_images.isNotEmpty) ...[
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Images to Resize (${_images.length})',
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
              final outDims = _config.calculateDimensions(
                img.width,
                img.height,
              );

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
                              MetricBadge(
                                label: '${img.width}×${img.height} px',
                              ),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 12,
                                color: Colors.grey,
                              ),
                              MetricBadge(
                                label: '${outDims.width}×${outDims.height} px',
                                color: AppColors.accentPurple
                                    .withValues(alpha: 0.14),
                                textColor: AppColors.accentPurple,
                              ),
                              MetricBadge(
                                label: FileUtils.formatBytes(img.sizeBytes),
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
                color: AppColors.accentPurple.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.tune_rounded,
                size: 18,
                color: AppColors.accentPurple,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Resize Settings',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.25,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        DropdownButtonFormField<ResizeMode>(
          key: ValueKey(_config.mode),
          isExpanded: true,
          initialValue: _config.mode,
          decoration: const InputDecoration(labelText: 'Resize Mode'),
          items: ResizeMode.values.map((m) {
            return DropdownMenuItem(
              value: m,
              child: Text(m.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(mode: val));
            }
          },
        ),
        const SizedBox(height: 14),

        if (_config.mode == ResizeMode.exactDimensions) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _widthController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Width (px)'),
                  onChanged: (_) => _syncConfigWithControllers(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _heightController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Height (px)'),
                  onChanged: (_) => _syncConfigWithControllers(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkSurfaceSecondary.withValues(alpha: 0.45)
                  : AppColors.lightSurfaceSecondary,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Material(
              color: Colors.transparent,
              child: SwitchListTile(
                dense: true,
                title: const Text(
                  'Lock Aspect Ratio',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                value: _config.lockAspectRatio,
                onChanged: (v) => setState(
                  () => _config = _config.copyWith(lockAspectRatio: v),
                ),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ] else if (_config.mode == ResizeMode.percentage) ...[
          TextField(
            controller: _percentageController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Scale Percentage (%)',
              suffixText: '%',
            ),
            onChanged: (_) => _syncConfigWithControllers(),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [25, 50, 75, 150, 200].map((pct) {
              final selected = _config.percentage == pct;
              return ChoiceChip(
                selected: selected,
                showCheckmark: false,
                label: Text(
                  '$pct%',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : null,
                  ),
                ),
                selectedColor: AppColors.accentPurple,
                onSelected: (_) {
                  HapticService.selection();
                  _percentageController.text = pct.toString();
                  _syncConfigWithControllers();
                },
              );
            }).toList(),
          ),
        ],

        const SizedBox(height: 16),
        const Text(
          'Presets Dimensions',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: AppConstants.resizerPresets.take(6).map((preset) {
            final pW = preset['width'] as int;
            final pH = preset['height'] as int;
            final isSelected = _config.mode == ResizeMode.exactDimensions &&
                _config.targetWidth == pW &&
                _config.targetHeight == pH;

            return InkWell(
              onTap: () {
                HapticService.selection();
                setState(() {
                  _widthController.text = pW.toString();
                  _heightController.text = pH.toString();
                  _config = _config.copyWith(
                    mode: ResizeMode.exactDimensions,
                    targetWidth: pW,
                    targetHeight: pH,
                  );
                });
              },
              borderRadius: BorderRadius.circular(7),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5.5),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.accentPurple
                      : Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.accentPurple
                        : Colors.grey.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  preset['label'] as String,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : null,
                  ),
                ),
              ),
            );
          }).toList(),
        ),

        const SizedBox(height: 18),
        const Divider(height: 1),
        const SizedBox(height: 18),

        // Fit mode
        DropdownButtonFormField<FitMode>(
          key: ValueKey(_config.fitMode),
          isExpanded: true,
          initialValue: _config.fitMode,
          decoration: const InputDecoration(labelText: 'Fit Mode'),
          items: FitMode.values.map((f) {
            return DropdownMenuItem(
              value: f,
              child: Text(f.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(fitMode: val));
            }
          },
        ),
        const SizedBox(height: 12),

        // Interpolation
        DropdownButtonFormField<InterpolationType>(
          key: ValueKey(_config.interpolation),
          isExpanded: true,
          initialValue: _config.interpolation,
          decoration: const InputDecoration(labelText: 'Interpolation Quality'),
          items: InterpolationType.values.map((i) {
            return DropdownMenuItem(
              value: i,
              child: Text(i.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(interpolation: val));
            }
          },
        ),
        const SizedBox(height: 14),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.darkSurfaceSecondary.withValues(alpha: 0.45)
                : AppColors.lightSurfaceSecondary,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Material(
            color: Colors.transparent,
            child: SwitchListTile(
              dense: true,
              title: const Text(
                'Post-Resize Sharpening',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Enhances edge clarity after downscaling',
                style: TextStyle(fontSize: 11),
              ),
              value: _config.sharpenAfterResize,
              onChanged: (v) => setState(
                () => _config = _config.copyWith(sharpenAfterResize: v),
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),

        const SizedBox(height: 24),

        // Execution Button
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            onPressed:
                _isResizing || _images.isEmpty ? null : _startBatchResize,
            icon: _isResizing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.aspect_ratio_rounded, size: 20),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _isResizing
                    ? 'Resizing Images...'
                    : 'Resize ${_images.length} Images',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
