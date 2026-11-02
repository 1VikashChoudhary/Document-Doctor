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
import '../domain/models/compressor_config.dart';
import '../domain/services/image_compressor_service.dart';

class ImageCompressorScreen extends ConsumerStatefulWidget {
  const ImageCompressorScreen({super.key});

  @override
  ConsumerState<ImageCompressorScreen> createState() =>
      _ImageCompressorScreenState();
}

class _ImageCompressorScreenState extends ConsumerState<ImageCompressorScreen> {
  final List<AppImageFile> _images = [];
  bool _isLoading = false;
  bool _isCompressing = false;
  double _compressProgress = 0.0;

  CompressorConfig _config = const CompressorConfig();
  final TextEditingController _targetSizeController = TextEditingController(
    text: '300',
  );
  String _unit = 'KB';

  @override
  void dispose() {
    _targetSizeController.dispose();
    super.dispose();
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

  int _calculateTargetKb() {
    final v = double.tryParse(_targetSizeController.text) ?? 300.0;
    if (_unit == 'MB') return (v * 1024).round().clamp(10, 500000);
    return v.round().clamp(10, 500000);
  }

  Future<void> _startBatchCompression() async {
    if (_images.isEmpty) return;

    final settings = ref.read(settingsProvider);
    final outDir = await FileService.getEffectiveOutputDirectory(
      settings.defaultOutputDirectory,
    );

    final config = _config.copyWith(targetSizeKb: _calculateTargetKb());

    setState(() {
      _isCompressing = true;
      _compressProgress = 0.0;
    });

    int successCount = 0;
    int totalInBytes = 0;
    int totalOutBytes = 0;
    String? lastOutputPath;
    final total = _images.length;

    for (int i = 0; i < total; i++) {
      final img = _images[i];
      final taskId = 'comp_${DateTime.now().millisecondsSinceEpoch}_$i';

      ref.read(batchEngineProvider.notifier).addTask(
            BatchTask(
              id: taskId,
              title: img.name,
              inputFilePath: img.path,
              inputSizeBytes: img.sizeBytes,
              outputFormat: 'JPG',
              createdAt: DateTime.now(),
            ),
          );

      final result = await ImageCompressorService.compressImage(
        imageFile: img,
        config: config,
        outputDirectory: outDir,
      );

      if (result.isSuccess) {
        successCount++;
        totalInBytes += result.originalBytes;
        totalOutBytes += result.compressedBytes;
        lastOutputPath = result.outputPath;

        ref.read(batchEngineProvider.notifier).completeTask(
              taskId: taskId,
              outputFilePath: result.outputPath,
              outputSizeBytes: result.compressedBytes,
            );

        await ref.read(historyListProvider.notifier).addEntry(
              HistoryEntry(
                id: taskId,
                operationType: 'Image Compress',
                inputFiles: [img.path],
                outputFile: result.outputPath,
                inputTotalBytes: result.originalBytes,
                outputBytes: result.compressedBytes,
                timestamp: DateTime.now(),
                duration: result.duration,
                isSuccess: true,
                notes: result.message,
              ),
            );
      } else {
        ref
            .read(batchEngineProvider.notifier)
            .failTask(taskId: taskId, errorMessage: result.message);
      }

      if (mounted) {
        setState(() {
          _compressProgress = (i + 1) / total;
        });
      }
    }

    if (!mounted) return;
    setState(() => _isCompressing = false);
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

      _showBatchCompressionDialog(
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
          content: Text('Failed to compress selected images.'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  void _showBatchCompressionDialog({
    required int successCount,
    required int totalCount,
    required int totalInBytes,
    required int totalOutBytes,
    required String outDir,
    required String? lastOutputPath,
  }) {
    final savedBytes =
        totalInBytes > totalOutBytes ? totalInBytes - totalOutBytes : 0;
    final savedPct =
        totalInBytes > 0 ? (savedBytes / totalInBytes) * 100.0 : 0.0;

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
                  'Compression Complete',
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
                  'Compressed $successCount of $totalCount images successfully.',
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
                        'Before Compression:',
                        FileUtils.formatBytes(totalInBytes),
                      ),
                      const SizedBox(height: 6),
                      _metricLine(
                        'After Compression:',
                        FileUtils.formatBytes(totalOutBytes),
                        accent: AppColors.primaryBlue,
                      ),
                      const SizedBox(height: 6),
                      _metricLine(
                        'Data Saved:',
                        '${FileUtils.formatBytes(savedBytes)} (-${savedPct.toStringAsFixed(1)}%)',
                        accent: AppColors.successGreen,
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
              fontWeight: FontWeight.w800,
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
    final totalBytes = _images.fold<int>(0, (sum, f) => sum + f.sizeBytes);

    if (!isDesktop) {
      return Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildWorkspaceContent(context, false, totalBytes),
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
              child: _buildWorkspaceContent(context, true, totalBytes),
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

  Widget _buildWorkspaceContent(
    BuildContext context,
    bool isDesktop,
    int totalBytes,
  ) {
    final targetPill = _config.mode == CompressMode.targetFileSize
        ? 'MAX TARGET: ${_calculateTargetKb()} KB'
        : 'QUALITY: ${_config.quality}%';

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
                      color: AppColors.successGreen.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.successGreen.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      targetPill,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.45,
                        color: Color(0xFF6EE7B7),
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
                      color: AppColors.successGreen.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.compress_rounded,
                      color: Color(0xFF6EE7B7),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Image Compressor',
                          style: TextStyle(
                            fontSize: isDesktop ? 21 : 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Strict iterative KB/MB target-size convergence, resolution scaling & EXIF privacy stripping.',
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
          title: 'Drag & Drop Images to Compress',
          onFilesDropped: _importFiles,
        ),

        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: LinearProgressIndicator(),
          ),

        if (_isCompressing) ...[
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
                      'Optimizing & Verifying Byte Limits...',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${(_compressProgress * 100).toInt()}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.successGreen,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: _compressProgress,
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
                'Selected Images (${_images.length})',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                'Combined: ${FileUtils.formatBytes(totalBytes)}',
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
                              MetricBadge(
                                label: FileUtils.formatBytes(img.sizeBytes),
                              ),
                              if (_config.mode ==
                                  CompressMode.targetFileSize) ...[
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 12,
                                  color: Colors.grey,
                                ),
                                MetricBadge(
                                  label: 'Target: ${_calculateTargetKb()} KB',
                                  color: AppColors.successGreen
                                      .withValues(alpha: 0.14),
                                  textColor: AppColors.successGreen,
                                ),
                              ],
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppColors.successGreen.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.tune_rounded,
                size: 18,
                color: AppColors.successGreen,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Compression Strategy',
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

        DropdownButtonFormField<CompressMode>(
          key: ValueKey(_config.mode),
          isExpanded: true,
          initialValue: _config.mode,
          decoration: const InputDecoration(labelText: 'Compression Method'),
          items: CompressMode.values.map((m) {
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
        const SizedBox(height: 16),

        if (_config.mode == CompressMode.targetFileSize) ...[
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppColors.successGreen.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: AppColors.successGreen.withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: AppColors.successGreen,
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Strict Target Output Size',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: AppColors.successGreen,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Iteratively converges on optimal resolution and JPEG quality to ensure final size ≤ target.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _targetSizeController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Target Limit',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(_unit),
                        isExpanded: true,
                        initialValue: _unit,
                        decoration: const InputDecoration(
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'KB', child: Text('KB')),
                          DropdownMenuItem(value: 'MB', child: Text('MB')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _unit = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _presetChip('50 KB', 50, 'KB'),
                    _presetChip('100 KB', 100, 'KB'),
                    _presetChip('200 KB', 200, 'KB'),
                    _presetChip('500 KB', 500, 'KB'),
                    _presetChip('1 MB', 1, 'MB'),
                    _presetChip('2 MB', 2, 'MB'),
                  ],
                ),
              ],
            ),
          ),
        ] else ...[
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
                      'Quality Level:',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${_config.quality}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.successGreen,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: _config.quality.toDouble(),
                  min: 10,
                  max: 100,
                  divisions: 90,
                  onChanged: (v) => setState(
                    () => _config = _config.copyWith(quality: v.round()),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 18),
        const Divider(height: 1),
        const SizedBox(height: 18),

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
                    'Resolution Scale:',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${(_config.maxResolutionScale * 100).round()}%',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.successGreen,
                    ),
                  ),
                ],
              ),
              Slider(
                value: _config.maxResolutionScale,
                min: 0.2,
                max: 1.0,
                divisions: 16,
                onChanged: (v) => setState(
                  () => _config = _config.copyWith(maxResolutionScale: v),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  dense: true,
                  title: const Text(
                    'Strip EXIF Metadata',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Saves space & protects privacy',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _config.stripMetadata,
                  onChanged: (v) => setState(
                    () => _config = _config.copyWith(stripMetadata: v),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            onPressed: _isCompressing || _images.isEmpty
                ? null
                : _startBatchCompression,
            icon: _isCompressing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.compress_rounded, size: 20),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _isCompressing
                    ? 'Compressing...'
                    : 'Compress ${_images.length} Images',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _presetChip(String label, int val, String unit) {
    final isSelected =
        _targetSizeController.text.trim() == val.toString() && _unit == unit;
    return InkWell(
      onTap: () {
        HapticService.selection();
        setState(() {
          _targetSizeController.text = val.toString();
          _unit = unit;
        });
      },
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.successGreen
              : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: isSelected
                ? AppColors.successGreen
                : Colors.grey.withValues(alpha: 0.3),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: isSelected ? Colors.white : null,
          ),
        ),
      ),
    );
  }
}
