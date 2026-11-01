import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  int _calculateTargetKb() {
    final v = double.tryParse(_targetSizeController.text) ?? 300.0;
    if (_unit == 'MB') return (v * 1024).round();
    return v.round().clamp(10, 500000);
  }

  Future<void> _startBatchCompression() async {
    if (_images.isEmpty) return;

    final settings = ref.read(settingsProvider);
    final outDir = await FileService.getEffectiveOutputDirectory(
      settings.defaultOutputDirectory,
    );

    final config = _config.copyWith(targetSizeKb: _calculateTargetKb());

    setState(() => _isCompressing = true);
    int successCount = 0;

    for (int i = 0; i < _images.length; i++) {
      final img = _images[i];
      final taskId = 'comp_${DateTime.now().millisecondsSinceEpoch}_$i';

      ref
          .read(batchEngineProvider.notifier)
          .addTask(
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
        ref
            .read(batchEngineProvider.notifier)
            .completeTask(
              taskId: taskId,
              outputFilePath: result.outputPath,
              outputSizeBytes: result.compressedBytes,
            );

        await ref
            .read(historyListProvider.notifier)
            .addEntry(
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
    }

    setState(() => _isCompressing = false);
    final activePaths = _images.map((e) => e.path).toSet();
    FileService.pruneOrphanedCache(activePaths: activePaths).ignore();
    FileService.cleanTempProcessingDirectory().ignore();

    if (mounted) {
      if (successCount > 0) {
        HapticService.success();
        ref
            .read(settingsProvider.notifier)
            .incrementConversionCount()
            .then(ReviewService.checkAndPromptReview)
            .ignore();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Successfully compressed $successCount of ${_images.length} images.',
          ),
          backgroundColor: AppColors.successGreen,
          action: SnackBarAction(
            label: 'Open Folder',
            textColor: Colors.white,
            onPressed: () => FileService.openDirectory(outDir),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 900;
    final totalBytes = _images.fold<int>(0, (sum, f) => sum + f.sizeBytes);

    if (!isDesktop) {
      // Mobile / Tablet Portrait Layout: Single responsive vertical scroll view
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

    // Desktop Layout: Side-by-side view
    return Scaffold(
      body: Row(
        children: [
          // Left: Image workspace & drop zone
          Expanded(
            flex: 3,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: _buildWorkspaceContent(context, true, totalBytes),
            ),
          ),

          // Right: Compression Settings Sidebar
          Container(
            width: 350,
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
        if (_images.isNotEmpty)
          TextButton.icon(
            onPressed: () {
              final paths = _images.map((e) => e.path).toList();
              setState(() => _images.clear());
              for (final p in paths) {
                FileService.deleteFileIfCached(p).ignore();
              }
              FileService.pruneOrphanedCache(activePaths: const {}).ignore();
              FileService.clearTemporaryPickerFiles().ignore();
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            icon: const Icon(Icons.clear_all, size: 16),
            label: const Text('Clear All'),
          ),
        OutlinedButton.icon(
          onPressed: () async {
            final photo = await FileService.captureImageFromCamera();
            if (photo != null) _importFiles([photo]);
          },
          icon: const Icon(Icons.camera_alt_outlined, size: 18),
          label: const Text('Camera'),
        ),
        ElevatedButton.icon(
          onPressed: () async {
            final picked = await FileService.pickImages();
            if (picked.isNotEmpty) _importFiles(picked);
          },
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
          label: const Text('Add Images'),
        ),
      ],
    );
  }

  Widget _buildWorkspaceContent(
    BuildContext context,
    bool isDesktop,
    int totalBytes,
  ) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isDesktop)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Image Compressor',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Reduce image size dramatically with target file-size optimization or quality controls',
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface.withOpacity(0.6),
                      ),
                    ),
                  ],
                ),
              ),
              if (_images.isNotEmpty) ...[
                const SizedBox(width: 12),
                _buildTopActionButtons(),
              ],
            ],
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Image Compressor',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Reduce image size dramatically with target file-size optimization or quality controls',
                style: TextStyle(
                  fontSize: 12.5,
                  color: theme.colorScheme.onSurface.withOpacity(0.6),
                ),
              ),
              if (_images.isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildTopActionButtons(),
              ],
            ],
          ),
        const SizedBox(height: 20),

        DropTargetZone(
          isCompact: _images.isNotEmpty,
          title: 'Drag & Drop Images to Compress',
          onFilesDropped: _importFiles,
        ),
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          ),

        const SizedBox(height: 24),

        if (_images.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Selected Images (${_images.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Combined: ${FileUtils.formatBytes(totalBytes)}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: theme.colorScheme.onSurface.withOpacity(0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _images.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final img = _images[index];
              return AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        width: 48,
                        height: 48,
                        color: Colors.black12,
                        child: img.thumbnailBytes != null
                            ? Image.memory(
                                img.thumbnailBytes!,
                                fit: BoxFit.cover,
                              )
                            : Image.file(File(img.path), fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            img.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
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
                                  Icons.arrow_forward,
                                  size: 12,
                                  color: Colors.grey,
                                ),
                                MetricBadge(
                                  label: 'Target: ${_calculateTargetKb()} KB',
                                  color: AppColors.primaryBlue.withOpacity(
                                    0.12,
                                  ),
                                  textColor: AppColors.primaryBlue,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: Colors.grey,
                      ),
                      onPressed: () {
                        if (index >= 0 && index < _images.length) {
                          final removed = _images.removeAt(index);
                          setState(() {});
                          FileService.deleteFileIfCached(removed.path).ignore();
                        }
                      },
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Compression Strategy',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),

        DropdownButtonFormField<CompressMode>(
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
            if (val != null)
              setState(() => _config = _config.copyWith(mode: val));
          },
        ),
        const SizedBox(height: 16),

        if (_config.mode == CompressMode.targetFileSize) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Strict Target Output Size',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: AppColors.primaryBlue,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Iteratively converges on optimal resolution and JPEG quality to ensure final size <= target.',
                  style: TextStyle(fontSize: 11.5),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _targetSizeController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Target Limit',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: _unit,
                        decoration: const InputDecoration(
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Quality Level:'),
              Text(
                '${_config.quality}%',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          Slider(
            value: _config.quality.toDouble(),
            min: 10,
            max: 100,
            divisions: 90,
            onChanged: (v) =>
                setState(() => _config = _config.copyWith(quality: v.round())),
          ),
        ],

        const Divider(height: 28),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Resolution Scale:'),
            Text(
              '${(_config.maxResolutionScale * 100).round()}%',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        Slider(
          value: _config.maxResolutionScale,
          min: 0.2,
          max: 1.0,
          divisions: 16,
          onChanged: (v) =>
              setState(() => _config = _config.copyWith(maxResolutionScale: v)),
        ),

        Material(
          color: Colors.transparent,
          child: SwitchListTile(
            title: const Text(
              'Strip EXIF Metadata',
              style: TextStyle(fontSize: 13.5),
            ),
            subtitle: const Text(
              'Saves space & protects privacy',
              style: TextStyle(fontSize: 11),
            ),
            value: _config.stripMetadata,
            onChanged: (v) =>
                setState(() => _config = _config.copyWith(stripMetadata: v)),
            contentPadding: EdgeInsets.zero,
          ),
        ),

        const SizedBox(height: 28),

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
                : const Icon(Icons.compress, size: 20),
            label: Text(
              _isCompressing
                  ? 'Compressing...'
                  : 'Compress ${_images.length} Images',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _presetChip(String label, int val, String unit) {
    return InkWell(
      onTap: () {
        setState(() {
          _targetSizeController.text = val.toString();
          _unit = unit;
        });
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.grey.withOpacity(0.3)),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
