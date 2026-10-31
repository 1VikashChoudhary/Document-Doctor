import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/models/app_image_file.dart';
import '../../../core/services/file_service.dart';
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

  Future<void> _importFiles(List<String> paths) async {
    setState(() => _isLoading = true);
    for (final path in paths) {
      if (FileUtils.isImageFile(path)) {
        final img = await ImageUtils.inspectAndLoadImage(path);
        setState(() => _images.add(img));
      }
    }
    setState(() => _isLoading = false);
  }

  Future<void> _startBatchResize() async {
    if (_images.isEmpty) return;

    final settings = ref.read(settingsProvider);
    final outDir = settings.defaultOutputDirectory.isNotEmpty
        ? settings.defaultOutputDirectory
        : await FileService.getDefaultOutputDirectory();

    final targetW = int.tryParse(_widthController.text) ?? 1920;
    final targetH = int.tryParse(_heightController.text) ?? 1080;
    final pct = int.tryParse(_percentageController.text) ?? 50;

    final config = _config.copyWith(
      targetWidth: targetW,
      targetHeight: targetH,
      percentage: pct,
    );

    setState(() => _isResizing = true);
    int successCount = 0;

    for (int i = 0; i < _images.length; i++) {
      final img = _images[i];
      final taskId = 'resize_${DateTime.now().millisecondsSinceEpoch}_$i';

      ref
          .read(batchEngineProvider.notifier)
          .addTask(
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
        ref
            .read(batchEngineProvider.notifier)
            .completeTask(
              taskId: taskId,
              outputFilePath: result.outputPath,
              outputSizeBytes: result.resizedBytes,
            );

        await ref
            .read(historyListProvider.notifier)
            .addEntry(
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
        ref
            .read(batchEngineProvider.notifier)
            .failTask(
              taskId: taskId,
              errorMessage: result.errorMessage ?? 'Resize failed',
            );
      }
    }

    setState(() => _isResizing = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Successfully resized $successCount of ${_images.length} images.',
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
    final theme = Theme.of(context);
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 950;

    return Scaffold(
      body: Row(
        children: [
          // Left: Image List & Drop Area
          Expanded(
            flex: 3,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Image Resizer & Scaler',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'High-precision resizing with Lanczos, Bicubic, Bilinear interpolation & aspect ratio lock',
                              style: TextStyle(
                                fontSize: 13,
                                color: theme.colorScheme.onSurface.withOpacity(
                                  0.6,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (_images.isNotEmpty)
                            TextButton.icon(
                              onPressed: () => setState(() => _images.clear()),
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.red,
                              ),
                              icon: const Icon(Icons.clear_all, size: 16),
                              label: const Text('Clear All'),
                            ),
                          ElevatedButton.icon(
                            onPressed: () async {
                              final picked = await FileService.pickImages();
                              if (picked.isNotEmpty) _importFiles(picked);
                            },
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 18,
                            ),
                            label: const Text('Add Images'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  DropTargetZone(
                    isCompact: _images.isNotEmpty,
                    title: 'Drag & Drop Images to Resize',
                    onFilesDropped: _importFiles,
                  ),

                  const SizedBox(height: 24),

                  if (_images.isNotEmpty) ...[
                    Text(
                      'Images to Resize (${_images.length})',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),

                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _images.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final img = _images[index];
                        final outDims = _config.calculateDimensions(
                          img.width,
                          img.height,
                        );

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
                                      : Image.file(
                                          File(img.path),
                                          fit: BoxFit.cover,
                                        ),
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
                                      children: [
                                        MetricBadge(
                                          label:
                                              '${img.width}×${img.height} px',
                                        ),
                                        const Icon(
                                          Icons.arrow_forward,
                                          size: 12,
                                          color: Colors.grey,
                                        ),
                                        MetricBadge(
                                          label:
                                              '${outDims.width}×${outDims.height} px',
                                          color: AppColors.primaryBlue
                                              .withOpacity(0.12),
                                          textColor: AppColors.primaryBlue,
                                        ),
                                        MetricBadge(
                                          label: FileUtils.formatBytes(
                                            img.sizeBytes,
                                          ),
                                        ),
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
                                onPressed: () =>
                                    setState(() => _images.removeAt(index)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Right: Resize Options Sidebar
          Container(
            width: isDesktop ? 350 : 290,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Resize Settings',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),

                  DropdownButtonFormField<ResizeMode>(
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
                      if (val != null)
                        setState(() => _config = _config.copyWith(mode: val));
                    },
                  ),
                  const SizedBox(height: 16),

                  if (_config.mode == ResizeMode.exactDimensions) ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _widthController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Width (px)',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _heightController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Height (px)',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile(
                        title: const Text(
                          'Lock Aspect Ratio',
                          style: TextStyle(fontSize: 13.5),
                        ),
                        value: _config.lockAspectRatio,
                        onChanged: (v) => setState(
                          () => _config = _config.copyWith(lockAspectRatio: v),
                        ),
                        contentPadding: EdgeInsets.zero,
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
                      onChanged: (_) => setState(() {}),
                    ),
                  ],

                  const SizedBox(height: 16),
                  const Text(
                    'Presets Dimensions',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: AppConstants.resizerPresets.take(6).map((preset) {
                      return InkWell(
                        onTap: () {
                          setState(() {
                            _config = _config.copyWith(
                              mode: ResizeMode.exactDimensions,
                            );
                            _widthController.text = preset['width'].toString();
                            _heightController.text = preset['height']
                                .toString();
                          });
                        },
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.grey.withOpacity(0.3),
                            ),
                          ),
                          child: Text(
                            preset['label'] as String,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const Divider(height: 28),

                  DropdownButtonFormField<InterpolationType>(
                    isExpanded: true,
                    initialValue: _config.interpolation,
                    decoration: const InputDecoration(
                      labelText: 'Interpolation Filter',
                    ),
                    items: InterpolationType.values.map((i) {
                      return DropdownMenuItem(
                        value: i,
                        child: Text(i.label, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null)
                        setState(
                          () => _config = _config.copyWith(interpolation: val),
                        );
                    },
                  ),
                  const SizedBox(height: 12),

                  Material(
                    color: Colors.transparent,
                    child: SwitchListTile(
                      title: const Text(
                        'Post-Resize Sharpening',
                        style: TextStyle(fontSize: 13.5),
                      ),
                      subtitle: const Text(
                        'Restores edge clarity after downscaling',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: _config.sharpenAfterResize,
                      onChanged: (v) => setState(
                        () => _config = _config.copyWith(sharpenAfterResize: v),
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),

                  const SizedBox(height: 28),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _isResizing || _images.isEmpty
                          ? null
                          : _startBatchResize,
                      icon: _isResizing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.aspect_ratio, size: 20),
                      label: Text(
                        _isResizing
                            ? 'Resizing...'
                            : 'Resize ${_images.length} Images',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
