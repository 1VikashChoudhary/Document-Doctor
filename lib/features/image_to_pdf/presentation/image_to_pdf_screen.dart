import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/app_image_file.dart';
import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/services/review_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../../core/utils/image_utils.dart';
import '../../common/widgets/app_card.dart';
import '../../common/widgets/drop_target_zone.dart';
import '../../common/widgets/image_preview_dialog.dart';
import '../../common/widgets/metric_badge.dart';
import '../../history/data/history_repository.dart';
import '../../history/domain/models/history_entry.dart';
import '../../settings/data/settings_controller.dart';
import '../../document_scanner/domain/services/document_scanner_service.dart';
import '../../document_scanner/presentation/document_scanner_dialog.dart';
import '../domain/models/pdf_creation_config.dart';
import '../domain/models/pdf_optimization_result.dart';
import '../domain/services/pdf_creation_service.dart';

class ImageToPdfScreen extends ConsumerStatefulWidget {
  final List<String>? initialFiles;
  final VoidCallback? onInitialFilesConsumed;

  const ImageToPdfScreen({
    super.key,
    this.initialFiles,
    this.onInitialFilesConsumed,
  });

  @override
  ConsumerState<ImageToPdfScreen> createState() => _ImageToPdfScreenState();
}

class _ImageToPdfScreenState extends ConsumerState<ImageToPdfScreen> {
  final List<AppImageFile> _images = [];
  bool _isLoadingImages = false;
  bool _isConverting = false;

  PdfCreationConfig _config = const PdfCreationConfig();
  final TextEditingController _fileNameController = TextEditingController(
    text: 'My_Document',
  );
  final TextEditingController _targetSizeController = TextEditingController(
    text: '5',
  );
  String _targetUnit = 'MB';

  @override
  void initState() {
    super.initState();
    if (widget.initialFiles != null && widget.initialFiles!.isNotEmpty) {
      _importFiles(widget.initialFiles!).then((_) {
        if (mounted) {
          widget.onInitialFilesConsumed?.call();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant ImageToPdfScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFiles != null &&
        widget.initialFiles!.isNotEmpty &&
        widget.initialFiles != oldWidget.initialFiles) {
      _importFiles(widget.initialFiles!).then((_) {
        if (mounted) {
          widget.onInitialFilesConsumed?.call();
        }
      });
    }
  }

  @override
  void dispose() {
    _fileNameController.dispose();
    _targetSizeController.dispose();
    super.dispose();
  }

  int _importCount = 0;
  int _importTotal = 0;

  Future<void> _importFiles(List<String> paths) async {
    final validPaths = paths.where(FileUtils.isImageFile).toList();
    if (validPaths.isEmpty) return;

    setState(() {
      _isLoadingImages = true;
      _importCount = 0;
      _importTotal = validPaths.length;
    });

    final sortedPaths = List<String>.from(validPaths)
      ..sort(
        (a, b) => FileUtils.naturalCompare(
          FileUtils.getFileName(a),
          FileUtils.getFileName(b),
        ),
      );

    try {
      for (int i = 0; i < sortedPaths.length; i++) {
        final path = sortedPaths[i];
        final imgFile = await ImageUtils.inspectAndLoadImage(path);
        if (mounted) {
          setState(() {
            _images.add(imgFile);
            _importCount = i + 1;
          });
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingImages = false;
          _importCount = 0;
          _importTotal = 0;
        });
        HapticService.selection();
      }
      final activePaths = _images.map((e) => e.path).toSet();
      FileService.pruneOrphanedCache(activePaths: activePaths).ignore();
    }
  }

  void _rotateImage(int index, int delta) {
    setState(() {
      final cur = _images[index];
      final newAngle = (cur.rotationDegrees + delta) % 360;
      _images[index] = cur.copyWith(rotationDegrees: newAngle);
    });
  }

  void _sortImages(String sortType) {
    setState(() {
      switch (sortType) {
        case 'name_asc':
          _images.sort((a, b) => FileUtils.naturalCompare(a.name, b.name));
          break;
        case 'name_desc':
          _images.sort((a, b) => FileUtils.naturalCompare(b.name, a.name));
          break;
        case 'size_desc':
          _images.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
          break;
        case 'size_asc':
          _images.sort((a, b) => a.sizeBytes.compareTo(b.sizeBytes));
          break;
        case 'date_desc':
          _images.sort((a, b) {
            final fA = File(a.path);
            final fB = File(b.path);
            final dA = fA.existsSync()
                ? fA.lastModifiedSync()
                : DateTime.fromMillisecondsSinceEpoch(0);
            final dB = fB.existsSync()
                ? fB.lastModifiedSync()
                : DateTime.fromMillisecondsSinceEpoch(0);
            return dB.compareTo(dA);
          });
          break;
        case 'date_asc':
          _images.sort((a, b) {
            final fA = File(a.path);
            final fB = File(b.path);
            final dA = fA.existsSync()
                ? fA.lastModifiedSync()
                : DateTime.fromMillisecondsSinceEpoch(0);
            final dB = fB.existsSync()
                ? fB.lastModifiedSync()
                : DateTime.fromMillisecondsSinceEpoch(0);
            return dA.compareTo(dB);
          });
          break;
      }
    });
  }

  void _moveImage(int oldIndex, int newIndex) {
    if (newIndex < 0 || newIndex >= _images.length) return;
    HapticService.selection();
    setState(() {
      final item = _images.removeAt(oldIndex);
      _images.insert(newIndex, item);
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
    setState(() {
      _images.clear();
    });
    for (final p in paths) {
      FileService.deleteFileIfCached(p).ignore();
    }
    FileService.pruneOrphanedCache(activePaths: const {}).ignore();
    FileService.clearTemporaryPickerFiles().ignore();
  }

  int _calculateTargetSizeKb() {
    final val = double.tryParse(_targetSizeController.text) ?? 5.0;
    if (_targetUnit == 'MB') {
      return (val * 1024).round();
    }
    return val.round().clamp(50, 1000000);
  }

  Future<void> _startConversion() async {
    if (_images.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one image.')),
      );
      return;
    }

    final settings = ref.read(settingsProvider);
    final outDir = await FileService.getEffectiveOutputDirectory(
      settings.defaultOutputDirectory,
    );

    final baseName = _fileNameController.text.trim().isEmpty
        ? 'Converted_Document'
        : _fileNameController.text.trim();
    final outPath = FileUtils.getSafeUniquePath(outDir, baseName, 'pdf');

    final effectiveConfig = _config.copyWith(
      outputFileName: baseName,
      targetSizeKb: _calculateTargetSizeKb(),
    );

    setState(() => _isConverting = true);

    try {
      final result = await PdfCreationService.createPdf(
        images: _images,
        config: effectiveConfig,
        outputPath: outPath,
      );

      setState(() => _isConverting = false);

      // Record to History
      await ref
          .read(historyListProvider.notifier)
          .addEntry(
            HistoryEntry(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              operationType:
                  effectiveConfig.compressionMode ==
                      PdfCompressionMode.targetSize
                  ? 'Target Size PDF'
                  : 'Image to PDF',
              inputFiles: _images.map((e) => e.path).toList(),
              outputFile: outPath,
              inputTotalBytes: result.originalSizeBytes,
              outputBytes: result.finalSizeBytes,
              timestamp: DateTime.now(),
              duration: result.duration,
              isSuccess: result.isSuccess,
              notes: result.message,
            ),
          );

      if (mounted) {
        HapticService.success();
        _showResultDialog(result);
        ref
            .read(settingsProvider.notifier)
            .incrementConversionCount()
            .then(ReviewService.checkAndPromptReview)
            .ignore();
      }
    } catch (e) {
      setState(() => _isConverting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating PDF: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      final activePaths = _images.map((e) => e.path).toSet();
      FileService.pruneOrphanedCache(activePaths: activePaths).ignore();
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  void _showResultDialog(PdfOptimizationResult result) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(
                result.targetAchieved
                    ? Icons.check_circle
                    : Icons.warning_amber_rounded,
                color: result.targetAchieved
                    ? AppColors.successGreen
                    : AppColors.warningOrange,
                size: 28,
              ),
              const SizedBox(width: 10),
              Text(
                result.targetAchieved
                    ? 'Conversion Complete'
                    : 'Optimized with Limitations',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(result.message, style: const TextStyle(fontSize: 13.5)),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      ctx,
                    ).colorScheme.surfaceContainerHighest.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      _buildMetricRow(
                        'Original Total Size:',
                        FileUtils.formatBytes(result.originalSizeBytes),
                      ),
                      const SizedBox(height: 6),
                      if (result.targetSizeBytes != null) ...[
                        _buildMetricRow(
                          'Target PDF Limit:',
                          FileUtils.formatBytes(result.targetSizeBytes!),
                        ),
                        const SizedBox(height: 6),
                      ],
                      _buildMetricRow(
                        'Final Output Size:',
                        FileUtils.formatBytes(result.finalSizeBytes),
                        isHighlight: true,
                      ),
                      const SizedBox(height: 6),
                      _buildMetricRow(
                        'Size Reduction:',
                        '${result.reductionPercentage.toStringAsFixed(1)}%',
                      ),
                      const SizedBox(height: 6),
                      _buildMetricRow(
                        'Quality Profile Used:',
                        result.qualityLevelUsed,
                      ),
                      const SizedBox(height: 6),
                      _buildMetricRow(
                        'Processing Duration:',
                        '${result.duration.inMilliseconds} ms',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx)
                        .colorScheme
                        .surfaceContainerHighest
                        .withOpacity(0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.description_outlined,
                        color: AppColors.primaryBlue,
                        size: 24,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              FileUtils.getFileName(result.outputPath),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Saved: ${FileService.getFriendlyDirectoryLabel(p.dirname(result.outputPath))}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Theme.of(ctx)
                                    .colorScheme
                                    .onSurface
                                    .withOpacity(0.65),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.folder_open, size: 20),
                        tooltip: 'Open Destination Folder',
                        onPressed: () => FileService.openDirectory(
                          p.dirname(result.outputPath),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          actions: [
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Close'),
                ),
                TextButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _clearAll();
                  },
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Start New'),
                ),
                OutlinedButton.icon(
                  onPressed: () => FileService.shareFile(result.outputPath),
                  icon: const Icon(Icons.share, size: 16),
                  label: const Text('Share'),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    FileService.openFile(result.outputPath);
                  },
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Open PDF'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildMetricRow(
    String label,
    String value, {
    bool isHighlight = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 4,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: Colors.grey),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 6,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isHighlight ? FontWeight.bold : FontWeight.w600,
              color: isHighlight ? AppColors.primaryBlue : null,
            ),
          ),
        ),
      ],
    );
  }

  void _showLivePreview() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.9,
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Live PDF Preview (${_images.length} ${_images.length == 1 ? "page" : "pages"})',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: PdfPreview(
                  build: (format) => PdfCreationService.generatePreviewBytes(
                    images: _images,
                    config: _config,
                  ),
                  allowPrinting: true,
                  allowSharing: true,
                  canChangePageFormat: false,
                  canChangeOrientation: false,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 900;
    final totalBytes = _images.fold<int>(0, (sum, f) => sum + f.sizeBytes);

    if (!isDesktop) {
      // Mobile & Tablet Portrait Layout: Single clean vertical scrollable view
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

    // Desktop Layout: Side-by-side two-column view
    return Scaffold(
      body: Row(
        children: [
          // Left: Image Workspace & Grid
          Expanded(
            flex: 3,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: _buildWorkspaceContent(context, true, totalBytes),
            ),
          ),

          // Right: PDF Settings & Advanced Optimizer Sidebar
          Container(
            width: 360,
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

  Future<void> _openDocumentScanner() async {
    final images = await FileService.pickImages();
    if (!mounted || images.isEmpty) return;

    final outDir = await FileService.getEffectiveOutputDirectory(
      ref.read(settingsProvider).defaultOutputDirectory,
    );
    if (!mounted) return;

    final result = await showDialog<DocumentScannerResult>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => DocumentScannerDialog(
        imagePath: images.first,
        defaultOutputDirectory: outDir,
      ),
    );

    if (result != null && result.isSuccess && mounted) {
      _importFiles([result.outputPath]);
      HapticService.success();
    }
  }

  Widget _buildTopActionButtons() {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (_images.isNotEmpty) ...[
          OutlinedButton.icon(
            onPressed: _showLivePreview,
            icon: const Icon(Icons.preview_outlined, size: 16),
            label: Text(l10n.livePreview),
          ),
          TextButton.icon(
            onPressed: _clearAll,
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            icon: const Icon(Icons.clear_all, size: 16),
            label: Text(l10n.clearAll),
          ),
        ],
        OutlinedButton.icon(
          onPressed: _openDocumentScanner,
          icon: const Icon(Icons.crop_free_rounded, size: 18),
          label: const Text('Scan Document'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final photo = await FileService.captureImageFromCamera();
            if (photo != null) {
              _importFiles([photo]);
            }
          },
          icon: const Icon(Icons.camera_alt_outlined, size: 18),
          label: Text(l10n.camera),
        ),
        ElevatedButton.icon(
          onPressed: () async {
            final picked = await FileService.pickImages();
            if (picked.isNotEmpty) {
              _importFiles(picked);
            }
          },
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
          label: Text(l10n.addImages),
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
    final l10n = AppLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header & Action Bar
        if (isDesktop)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.imageToPdfTitle,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Selected ${_images.length} images (${FileUtils.formatBytes(totalBytes)})',
                    style: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.onSurface.withOpacity(0.6),
                    ),
                  ),
                ],
              ),
              if (_images.isNotEmpty)
                _buildTopActionButtons(),
            ],
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Image to PDF Converter',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Selected ${_images.length} images (${FileUtils.formatBytes(totalBytes)})',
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

        // Drag & Drop Area
        DropTargetZone(
          isCompact: _images.isNotEmpty,
          title: _images.isEmpty
              ? 'Drag & Drop Images to Start'
              : l10n.dropMoreImages,
          subtitle: l10n.dropMoreImagesSubtitle,
          onFilesDropped: _importFiles,
        ),

        const SizedBox(height: 24),

        if (_isLoadingImages)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: AppCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _importTotal > 0
                              ? 'Importing images ($_importCount of $_importTotal)...'
                              : 'Loading images...',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                        if (_importTotal > 0) ...[
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: _importCount / _importTotal,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Image Grid / List
        if (_images.isNotEmpty) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text(
                    l10n.pageOrder,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Auto Arrange / Sort Pages',
                    onSelected: _sortImages,
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'name_asc',
                        child: Row(
                          children: [
                            Icon(Icons.sort_by_alpha, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by Name (1-9, A-Z)'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'name_desc',
                        child: Row(
                          children: [
                            Icon(Icons.sort_by_alpha, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by Name (9-1, Z-A)'),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'date_asc',
                        child: Row(
                          children: [
                            Icon(Icons.calendar_today_outlined, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by Date (Oldest First)'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'date_desc',
                        child: Row(
                          children: [
                            Icon(Icons.calendar_month, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by Date (Newest First)'),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'size_asc',
                        child: Row(
                          children: [
                            Icon(Icons.arrow_upward, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by File Size (Smallest)'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'size_desc',
                        child: Row(
                          children: [
                            Icon(Icons.arrow_downward, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by File Size (Largest)'),
                          ],
                        ),
                      ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryBlue.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.primaryBlue.withOpacity(0.3),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sort,
                            size: 16,
                            color: AppColors.primaryBlue,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Auto Arrange',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.arrow_drop_down,
                            size: 16,
                            color: AppColors.primaryBlue,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                'Rotate or inspect pages individually',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurface.withOpacity(0.55),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _images.length,
            onReorder: (oldIndex, newIndex) {
              setState(() {
                if (newIndex > oldIndex) {
                  newIndex -= 1;
                }
                final item = _images.removeAt(oldIndex);
                _images.insert(newIndex, item);
              });
            },
            itemBuilder: (context, index) {
              final img = _images[index];
              return Padding(
                key: ValueKey(img.id),
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      // Reorder Drag Handle & Page Number
                      ReorderableDragStartListener(
                        index: index,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: Container(
                            color: Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.drag_indicator,
                                  color: AppColors.primaryBlue,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  width: 26,
                                  height: 26,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryBlue.withOpacity(
                                      0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primaryBlue,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Thumbnail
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
                        borderRadius: BorderRadius.circular(6),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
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
                      const SizedBox(width: 10),

                      // File Info
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              img.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                MetricBadge(label: img.format.toUpperCase()),
                                MetricBadge(
                                  label: FileUtils.formatBytes(img.sizeBytes),
                                ),
                                if (img.width > 0 && img.height > 0)
                                  MetricBadge(
                                    label: '${img.width}×${img.height}',
                                  ),
                                if (img.rotationDegrees != 0)
                                  MetricBadge(label: '${img.rotationDegrees}°'),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Action Buttons (Responsive)
                      if (isDesktop) ...[
                        IconButton(
                          icon: const Icon(Icons.arrow_upward, size: 18),
                          tooltip: 'Move Page Up',
                          onPressed: index > 0
                              ? () => _moveImage(index, index - 1)
                              : null,
                        ),
                        IconButton(
                          icon: const Icon(Icons.arrow_downward, size: 18),
                          tooltip: 'Move Page Down',
                          onPressed: index < _images.length - 1
                              ? () => _moveImage(index, index + 1)
                              : null,
                        ),
                        IconButton(
                          icon: const Icon(Icons.rotate_left, size: 18),
                          tooltip: 'Rotate Left',
                          onPressed: () => _rotateImage(index, 270),
                        ),
                        IconButton(
                          icon: const Icon(Icons.rotate_right, size: 18),
                          tooltip: 'Rotate Right',
                          onPressed: () => _rotateImage(index, 90),
                        ),
                        IconButton(
                          icon: const Icon(Icons.visibility_outlined, size: 18),
                          tooltip: 'Inspect Preview',
                          onPressed: () {
                            ImagePreviewDialog.show(
                              context,
                              imageFile: img,
                              onRotateLeft: () => _rotateImage(index, 270),
                              onRotateRight: () => _rotateImage(index, 90),
                              onDelete: () => _removeImage(index),
                            );
                          },
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: Colors.redAccent,
                          ),
                          tooltip: 'Remove Page',
                          onPressed: () => _removeImage(index),
                        ),
                      ] else ...[
                        IconButton(
                          icon: const Icon(Icons.rotate_right, size: 18),
                          tooltip: 'Rotate Right',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () => _rotateImage(index, 90),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: Colors.redAccent,
                          ),
                          tooltip: 'Remove Page',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () => _removeImage(index),
                        ),
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert, size: 18),
                          tooltip: 'Page Actions',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onSelected: (val) {
                            if (val == 'up') _moveImage(index, index - 1);
                            if (val == 'down') _moveImage(index, index + 1);
                            if (val == 'rot_right') _rotateImage(index, 90);
                            if (val == 'rot_left') _rotateImage(index, 270);
                            if (val == 'preview') {
                              ImagePreviewDialog.show(
                                context,
                                imageFile: img,
                                onRotateLeft: () => _rotateImage(index, 270),
                                onRotateRight: () => _rotateImage(index, 90),
                                onDelete: () => _removeImage(index),
                              );
                            }
                            if (val == 'delete') _removeImage(index);
                          },
                          itemBuilder: (ctx) => [
                            if (index > 0)
                              const PopupMenuItem(
                                value: 'up',
                                child: Row(
                                  children: [
                                    Icon(Icons.arrow_upward, size: 18),
                                    SizedBox(width: 8),
                                    Text('Move Up'),
                                  ],
                                ),
                              ),
                            if (index < _images.length - 1)
                              const PopupMenuItem(
                                value: 'down',
                                child: Row(
                                  children: [
                                    Icon(Icons.arrow_downward, size: 18),
                                    SizedBox(width: 8),
                                    Text('Move Down'),
                                  ],
                                ),
                              ),
                            const PopupMenuItem(
                              value: 'rot_right',
                              child: Row(
                                children: [
                                  Icon(Icons.rotate_right, size: 18),
                                  SizedBox(width: 8),
                                  Text('Rotate 90° Clockwise'),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'rot_left',
                              child: Row(
                                children: [
                                  Icon(Icons.rotate_left, size: 18),
                                  SizedBox(width: 8),
                                  Text('Rotate 90° Counter-Clockwise'),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'preview',
                              child: Row(
                                children: [
                                  Icon(Icons.visibility_outlined, size: 18),
                                  SizedBox(width: 8),
                                  Text('Inspect Full Preview'),
                                ],
                              ),
                            ),
                            const PopupMenuDivider(),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: Colors.red,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Remove Page',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildConfigContent(BuildContext context, bool isDesktop) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.pdfConfig,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),

        // Document Name
        TextField(
          controller: _fileNameController,
          decoration: InputDecoration(
            labelText: l10n.outputFilename,
            suffixText: '.pdf',
          ),
        ),
        const SizedBox(height: 16),

        // Page Size
        DropdownButtonFormField<AppPdfPageSize>(
          isExpanded: true,
          value: _config.pageSize,
          decoration: InputDecoration(labelText: l10n.pageSize),
          items: AppPdfPageSize.values.map((s) {
            return DropdownMenuItem(
              value: s,
              child: Text(s.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(pageSize: val));
            }
          },
        ),
        const SizedBox(height: 14),

        // Orientation
        DropdownButtonFormField<AppPdfOrientation>(
          isExpanded: true,
          value: _config.orientation,
          decoration: InputDecoration(labelText: l10n.orientation),
          items: AppPdfOrientation.values.map((o) {
            return DropdownMenuItem(
              value: o,
              child: Text(o.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(orientation: val));
            }
          },
        ),
        const SizedBox(height: 14),

        // Margins
        DropdownButtonFormField<AppPdfMargins>(
          isExpanded: true,
          value: _config.margins,
          decoration: InputDecoration(labelText: l10n.margins),
          items: AppPdfMargins.values.map((m) {
            return DropdownMenuItem(
              value: m,
              child: Text(m.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(margins: val));
            }
          },
        ),
        const SizedBox(height: 14),

        // Image Fit
        DropdownButtonFormField<AppPdfImageFit>(
          isExpanded: true,
          value: _config.imageFit,
          decoration: InputDecoration(labelText: l10n.imageFit),
          items: AppPdfImageFit.values.map((f) {
            return DropdownMenuItem(
              value: f,
              child: Text(f.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(imageFit: val));
            }
          },
        ),
        const SizedBox(height: 14),

        // Images per page
        DropdownButtonFormField<AppPdfImagesPerPage>(
          isExpanded: true,
          value: _config.imagesPerPage,
          decoration: InputDecoration(labelText: l10n.imagesPerPage),
          items: AppPdfImagesPerPage.values.map((p) {
            return DropdownMenuItem(
              value: p,
              child: Text(p.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(imagesPerPage: val));
            }
          },
        ),
        const SizedBox(height: 16),

        // Options Switches
        Material(
          color: Colors.transparent,
          child: SwitchListTile(
            title: Text(
              l10n.addPageNumbers,
              style: const TextStyle(fontSize: 13.5),
            ),
            value: _config.showPageNumbers,
            onChanged: (v) =>
                setState(() => _config = _config.copyWith(showPageNumbers: v)),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        Material(
          color: Colors.transparent,
          child: SwitchListTile(
            title: Text(
              l10n.convertToGrayscale,
              style: const TextStyle(fontSize: 13.5),
            ),
            value: _config.grayscale,
            onChanged: (v) =>
                setState(() => _config = _config.copyWith(grayscale: v)),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        Material(
          color: Colors.transparent,
          child: SwitchListTile(
            title: Text(
              l10n.searchablePdf,
              style: const TextStyle(fontSize: 13.5),
            ),
            subtitle: Text(
              l10n.searchablePdfSubtitle,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            value: _config.searchablePdf,
            onChanged: (v) =>
                setState(() => _config = _config.copyWith(searchablePdf: v)),
            contentPadding: EdgeInsets.zero,
          ),
        ),

        const Divider(height: 28),

        // ==========================================
        // SECTION 4: ADVANCED TARGET SIZE OPTIMIZER
        // ==========================================
        Row(
          children: [
            const Icon(Icons.speed_outlined, color: AppColors.primaryBlue, size: 20),
            const SizedBox(width: 8),
            Text(
              l10n.fileSizeOptimizer,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 12),

        DropdownButtonFormField<PdfCompressionMode>(
          isExpanded: true,
          value: _config.compressionMode,
          decoration: const InputDecoration(labelText: 'Compression Strategy'),
          items: PdfCompressionMode.values.map((m) {
            return DropdownMenuItem(
              value: m,
              child: Text(m.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(compressionMode: val));
            }
          },
        ),
        const SizedBox(height: 12),

        if (_config.compressionMode == PdfCompressionMode.targetSize) ...[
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
                const Row(
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 16,
                      color: AppColors.primaryBlue,
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Iterative Target Compression',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: AppColors.primaryBlue,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Iteratively adjusts resolution & quality until the output PDF strictly meets your maximum target.',
                  style: TextStyle(fontSize: 11.5),
                ),
                const SizedBox(height: 12),

                // Target size input & unit toggle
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
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: _targetUnit,
                        decoration: const InputDecoration(
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'MB', child: Text('MB')),
                          DropdownMenuItem(value: 'KB', child: Text('KB')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _targetUnit = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Presets
                const Text(
                  'Quick Presets:',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _presetChip('500 KB', 500, 'KB'),
                    _presetChip('1 MB', 1, 'MB'),
                    _presetChip('2 MB', 2, 'MB'),
                    _presetChip('5 MB', 5, 'MB'),
                    _presetChip('10 MB', 10, 'MB'),
                    _presetChip('20 MB', 20, 'MB'),
                  ],
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 28),

        // Conversion Execution Button
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            onPressed: _isConverting ? null : _startConversion,
            icon: _isConverting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.picture_as_pdf, size: 20),
            label: Text(
              _isConverting
                  ? 'Processing & Verifying Size...'
                  : '${l10n.generatePdf} (${_images.length} pages)',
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
          _targetUnit = unit;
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
