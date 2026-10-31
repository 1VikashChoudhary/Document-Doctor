import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
    for (final path in paths) {
      if (FileUtils.isImageFile(path)) {
        final img = await ImageUtils.inspectAndLoadImage(path);
        setState(() => _images.add(img));
      }
    }
    setState(() => _isLoadingImages = false);
  }

  Future<void> _startBatchConversion() async {
    if (_images.isEmpty) return;

    final settings = ref.read(settingsProvider);
    final outDir = settings.defaultOutputDirectory.isNotEmpty
        ? settings.defaultOutputDirectory
        : await FileService.getDefaultOutputDirectory();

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
    final total = _images.length;

    for (int i = 0; i < total; i++) {
      final img = _images[i];
      final taskId = 'conv_${DateTime.now().millisecondsSinceEpoch}_$i';

      ref
          .read(batchEngineProvider.notifier)
          .addTask(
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
        ref
            .read(batchEngineProvider.notifier)
            .completeTask(
              taskId: taskId,
              outputFilePath: result.outputPath,
              outputSizeBytes: result.convertedBytes,
            );

        await ref
            .read(historyListProvider.notifier)
            .addEntry(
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
        ref
            .read(batchEngineProvider.notifier)
            .failTask(
              taskId: taskId,
              errorMessage: result.errorMessage ?? 'Conversion failed',
            );
      }

      setState(() {
        _conversionProgress = (i + 1) / total;
      });
    }

    setState(() => _isConverting = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Successfully converted $successCount of $total images to ${config.targetFormat.extension.toUpperCase()}.',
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
          // Left: Image list & drop area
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
                              'Image Format Converter',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Batch convert between JPG, PNG, WEBP, BMP, TIFF, GIF without quality loss',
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
                    title: 'Drag & Drop Images for Batch Conversion',
                    onFilesDropped: _importFiles,
                  ),

                  if (_isConverting) ...[
                    const SizedBox(height: 20),
                    AppCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Converting images...',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              Text('${(_conversionProgress * 100).round()}%'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: _conversionProgress,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  if (_images.isNotEmpty) ...[
                    Text(
                      'Selected Images (${_images.length})',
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
                                    Row(
                                      children: [
                                        MetricBadge(
                                          label: img.format.toUpperCase(),
                                        ),
                                        const SizedBox(width: 6),
                                        MetricBadge(
                                          label: FileUtils.formatBytes(
                                            img.sizeBytes,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Icon(
                                          Icons.arrow_forward,
                                          size: 12,
                                          color: Colors.grey,
                                        ),
                                        const SizedBox(width: 6),
                                        MetricBadge(
                                          label: _config.targetFormat.extension
                                              .toUpperCase(),
                                          color: AppColors.primaryBlue
                                              .withOpacity(0.12),
                                          textColor: AppColors.primaryBlue,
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

          // Right: Format Settings Sidebar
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
                    'Target Format Settings',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),

                  DropdownButtonFormField<TargetImageFormat>(
                    isExpanded: true,
                    initialValue: _config.targetFormat,
                    decoration: const InputDecoration(
                      labelText: 'Convert To Format',
                    ),
                    items: TargetImageFormat.values.map((f) {
                      return DropdownMenuItem(
                        value: f,
                        child: Text(f.label, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null)
                        setState(
                          () => _config = _config.copyWith(targetFormat: val),
                        );
                    },
                  ),
                  const SizedBox(height: 16),

                  // Format-specific settings
                  if (_config.targetFormat == TargetImageFormat.jpg) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('JPEG Quality:'),
                        Text(
                          '${_config.jpegQuality}%',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Slider(
                      value: _config.jpegQuality.toDouble(),
                      min: 10,
                      max: 100,
                      divisions: 90,
                      onChanged: (v) => setState(
                        () =>
                            _config = _config.copyWith(jpegQuality: v.round()),
                      ),
                    ),
                  ] else if (_config.targetFormat == TargetImageFormat.png) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Compression Level:'),
                        Text(
                          '${_config.pngCompressionLevel}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Slider(
                      value: _config.pngCompressionLevel.toDouble(),
                      min: 0,
                      max: 9,
                      divisions: 9,
                      onChanged: (v) => setState(
                        () => _config = _config.copyWith(
                          pngCompressionLevel: v.round(),
                        ),
                      ),
                    ),
                  ] else if (_config.targetFormat ==
                      TargetImageFormat.webp) ...[
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile(
                        title: const Text(
                          'Lossless WebP',
                          style: TextStyle(fontSize: 13.5),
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
                          const Text('WebP Quality:'),
                          Text(
                            '${_config.webpQuality}%',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      Slider(
                        value: _config.webpQuality.toDouble(),
                        min: 10,
                        max: 100,
                        divisions: 90,
                        onChanged: (v) => setState(
                          () => _config = _config.copyWith(
                            webpQuality: v.round(),
                          ),
                        ),
                      ),
                    ],
                  ],

                  const Divider(height: 28),

                  const Text(
                    'Filename Customization',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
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

                  const SizedBox(height: 28),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _isConverting || _images.isEmpty
                          ? null
                          : _startBatchConversion,
                      icon: _isConverting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.sync_alt, size: 20),
                      label: Text(
                        _isConverting
                            ? 'Converting...'
                            : 'Convert ${_images.length} Images',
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
