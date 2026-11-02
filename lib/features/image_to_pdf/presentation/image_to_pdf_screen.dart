import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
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
import '../../document_scanner/domain/services/document_scanner_service.dart';
import '../../document_scanner/presentation/document_scanner_dialog.dart';
import '../../document_scanner/presentation/smart_camera_scanner_screen.dart';
import '../../history/data/history_repository.dart';
import '../../history/domain/models/history_entry.dart';
import '../../settings/data/settings_controller.dart';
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
    if (index < 0 || index >= _images.length) return;
    HapticService.selection();
    setState(() {
      final cur = _images[index];
      final newAngle = (cur.rotationDegrees + delta) % 360;
      _images[index] = cur.copyWith(rotationDegrees: newAngle);
    });
  }

  Future<void> _deskewExistingPage(int index) async {
    if (index < 0 || index >= _images.length) return;
    final img = _images[index];
    final tempDir = Directory.systemTemp.createTempSync('pdf_page_deskew_');

    final result = await showDialog<DocumentScannerResult>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => DocumentScannerDialog(
        imagePath: img.path,
        defaultOutputDirectory: tempDir.path,
        initialExportAsPdf: false,
        lockExportFormat: true,
        confirmLabel: 'Apply to Page',
      ),
    );

    if (result != null && result.isSuccess && mounted) {
      final refreshed = await ImageUtils.inspectAndLoadImage(result.outputPath);
      if (mounted && index < _images.length) {
        setState(() {
          _images[index] = refreshed;
        });
        HapticService.success();
      }
    }
  }

  void _sortImages(String sortType) {
    HapticService.selection();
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
    for (final path in paths) {
      FileService.deleteFileIfCached(path).ignore();
    }
    FileService.pruneOrphanedCache(activePaths: const {}).ignore();
    FileService.clearTemporaryPickerFiles().ignore();
  }

  int _calculateTargetSizeKb() {
    final val = double.tryParse(_targetSizeController.text) ?? 5.0;
    if (_targetUnit == 'MB') {
      return (val * 1024).round().clamp(50, 1000000);
    }
    return val.round().clamp(50, 1000000);
  }

  PdfCreationConfig _buildEffectiveConfig() {
    final baseName = _fileNameController.text.trim().isEmpty
        ? 'Converted_Document'
        : _fileNameController.text.trim();
    return _config.copyWith(
      outputFileName: baseName,
      targetSizeKb: _calculateTargetSizeKb(),
    );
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

    final effectiveConfig = _buildEffectiveConfig();
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      effectiveConfig.outputFileName,
      'pdf',
    );

    setState(() => _isConverting = true);

    try {
      final result = await PdfCreationService.createPdf(
        images: _images,
        config: effectiveConfig,
        outputPath: outPath,
      );

      setState(() => _isConverting = false);

      await ref.read(historyListProvider.notifier).addEntry(
            HistoryEntry(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              operationType:
                  effectiveConfig.compressionMode == PdfCompressionMode.targetSize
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
        if (result.isSuccess && settings.autoOpenAfterProcessing) {
          FileService.openFile(result.outputPath);
        }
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
            backgroundColor: AppColors.errorRed,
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
                  color: (result.targetAchieved
                          ? AppColors.successGreen
                          : AppColors.warningOrange)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  result.targetAchieved
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  color: result.targetAchieved
                      ? AppColors.successGreen
                      : AppColors.warningOrange,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  result.targetAchieved
                      ? 'Conversion Complete'
                      : 'Optimized with Limitations',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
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
                Text(
                  result.message,
                  style: TextStyle(
                    fontSize: 13.2,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 16),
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.primaryBlue.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf_rounded,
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
                                fontWeight: FontWeight.w700,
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
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.65),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.folder_open_outlined, size: 20),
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
          actionsPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Start New'),
                ),
                OutlinedButton.icon(
                  onPressed: () => FileService.shareFile(result.outputPath),
                  icon: const Icon(Icons.share_outlined, size: 16),
                  label: const Text('Share'),
                ),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    FileService.openFile(result.outputPath);
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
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
            style: const TextStyle(fontSize: 12.8, color: Colors.grey),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 6,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12.8,
              fontWeight: isHighlight ? FontWeight.w800 : FontWeight.w600,
              color: isHighlight ? AppColors.primaryBlue : null,
            ),
          ),
        ),
      ],
    );
  }

  void _showLivePreview() {
    final effectiveConfig = _buildEffectiveConfig();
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
                    Expanded(
                      child: Text(
                        'Live PDF Preview (${_images.length} ${_images.length == 1 ? "page" : "pages"})',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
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
                    config: effectiveConfig,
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

  Future<void> _openDocumentScanner() async {
    // On mobile, offer hands-free Smart Camera Auto-Capture directly into pages!
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      final captured =
          await Navigator.of(context).push<List<SmartCameraCapturedPage>>(
        PageRouteBuilder(
          fullscreenDialog: true,
          transitionDuration: const Duration(milliseconds: 220),
          pageBuilder: (ctx, anim, sec) => FadeTransition(
            opacity: anim,
            child: const SmartCameraScannerScreen(),
          ),
        ),
      );
      if (captured != null && captured.isNotEmpty && mounted) {
        setState(() => _isLoadingImages = true);
        final tempDir = Directory.systemTemp.createTempSync('pdf_cam_scan_');
        final outImages = <String>[];
        for (int i = 0; i < captured.length; i++) {
          final item = captured[i];
          final dest = '${tempDir.path}/scan_${i + 1}.jpg';
          final res = await DocumentScannerService.scanAndEnhanceDocument(
            DocumentScannerParams(
              inputPath: item.imagePath,
              outputPath: dest,
              topLeft: item.corners.topLeft,
              topRight: item.corners.topRight,
              bottomRight: item.corners.bottomRight,
              bottomLeft: item.corners.bottomLeft,
              filter: item.suggestedFilter,
              exportAsPdf: false,
            ),
          );
          if (res.isSuccess) {
            outImages.add(res.outputPath);
          }
        }
        if (mounted) {
          setState(() => _isLoadingImages = false);
          if (outImages.isNotEmpty) {
            await _importFiles(outImages);
            HapticService.success();
          }
        }
      }
      return;
    }

    // Desktop / Image picker deskew workflow
    final images = await FileService.pickImages();
    if (!mounted || images.isEmpty) return;

    final tempDir = Directory.systemTemp.createTempSync('pdf_deskew_import_');
    if (!mounted) return;

    final result = await showDialog<DocumentScannerResult>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => DocumentScannerDialog(
        imagePath: images.first,
        defaultOutputDirectory: tempDir.path,
        initialExportAsPdf: false,
        lockExportFormat: true,
        confirmLabel: 'Import Page',
      ),
    );

    if (result != null && result.isSuccess && mounted) {
      await _importFiles([result.outputPath]);
      HapticService.success();
    }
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
          // Left: Image Workspace & Reorderable Pages
          Expanded(
            flex: 3,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: _buildWorkspaceContent(context, true, totalBytes),
            ),
          ),

          // Right: Studio PDF Configuration Sidebar
          Container(
            width: 376,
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
    final l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _showLivePreview,
          icon: const Icon(Icons.preview_outlined, size: 16),
          label: Text(l10n.livePreview),
        ),
        OutlinedButton.icon(
          onPressed: _openDocumentScanner,
          icon: const Icon(Icons.document_scanner_outlined, size: 17),
          label: const Text('Scan Document'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final photo = await FileService.captureImageFromCamera();
            if (photo != null) {
              _importFiles([photo]);
            }
          },
          icon: const Icon(Icons.camera_alt_outlined, size: 17),
          label: Text(l10n.camera),
        ),
        ElevatedButton.icon(
          onPressed: () async {
            final picked = await FileService.pickImages();
            if (picked.isNotEmpty) {
              _importFiles(picked);
            }
          },
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
          label: Text(l10n.addImages),
        ),
        TextButton.icon(
          onPressed: _clearAll,
          style: TextButton.styleFrom(foregroundColor: AppColors.errorRed),
          icon: const Icon(Icons.clear_all_rounded, size: 17),
          label: Text(l10n.clearAll),
        ),
      ],
    );
  }

  Widget _buildStudioHeaderCard(
    BuildContext context,
    bool isDesktop,
    int totalBytes,
  ) {
    final l10n = AppLocalizations.of(context);
    final titleText =
        isDesktop ? l10n.imageToPdfTitle : 'Image to PDF Converter';

    return Container(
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
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.16),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.primaryBlue.withValues(alpha: 0.45),
                  ),
                ),
                child: const Text(
                  'VECTOR-GRADE PDF ENGINE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.45,
                    color: Color(0xFF93C5FD),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  '${_images.length} PAGES • ${FileUtils.formatBytes(totalBytes)}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.35,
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
                  gradient: const LinearGradient(
                    colors: [AppColors.primaryBlue, AppColors.accentCyan],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.picture_as_pdf_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titleText,
                      style: TextStyle(
                        fontSize: isDesktop ? 21 : 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Selected ${_images.length} images (${FileUtils.formatBytes(totalBytes)}) • Drag to reorder, deskew, or target exact KB/MB limits.',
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
        _buildStudioHeaderCard(context, isDesktop, totalBytes),

        if (_images.isNotEmpty) ...[
          const SizedBox(height: 14),
          _buildTopActionButtons(),
        ],

        const SizedBox(height: 18),

        // Drag & Drop Area
        DropTargetZone(
          isCompact: _images.isNotEmpty,
          title: _images.isEmpty
              ? 'Drag & Drop Images to Start'
              : l10n.dropMoreImages,
          subtitle: l10n.dropMoreImagesSubtitle,
          onFilesDropped: _importFiles,
        ),

        const SizedBox(height: 20),

        if (_isLoadingImages)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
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
                              : 'Loading & inspecting images...',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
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

        // Reorderable Pages List
        if (_images.isNotEmpty) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  Text(
                    l10n.pageOrder,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Auto Arrange / Sort Pages',
                    onSelected: _sortImages,
                    itemBuilder: (ctx) => const [
                      PopupMenuItem(
                        value: 'name_asc',
                        child: Row(
                          children: [
                            Icon(Icons.sort_by_alpha, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by Name (1-9, A-Z)'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'name_desc',
                        child: Row(
                          children: [
                            Icon(Icons.sort_by_alpha, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by Name (9-1, Z-A)'),
                          ],
                        ),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'date_asc',
                        child: Row(
                          children: [
                            Icon(Icons.calendar_today_outlined, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by Date (Oldest First)'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'date_desc',
                        child: Row(
                          children: [
                            Icon(Icons.calendar_month, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by Date (Newest First)'),
                          ],
                        ),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'size_asc',
                        child: Row(
                          children: [
                            Icon(Icons.arrow_upward, size: 18),
                            SizedBox(width: 10),
                            Text('Sort by File Size (Smallest)'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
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
                        color: AppColors.primaryBlue.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.primaryBlue.withValues(alpha: 0.28),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sort_rounded,
                            size: 15,
                            color: AppColors.primaryBlue,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'Auto Arrange',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                          SizedBox(width: 2),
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
                'Drag handle to reorder • Tap thumbnail to inspect',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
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
            onReorderItem: (oldIndex, newIndex) {
              HapticService.selection();
              setState(() {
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
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      // Reorder Drag Handle & Page Badge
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
                                Icon(
                                  Icons.drag_indicator_rounded,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.42),
                                  size: 20,
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  width: 26,
                                  height: 26,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryBlue
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryBlue,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),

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
                        borderRadius: BorderRadius.circular(8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 50,
                            height: 50,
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
                      const SizedBox(width: 11),

                      // File Metadata
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              img.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 5,
                              runSpacing: 4,
                              children: [
                                MetricBadge(
                                  label: img.format.toUpperCase(),
                                  color: AppColors.primaryBlue
                                      .withValues(alpha: 0.10),
                                  textColor: AppColors.primaryBlue,
                                ),
                                MetricBadge(
                                  label: FileUtils.formatBytes(img.sizeBytes),
                                ),
                                if (img.width > 0 && img.height > 0)
                                  MetricBadge(
                                    label: '${img.width}×${img.height}',
                                  ),
                                if (img.rotationDegrees != 0)
                                  MetricBadge(
                                    label: '${img.rotationDegrees}°',
                                    color: AppColors.warningOrange
                                        .withValues(alpha: 0.14),
                                    textColor: AppColors.warningOrange,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Page Actions
                      if (isDesktop) ...[
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 18,
                            color: Color(0xFF10B981),
                          ),
                          tooltip: 'Deskew & Whiten Page',
                          onPressed: () => _deskewExistingPage(index),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                          tooltip: 'Move Page Up',
                          onPressed: index > 0
                              ? () => _moveImage(index, index - 1)
                              : null,
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon:
                              const Icon(Icons.arrow_downward_rounded, size: 18),
                          tooltip: 'Move Page Down',
                          onPressed: index < _images.length - 1
                              ? () => _moveImage(index, index + 1)
                              : null,
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.rotate_right_rounded, size: 18),
                          tooltip: 'Rotate Right (90°)',
                          onPressed: () => _rotateImage(index, 90),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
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
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: AppColors.errorRed,
                          ),
                          tooltip: 'Remove Page',
                          onPressed: () => _removeImage(index),
                        ),
                      ] else ...[
                        IconButton(
                          icon: const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 18,
                            color: Color(0xFF10B981),
                          ),
                          tooltip: 'Deskew & Enhance',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () => _deskewExistingPage(index),
                        ),
                        IconButton(
                          icon:
                              const Icon(Icons.rotate_right_rounded, size: 18),
                          tooltip: 'Rotate Right',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () => _rotateImage(index, 90),
                        ),
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert_rounded, size: 18),
                          tooltip: 'Page Actions',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onSelected: (val) {
                            if (val == 'deskew') _deskewExistingPage(index);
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
                            const PopupMenuItem(
                              value: 'deskew',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.auto_fix_high_rounded,
                                    size: 18,
                                    color: Color(0xFF10B981),
                                  ),
                                  SizedBox(width: 8),
                                  Text('Deskew & Whiten Page'),
                                ],
                              ),
                            ),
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
                                    color: AppColors.errorRed,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Remove Page',
                                    style: TextStyle(color: AppColors.errorRed),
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.tune_rounded,
                size: 18,
                color: AppColors.primaryBlue,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.pdfConfig,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.25,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Document Name
        TextField(
          controller: _fileNameController,
          decoration: InputDecoration(
            labelText: l10n.outputFilename,
            suffixText: '.pdf',
            prefixIcon: const Icon(Icons.description_outlined, size: 19),
          ),
        ),
        const SizedBox(height: 14),

        // Page Size
        DropdownButtonFormField<AppPdfPageSize>(
          key: ValueKey(_config.pageSize),
          isExpanded: true,
          initialValue: _config.pageSize,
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
        const SizedBox(height: 12),

        // Orientation
        DropdownButtonFormField<AppPdfOrientation>(
          key: ValueKey(_config.orientation),
          isExpanded: true,
          initialValue: _config.orientation,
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
        const SizedBox(height: 12),

        // Margins
        DropdownButtonFormField<AppPdfMargins>(
          key: ValueKey(_config.margins),
          isExpanded: true,
          initialValue: _config.margins,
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
        const SizedBox(height: 12),

        // Image Fit
        DropdownButtonFormField<AppPdfImageFit>(
          key: ValueKey(_config.imageFit),
          isExpanded: true,
          initialValue: _config.imageFit,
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
        const SizedBox(height: 12),

        // Images per page
        DropdownButtonFormField<AppPdfImagesPerPage>(
          key: ValueKey(_config.imagesPerPage),
          isExpanded: true,
          initialValue: _config.imagesPerPage,
          decoration: InputDecoration(labelText: l10n.imagesPerPage),
          items: AppPdfImagesPerPage.values.map((perPage) {
            return DropdownMenuItem(
              value: perPage,
              child: Text(perPage.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _config = _config.copyWith(imagesPerPage: val));
            }
          },
        ),
        const SizedBox(height: 14),

        // Options Switches in subtle Studio Container
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.darkSurfaceSecondary.withValues(alpha: 0.45)
                : AppColors.lightSurfaceSecondary.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: Column(
              children: [
                SwitchListTile(
                  dense: true,
                  title: Text(
                    l10n.addPageNumbers,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  value: _config.showPageNumbers,
                  onChanged: (v) => setState(
                    () => _config = _config.copyWith(showPageNumbers: v),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  dense: true,
                  title: Text(
                    l10n.convertToGrayscale,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  value: _config.grayscale,
                  onChanged: (v) => setState(
                    () => _config = _config.copyWith(grayscale: v),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  dense: true,
                  title: Text(
                    l10n.searchablePdf,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    l10n.searchablePdfSubtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  value: _config.searchablePdf,
                  onChanged: (v) => setState(
                    () => _config = _config.copyWith(searchablePdf: v),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 18),
        const Divider(height: 1),
        const SizedBox(height: 18),

        // Advanced Target Size Optimizer
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.successGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.speed_outlined,
                color: AppColors.successGreen,
                size: 18,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                l10n.fileSizeOptimizer,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        DropdownButtonFormField<PdfCompressionMode>(
          key: ValueKey(_config.compressionMode),
          isExpanded: true,
          initialValue: _config.compressionMode,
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
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: AppColors.primaryBlue.withValues(alpha: 0.28),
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
                      color: AppColors.primaryBlue,
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Iterative Target Compression',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          color: AppColors.primaryBlue,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  'Iteratively tunes resolution & encoding until the PDF strictly fits under your maximum size limit.',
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
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Target Limit',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(_targetUnit),
                        isExpanded: true,
                        initialValue: _targetUnit,
                        decoration: const InputDecoration(
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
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

                Text(
                  'Quick Presets:',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _presetChip('200 KB', 200, 'KB'),
                    _presetChip('500 KB', 500, 'KB'),
                    _presetChip('1 MB', 1, 'MB'),
                    _presetChip('2 MB', 2, 'MB'),
                    _presetChip('5 MB', 5, 'MB'),
                    _presetChip('10 MB', 10, 'MB'),
                  ],
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 24),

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
                : const Icon(Icons.picture_as_pdf_rounded, size: 20),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _isConverting
                    ? 'Processing & Verifying Size...'
                    : '${l10n.generatePdf} (${_images.length} pages)',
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
        _targetSizeController.text.trim() == val.toString() &&
        _targetUnit == unit;
    return InkWell(
      onTap: () {
        HapticService.selection();
        setState(() {
          _targetSizeController.text = val.toString();
          _targetUnit = unit;
        });
      },
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryBlue
              : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: isSelected
                ? AppColors.primaryBlue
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
