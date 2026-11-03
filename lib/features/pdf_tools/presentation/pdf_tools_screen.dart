import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/services/review_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../common/widgets/app_card.dart';
import '../../common/widgets/metric_badge.dart';
import '../../history/data/history_repository.dart';
import '../../history/domain/models/history_entry.dart';
import '../../settings/data/settings_controller.dart';
import '../domain/models/pdf_tool_item.dart';
import '../domain/services/pdf_tools_service.dart';
import '../../common/widgets/digital_signature_dialog.dart';
import 'widgets/pdf_visual_organizer_dialog.dart';
import 'widgets/pdf_target_compress_dialog.dart';
import '../../document_scanner/domain/services/document_scanner_service.dart';
import '../../document_scanner/presentation/document_scanner_dialog.dart';

class PdfToolsScreen extends ConsumerStatefulWidget {
  final void Function(int tabIndex, {int subTab})? onNavigate;

  const PdfToolsScreen({
    super.key,
    this.onNavigate,
  });

  @override
  ConsumerState<PdfToolsScreen> createState() => _PdfToolsScreenState();
}

class _PdfToolsScreenState extends ConsumerState<PdfToolsScreen> {
  bool _isProcessing = false;
  final TextEditingController _searchController = TextEditingController();
  PdfToolCategory _selectedCategory = PdfToolCategory.all;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleToolSelected(PdfToolType type) async {
    switch (type) {
      case PdfToolType.merge:
        await _runMergePdfs();
        break;
      case PdfToolType.split:
        await _runSplitPdf();
        break;
      case PdfToolType.pdfToImage:
        await _runPdfToImage();
        break;
      case PdfToolType.compress:
        await _runCompressPdf();
        break;
      case PdfToolType.extractPages:
        await _runExtractPages();
        break;
      case PdfToolType.rotatePages:
        await _runRotatePages();
        break;
      case PdfToolType.removePages:
        await _runRemovePages();
        break;
      case PdfToolType.addPageNumbers:
        await _runAddPageNumbers();
        break;
      case PdfToolType.addWatermark:
        await _runAddWatermark();
        break;
      case PdfToolType.protect:
        await _runPasswordProtect();
        break;
      case PdfToolType.removePassword:
        await _runRemovePassword();
        break;
      case PdfToolType.organizePages:
        await _runOrganizePages();
        break;
      case PdfToolType.signPdf:
        await _runSignPdf();
        break;
      case PdfToolType.ocrSearchablePdf:
        await _runOcrSearchablePdf();
        break;
      case PdfToolType.viewMetadata:
        await _runViewMetadata();
        break;
      case PdfToolType.batesNumbering:
        await _runBatesNumbering();
        break;
      case PdfToolType.documentScanner:
        await _runDocumentScanner();
        break;
    }
  }

  Future<void> _runMergePdfs() async {
    final files = await FileService.pickPdfFiles(allowMultiple: true);
    if (!mounted) return;
    if (files.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least 2 PDF files to merge.'),
        ),
      );
      return;
    }

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      'Merged_Document',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.mergePdfs(inputPaths: files, outputPath: outPath);
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Merge PDFs', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('PDFs Merged Successfully', outPath);
      }
    } catch (e) {
      _showError('Merge failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runSplitPdf() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      final generated = await PdfToolsService.splitPdf(
        inputPath: files.first,
        outputDirectory: outDir,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Split PDF', files, generated.first, duration);
      if (mounted) {
        _showSuccessDialog(
          'PDF Split into ${generated.length} pages',
          generated.first,
        );
      }
    } catch (e) {
      _showError('Split failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runPdfToImage() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final inputPdf = files.first;
    final meta = await PdfToolsService.readMetadata(inputPdf);
    if (!mounted) return;

    if (meta.pageCount <= 0) {
      _showError('This PDF document has no readable pages.');
      return;
    }

    int selectedDpi = 300;
    String selectedFormat = 'jpg';
    int jpegQuality = 92;
    bool convertAll = true;
    final pageRangeCtrl = TextEditingController(text: '1-${meta.pageCount}');
    final baseName = FileUtils.getFileNameWithoutExtension(inputPdf);

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.photo_library_outlined,
                    color: Color(0xFF0284C7),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Convert PDF to Images',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkSurface : AppColors.lightSurfaceSecondary,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.picture_as_pdf_rounded, size: 20, color: Colors.redAccent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${FileUtils.getFileName(inputPdf)} (${meta.pageCount} ${meta.pageCount == 1 ? 'page' : 'pages'})',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Resolution / Quality',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 150, label: Text('150 DPI\nWeb', textAlign: TextAlign.center)),
                        ButtonSegment(value: 300, label: Text('300 DPI\nPrint', textAlign: TextAlign.center)),
                        ButtonSegment(value: 600, label: Text('600 DPI\nUltra HD', textAlign: TextAlign.center)),
                      ],
                      selected: {selectedDpi},
                      onSelectionChanged: (set) => setDState(() => selectedDpi = set.first),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Output Image Format',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'jpg', label: Text('JPG (Photo)')),
                        ButtonSegment(value: 'png', label: Text('PNG (Lossless)')),
                        ButtonSegment(value: 'webp', label: Text('WEBP')),
                      ],
                      selected: {selectedFormat},
                      onSelectionChanged: (set) => setDState(() => selectedFormat = set.first),
                    ),
                    if (selectedFormat == 'jpg' || selectedFormat == 'webp') ...[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Compression Quality:', style: TextStyle(fontSize: 12)),
                          Text('$jpegQuality%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Slider(
                        value: jpegQuality.toDouble(),
                        min: 50,
                        max: 100,
                        divisions: 10,
                        label: '$jpegQuality%',
                        onChanged: (val) => setDState(() => jpegQuality = val.round()),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text(
                      'Pages to Extract',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: true,
                          label: Text('All Pages (1-${meta.pageCount})'),
                          icon: const Icon(Icons.select_all_rounded, size: 16),
                        ),
                        const ButtonSegment(
                          value: false,
                          label: Text('Custom Range'),
                          icon: Icon(Icons.tune_rounded, size: 16),
                        ),
                      ],
                      selected: {convertAll},
                      onSelectionChanged: (set) =>
                          setDState(() => convertAll = set.first),
                    ),
                    if (!convertAll) ...[
                      const SizedBox(height: 4),
                      TextField(
                        controller: pageRangeCtrl,
                        decoration: InputDecoration(
                          hintText: 'e.g. 1, 3-5, 8',
                          labelText: 'Page numbers or ranges',
                          helperText: 'Extracts only specified pages (max: ${meta.pageCount})',
                          prefixIcon: const Icon(Icons.format_list_numbered_rounded),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(ctx).pop(true),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Convert to Images'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true || !mounted) return;

    List<int>? targetPages;
    if (!convertAll) {
      targetPages = _parsePageRanges(pageRangeCtrl.text, meta.pageCount);
      if (targetPages.isEmpty) {
        _showError('No valid pages entered in page range.');
        return;
      }
    }

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      final result = await PdfToolsService.renderPdfToImages(
        PdfToImageParams(
          inputPath: inputPdf,
          outputDirectory: outDir,
          format: selectedFormat,
          dpi: selectedDpi,
          quality: jpegQuality,
          selectedPages1Based: targetPages,
          baseName: baseName,
        ),
      );
      final duration = DateTime.now().difference(startTime);

      if (!result.isSuccess) {
        throw Exception(result.errorMessage ?? 'Failed to render PDF pages');
      }

      await _recordHistory('PDF to Image', files, result.outputPaths.first, duration);
      if (mounted) {
        _showPdfToImageSuccessDialog(result, selectedDpi, selectedFormat);
      }
    } catch (e) {
      _showError('Conversion failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  List<int> _parsePageRanges(String text, int maxPages) {
    final Set<int> result = {};
    final parts = text.split(',');
    for (final rawPart in parts) {
      final part = rawPart.trim();
      if (part.isEmpty) continue;
      if (part.contains('-')) {
        final rangeParts = part.split('-');
        if (rangeParts.length == 2) {
          final start = int.tryParse(rangeParts[0].trim());
          final end = int.tryParse(rangeParts[1].trim());
          if (start != null && end != null && start <= end) {
            for (int i = start; i <= end; i++) {
              if (i >= 1 && i <= maxPages) {
                result.add(i);
              }
            }
          }
        }
      } else {
        final single = int.tryParse(part);
        if (single != null && single >= 1 && single <= maxPages) {
          result.add(single);
        }
      }
    }
    final sorted = result.toList()..sort();
    return sorted;
  }

  void _showPdfToImageSuccessDialog(
    PdfToImageResult result,
    int dpi,
    String format,
  ) {
    HapticService.success();
    ref
        .read(settingsProvider.notifier)
        .incrementConversionCount()
        .then(ReviewService.checkAndPromptReview)
        .ignore();

    final firstImage =
        result.outputPaths.isNotEmpty ? result.outputPaths.first : null;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: AppColors.successGreen,
              size: 26,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${result.totalPagesRendered} ${result.totalPagesRendered == 1 ? 'Image' : 'Images'} Extracted!',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MetricBadge(
                    label: '${result.totalPagesRendered} images',
                    icon: Icons.photo_library_outlined,
                    color: AppColors.primaryBlue.withValues(alpha: 0.12),
                    textColor: AppColors.primaryBlue,
                  ),
                  MetricBadge(
                    label: '$dpi DPI',
                    icon: Icons.high_quality_rounded,
                    color: AppColors.accentCyan.withValues(alpha: 0.12),
                    textColor: AppColors.accentCyan,
                  ),
                  MetricBadge(
                    label: format.toUpperCase(),
                    icon: Icons.image_outlined,
                    color: AppColors.accentPurple.withValues(alpha: 0.12),
                    textColor: AppColors.accentPurple,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Saved in output directory:\n${result.outputDirectory}',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              FileService.openDirectory(result.outputDirectory);
            },
            icon: const Icon(Icons.folder_open_rounded, size: 16),
            label: const Text('Open Folder'),
          ),
          if (firstImage != null)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                FileService.openFile(firstImage);
              },
              icon: const Icon(Icons.image_rounded, size: 16),
              label: const Text('View Image'),
            ),
        ],
      ),
    );
  }

  Future<void> _runCompressPdf() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final outDir = await FileService.getEffectiveOutputDirectory(
      ref.read(settingsProvider).defaultOutputDirectory,
    );
    final base = FileUtils.getFileNameWithoutExtension(files.first);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      '${base}_optimized',
      'pdf',
    );

    if (!mounted) return;

    final res = await PdfTargetCompressDialog.show(
      context: context,
      inputPath: files.first,
      outputPath: outPath,
    );

    if (res != null && res.isSuccess) {
      await _recordHistory(
        'Target-Size PDF Compress',
        files,
        res.outputPath,
        res.duration,
      );
    }

    // Cleanup cached file picker buffers
    for (final f in files) {
      FileService.deleteFileIfCached(f).ignore();
    }
  }

  Future<void> _runExtractPages() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final textCtrl = TextEditingController(text: '1');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Extract Pages'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter page numbers to extract (separated by commas):'),
            const SizedBox(height: 12),
            TextField(
              controller: textCtrl,
              decoration: const InputDecoration(hintText: 'e.g. 1, 3, 5'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Extract'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final pageNums = textCtrl.text
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();

    if (pageNums.isEmpty) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      'Extracted_Pages',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.extractPages(
        inputPath: files.first,
        pageNumbers1Based: pageNums,
        outputPath: outPath,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Extract Pages', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('Pages Extracted Successfully', outPath);
      }
    } catch (e) {
      _showError('Extraction failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runRotatePages() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    int selectedAngle = 90;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: const Text('Rotate PDF Pages'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Select rotation angle for all pages:'),
              const SizedBox(height: 16),
              Center(
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 90, label: Text('90° CW')),
                    ButtonSegment(value: 180, label: Text('180°')),
                    ButtonSegment(value: 270, label: Text('270° CCW')),
                  ],
                  selected: {selectedAngle},
                  onSelectionChanged: (set) =>
                      setDState(() => selectedAngle = set.first),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Rotate'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      'Rotated_Document',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.rotatePages(
        inputPath: files.first,
        angleDegrees: selectedAngle,
        outputPath: outPath,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Rotate PDF', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('PDF Rotated Successfully', outPath);
      }
    } catch (e) {
      _showError('Rotation failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runRemovePages() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final textCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Selected Pages'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter page numbers to DELETE (separated by commas):'),
            const SizedBox(height: 12),
            TextField(
              controller: textCtrl,
              decoration: const InputDecoration(hintText: 'e.g. 2, 4'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final pagesToRemove = textCtrl.text
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();

    if (pagesToRemove.isEmpty) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      'Removed_Pages_Document',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.removePages(
        inputPath: files.first,
        pagesToRemove1Based: pagesToRemove,
        outputPath: outPath,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Remove Pages', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('Pages Removed Successfully', outPath);
      }
    } catch (e) {
      _showError('Page removal failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runAddPageNumbers() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      'Numbered_Document',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.addPageNumbers(
        inputPath: files.first,
        outputPath: outPath,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Add Page Numbers', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('Page Numbers Added Successfully', outPath);
      }
    } catch (e) {
      _showError('Adding page numbers failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runAddWatermark() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final textCtrl = TextEditingController(text: 'CONFIDENTIAL');
    double rotation = -45.0;
    double fontSize = 42.0;
    double opacity = 0.22;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          return AlertDialog(
            title: Row(
              children: const [
                Icon(Icons.branding_watermark_outlined, color: AppColors.primaryBlue, size: 20),
                SizedBox(width: 8),
                Text('Customize Watermark'),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: textCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Watermark Text',
                        hintText: 'e.g. CONFIDENTIAL, DRAFT, COPY',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setDlgState(() {}),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      children: ['CONFIDENTIAL', 'DRAFT', 'COPY', 'SAMPLE'].map((preset) {
                        return ActionChip(
                          label: Text(preset, style: const TextStyle(fontSize: 11)),
                          onPressed: () {
                            textCtrl.text = preset;
                            setDlgState(() {});
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Rotation Angle', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        Text('${rotation.toInt()}°', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    Slider(
                      value: rotation,
                      min: -90.0,
                      max: 90.0,
                      divisions: 18,
                      onChanged: (val) => setDlgState(() => rotation = val),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Font Size', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        Text('${fontSize.toInt()} pt', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    Slider(
                      value: fontSize,
                      min: 20.0,
                      max: 72.0,
                      divisions: 26,
                      onChanged: (val) => setDlgState(() => fontSize = val),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Opacity', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        Text('${(opacity * 100).toInt()}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    Slider(
                      value: opacity,
                      min: 0.08,
                      max: 0.60,
                      divisions: 26,
                      onChanged: (val) => setDlgState(() => opacity = val),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Apply Watermark'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true || textCtrl.text.trim().isEmpty || !mounted) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      'Watermarked_Document',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.addWatermark(
        inputPath: files.first,
        watermarkText: textCtrl.text.trim(),
        outputPath: outPath,
        rotationDegrees: rotation,
        fontSize: fontSize,
        opacity: opacity,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Add Watermark', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('Watermark Applied Successfully', outPath);
      }
    } catch (e) {
      _showError('Watermarking failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runBatesNumbering() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final prefixCtrl = TextEditingController(text: 'EXHIBIT-');
    final startNumCtrl = TextEditingController(text: '1');
    final suffixCtrl = TextEditingController(text: '');
    int digitCount = 6;
    String position = 'bottom_right';
    const fontSize = 10.0;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final startNum = int.tryParse(startNumCtrl.text.trim()) ?? 1;
          final previewStr = '${prefixCtrl.text.trim()}${startNum.toString().padLeft(digitCount, '0')}${suffixCtrl.text.trim()}';

          return AlertDialog(
            title: Row(
              children: const [
                Icon(Icons.gavel_rounded, color: AppColors.primaryBlue, size: 20),
                SizedBox(width: 8),
                Text('Legal Bates Numbering'),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.primaryBlue.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.primaryBlue.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Sample Bates Number:', style: TextStyle(fontSize: 11, color: Colors.grey)),
                          const SizedBox(height: 2),
                          Text(
                            previewStr,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.1),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: prefixCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Prefix',
                              hintText: 'e.g. EXHIBIT-, CASE-',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: startNumCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Start #',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: suffixCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Suffix (Opt)',
                              hintText: 'e.g. -CONF',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text('Zero-Padding Digits:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 4, label: Text('4 (0001)')),
                        ButtonSegment(value: 6, label: Text('6 (000001)')),
                        ButtonSegment(value: 8, label: Text('8 (00000001)')),
                      ],
                      selected: {digitCount},
                      onSelectionChanged: (set) => setDlgState(() => digitCount = set.first),
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    ),
                    const SizedBox(height: 16),
                    const Text('Position:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: position,
                      decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'bottom_right', child: Text('Bottom Right (Standard Legal)')),
                        DropdownMenuItem(value: 'top_right', child: Text('Top Right')),
                        DropdownMenuItem(value: 'bottom_center', child: Text('Bottom Center')),
                        DropdownMenuItem(value: 'top_left', child: Text('Top Left')),
                        DropdownMenuItem(value: 'bottom_left', child: Text('Bottom Left')),
                      ],
                      onChanged: (val) {
                        if (val != null) setDlgState(() => position = val);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Apply Bates Numbers'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true || !mounted) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final outPath = FileUtils.getSafeUniquePath(outDir, 'Bates_Stamped_Document', 'pdf');

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.applyBatesNumbering(
        BatesNumberingParams(
          inputPath: files.first,
          outputPath: outPath,
          prefix: prefixCtrl.text.trim(),
          startNumber: int.tryParse(startNumCtrl.text.trim()) ?? 1,
          digitCount: digitCount,
          suffix: suffixCtrl.text.trim(),
          position: position,
          fontSize: fontSize,
        ),
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Bates Numbering', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('Bates Numbering Applied Successfully', outPath);
      }
    } catch (e) {
      _showError('Bates numbering failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runDocumentScanner() async {
    if (widget.onNavigate != null) {
      widget.onNavigate!(1);
      return;
    }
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
      await _recordHistory('Document Scanner', images, result.outputPath, result.duration);
      if (mounted) {
        _showSuccessDialog('Document Scanned & Enhanced Successfully', result.outputPath);
      }
    }
  }

  Future<void> _runPasswordProtect() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final pwdCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Encrypt & Password Protect'),
        content: TextField(
          controller: pwdCtrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Document Open Password',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Encrypt'),
          ),
        ],
      ),
    );

    if (confirmed != true || pwdCtrl.text.isEmpty || !mounted) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      'Protected_Document',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.passwordProtect(
        inputPath: files.first,
        password: pwdCtrl.text,
        outputPath: outPath,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Password Protect', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('PDF Protected Successfully', outPath);
      }
    } catch (e) {
      _showError('Protection failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runRemovePassword() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final pwdCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove PDF Password'),
        content: TextField(
          controller: pwdCtrl,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Authorized Password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );

    if (confirmed != true || pwdCtrl.text.isEmpty || !mounted) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      'Unlocked_Document',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.removePassword(
        inputPath: files.first,
        password: pwdCtrl.text,
        outputPath: outPath,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Remove Password', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('PDF Password Removed Successfully', outPath);
      }
    } catch (e) {
      _showError('Password removal failed (Incorrect password?): $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runOrganizePages() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final result = await PdfVisualOrganizerDialog.show(context, files.first);
    if (result == null || !mounted) {
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      return;
    }

    final order = (result['order'] as List).cast<int>();
    final rotations = (result['rotations'] as Map).cast<int, int>();

    final outDir = await FileService.getEffectiveOutputDirectory(
      ref.read(settingsProvider).defaultOutputDirectory,
    );
    final base = FileUtils.getFileNameWithoutExtension(files.first);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      '${base}_organized',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.reorganizePdf(
        inputPath: files.first,
        pageOrder1Based: order,
        pageRotationsDegrees: rotations,
        outputPath: outPath,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Organize PDF', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('PDF Reorganized Successfully', outPath);
      }
    } catch (e) {
      _showError('Reorganizing PDF failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runSignPdf() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    // Show Digital Signature Drawing Pad
    final sigBytes = await DigitalSignatureDialog.show(context);
    if (sigBytes == null || !mounted) {
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      return;
    }

    final meta = await PdfToolsService.readMetadata(files.first);
    if (!mounted) return;

    // Position & Target Page Selection Dialog
    String selectedPos = 'bottom_right';
    int selectedTargetPage = -1; // -1: last page, 0: first page, -2: all pages

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF97316).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.draw_outlined,
                    color: Color(0xFFF97316),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Stamp Signature on PDF',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Signature preview thumbnail
                    Center(
                      child: Container(
                        height: 70,
                        width: 140,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.darkSurface : AppColors.lightSurfaceSecondary,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                          ),
                        ),
                        child: Image.memory(sigBytes, fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Target Page',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: [
                        const ButtonSegment(value: -1, label: Text('Last Page')),
                        const ButtonSegment(value: 0, label: Text('First Page')),
                        if (meta.pageCount > 1)
                          const ButtonSegment(value: -2, label: Text('All Pages')),
                      ],
                      selected: {selectedTargetPage},
                      onSelectionChanged: (set) =>
                          setDState(() => selectedTargetPage = set.first),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Placement Position',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'bottom_left', label: Text('Bottom Left')),
                        ButtonSegment(value: 'bottom_right', label: Text('Bottom Right')),
                        ButtonSegment(value: 'center', label: Text('Center')),
                        ButtonSegment(value: 'top_right', label: Text('Top Right')),
                      ],
                      selected: {selectedPos},
                      onSelectionChanged: (set) =>
                          setDState(() => selectedPos = set.first),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF97316),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(ctx).pop(true),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Apply Signature'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true || !mounted) {
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      return;
    }

    final outDir = await FileService.getEffectiveOutputDirectory(
      ref.read(settingsProvider).defaultOutputDirectory,
    );
    final base = FileUtils.getFileNameWithoutExtension(files.first);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      '${base}_signed',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.stampSignature(
        inputPath: files.first,
        signatureBytes: sigBytes,
        outputPath: outPath,
        pageIndex: selectedTargetPage,
        position: selectedPos,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Sign PDF', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('PDF Signed Successfully', outPath);
      }
    } catch (e) {
      _showError('Signing PDF failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Future<void> _runOcrSearchablePdf() async {
    final files = await FileService.pickDocumentOrImageFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final inputPath = files.first;
    final isPdf = FileUtils.getFileExtension(inputPath).toLowerCase() == 'pdf';
    bool maskSensitive = false;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.document_scanner_outlined,
                    color: Color(0xFF6366F1),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'OCR to Searchable PDF',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkSurface : AppColors.lightSurfaceSecondary,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                            size: 22,
                            color: isPdf ? Colors.redAccent : AppColors.primaryBlue,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  FileUtils.getFileName(inputPath),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isPdf ? 'Scanned PDF Document' : 'Document Image',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.6),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.15 : 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.lock_outline_rounded, color: Color(0xFF10B981), size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '100% Offline Optical Character Recognition. All text recognition runs on-device with zero cloud exposure.',
                              style: TextStyle(fontSize: 12, color: Color(0xFF10B981), height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'What this tool does:',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '• Preserves the original visual scan with pixel-perfect fidelity.\n'
                      '• Overlays an invisible, selectable text layer at exact word coordinates.\n'
                      '• Enables Ctrl+F search, text selection, copy-pasting, and screen readers.',
                      style: TextStyle(fontSize: 12, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: maskSensitive,
                      title: const Text('Mask Aadhaar / ID numbers', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: const Text('Replaces detected 12-digit numbers with XXXX for privacy', style: TextStyle(fontSize: 11)),
                      onChanged: (val) => setDState(() => maskSensitive = val),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(ctx).pop(true),
                icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                label: const Text('Generate Searchable PDF'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true || !mounted) return;

    final outDir = await FileService.getEffectiveOutputDirectory(
      ref.read(settingsProvider).defaultOutputDirectory,
    );
    final base = FileUtils.getFileNameWithoutExtension(inputPath);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      '${base}_searchable',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      final result = await PdfToolsService.createSearchablePdfWithOcr(
        OcrSearchablePdfParams(
          inputPath: inputPath,
          outputPath: outPath,
          maskAadhaar: maskSensitive,
        ),
      );
      final duration = DateTime.now().difference(startTime);

      if (!result.isSuccess) {
        throw Exception(result.errorMessage ?? 'OCR Searchable PDF generation failed');
      }

      await _recordHistory('OCR Searchable PDF', files, outPath, duration);
      if (mounted) {
        _showOcrSearchablePdfSuccessDialog(result);
      }
    } catch (e) {
      _showError('OCR Searchable PDF failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  void _showOcrSearchablePdfSuccessDialog(OcrSearchablePdfResult result) {
    HapticService.success();
    ref
        .read(settingsProvider.notifier)
        .incrementConversionCount()
        .then(ReviewService.checkAndPromptReview)
        .ignore();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: AppColors.successGreen,
              size: 26,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Searchable PDF Ready!',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MetricBadge(
                    label: '${result.totalPagesProcessed} ${result.totalPagesProcessed == 1 ? 'page' : 'pages'}',
                    icon: Icons.layers_rounded,
                    color: AppColors.primaryBlue.withValues(alpha: 0.12),
                    textColor: AppColors.primaryBlue,
                  ),
                  MetricBadge(
                    label: '${result.totalWordsRecognized} words indexed',
                    icon: Icons.text_snippet_rounded,
                    color: AppColors.accentCyan.withValues(alpha: 0.12),
                    textColor: AppColors.accentCyan,
                  ),
                  MetricBadge(
                    label: 'Ctrl+F Ready',
                    icon: Icons.search_rounded,
                    color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                    textColor: const Color(0xFF6366F1),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Saved to:\n${result.outputPath}',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              FileService.openDirectory(
                File(result.outputPath).parent.path,
              );
            },
            icon: const Icon(Icons.folder_open_rounded, size: 16),
            label: const Text('Open Folder'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              FileService.openFile(result.outputPath);
            },
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
            label: const Text('Open Searchable PDF'),
          ),
        ],
      ),
    );
  }

  Future<void> _runViewMetadata() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    setState(() => _isProcessing = true);
    try {
      final meta = await PdfToolsService.readMetadata(files.first);
      if (!mounted) return;
      setState(() => _isProcessing = false);

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('PDF Document Properties'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _metaRow('Title:', meta.title),
                _metaRow('Author:', meta.author),
                _metaRow('Subject:', meta.subject),
                _metaRow('Total Pages:', '${meta.pageCount}'),
                _metaRow(
                  'File Size:',
                  FileUtils.formatBytes(meta.fileSizeBytes),
                ),
                _metaRow('Creator / Tool:', meta.creator),
                _metaRow('Producer:', meta.producer),
                if (meta.creationDate != null)
                  _metaRow(
                    'Creation Date:',
                    meta.creationDate!.toLocal().toString(),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        _showError('Failed to read metadata: $e');
      }
    } finally {
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  Widget _metaRow(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Colors.grey,
              ),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Future<void> _recordHistory(
    String op,
    List<String> inputs,
    String output,
    Duration dur,
  ) async {
    final outBytes = File(output).existsSync() ? File(output).lengthSync() : 0;
    final inBytes = inputs.fold<int>(
      0,
      (s, p) => s + (File(p).existsSync() ? File(p).lengthSync() : 0),
    );

    await ref
        .read(historyListProvider.notifier)
        .addEntry(
          HistoryEntry(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            operationType: op,
            inputFiles: inputs,
            outputFile: output,
            inputTotalBytes: inBytes,
            outputBytes: outBytes,
            timestamp: DateTime.now(),
            duration: dur,
            isSuccess: true,
          ),
        );
  }

  void _showSuccessDialog(String title, String outputPath) {
    HapticService.success();
    final settings = ref.read(settingsProvider);
    if (settings.autoOpenAfterProcessing && File(outputPath).existsSync()) {
      FileService.openFile(outputPath);
    }
    ref
        .read(settingsProvider.notifier)
        .incrementConversionCount()
        .then(ReviewService.checkAndPromptReview)
        .ignore();

    final exists = File(outputPath).existsSync();
    final sizeBytes = exists ? File(outputPath).lengthSync() : 0;
    final parentDir = File(outputPath).parent.path;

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
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurfaceSecondary.withValues(alpha: 0.55)
                    : AppColors.lightSurfaceSecondary,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: AppColors.primaryBlue,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          FileUtils.getFileName(outputPath),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${FileUtils.formatBytes(sizeBytes)} • ${FileService.getFriendlyDirectoryLabel(parentDir)}',
                          style: TextStyle(
                            fontSize: 11.8,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.65),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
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
                  child: const Text('Close'),
                ),
                OutlinedButton.icon(
                  onPressed: () => FileService.openDirectory(parentDir),
                  icon: const Icon(Icons.folder_open_outlined, size: 16),
                  label: const Text('Open Folder'),
                ),
                OutlinedButton.icon(
                  onPressed: () => FileService.shareFile(outputPath),
                  icon: const Icon(Icons.share_outlined, size: 16),
                  label: const Text('Share'),
                ),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    FileService.openFile(outputPath);
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('Open File'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  void _showError(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
    }
  }

  List<PdfToolType> _filterTools(List<PdfToolType> tools) {
    if (_searchQuery.trim().isEmpty) return tools;
    final query = _searchQuery.toLowerCase().trim();
    return tools.where((tool) {
      final inTitle = tool.title.toLowerCase().contains(query);
      final inDesc = tool.description.toLowerCase().contains(query);
      final inKeywords = tool.keywords.any((k) => k.contains(query));
      return inTitle || inDesc || inKeywords;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final bool isMobile = width < 600;
          final int cols = width >= 1050
              ? 4
              : width >= 720
                  ? 3
                  : 2;
          final double aspectRatio = isMobile ? 1.10 : 1.35;
          final double horizontalPadding = isMobile ? 16 : 28;
          final double verticalPadding = isMobile ? 16 : 24;

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: verticalPadding,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(theme, isMobile),
                    SizedBox(height: isMobile ? 14 : 18),
                    _buildSearchBar(theme, isMobile),
                    SizedBox(height: isMobile ? 12 : 16),
                    _buildCategoryPills(theme, isMobile),
                    SizedBox(height: isMobile ? 16 : 20),
                    if (_isProcessing) ...[
                      _buildProcessingBanner(theme),
                      const SizedBox(height: 16),
                    ],
                    _buildContent(theme, isMobile, cols, aspectRatio),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, bool isMobile) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isMobile ? 18 : 24),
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
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: AppColors.successGreen.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.successGreen.withValues(alpha: 0.42),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF34D399),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'Offline',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF6EE7B7),
                      ),
                    ),
                  ],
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
                  '${PdfToolType.values.length} PRO UTILITIES',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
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
                padding: EdgeInsets.all(isMobile ? 9 : 11),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6366F1), AppColors.accentCyan],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.handyman_rounded,
                  color: Colors.white,
                  size: isMobile ? 20 : 23,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PDF Tools Suite',
                      style: TextStyle(
                        fontSize: isMobile ? 20 : 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Comprehensive offline PDF utilities for merging, splitting, compressing, OCR, Bates stamping, signing & encryption.',
                      style: TextStyle(
                        fontSize: isMobile ? 11.5 : 12.8,
                        color: Colors.white.withValues(alpha: 0.74),
                        height: 1.35,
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

  Widget _buildSearchBar(ThemeData theme, bool isMobile) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      height: isMobile ? 42 : 46,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          width: 1,
        ),
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (val) {
          setState(() {
            _searchQuery = val;
          });
        },
        style: TextStyle(fontSize: isMobile ? 12.5 : 14),
        decoration: InputDecoration(
          hintText: isMobile
              ? 'Search ${PdfToolType.values.length} PDF utilities...'
              : 'Search ${PdfToolType.values.length} PDF utilities (e.g. merge, compress, protect, sign)...',
          hintStyle: TextStyle(
            fontSize: isMobile ? 12 : 13.5,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: isMobile ? 18 : 20,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16),
                  splashRadius: 16,
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(
            vertical: isMobile ? 10 : 12,
            horizontal: 8,
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryPills(ThemeData theme, bool isMobile) {
    final isDark = theme.brightness == Brightness.dark;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: PdfToolCategory.values.map((cat) {
          final isSelected = _selectedCategory == cat;
          final count = cat == PdfToolCategory.all
              ? PdfToolType.values.length
              : PdfToolType.values.where((t) => t.category == cat).length;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  setState(() {
                    _selectedCategory = cat;
                  });
                },
                borderRadius: BorderRadius.circular(20),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 12 : 16,
                    vertical: isMobile ? 7 : 9,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primaryBlue
                        : (isDark ? AppColors.darkSurface : AppColors.lightSurface),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primaryBlue
                          : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                      width: 1,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: AppColors.primaryBlue.withValues(alpha: 0.25),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        cat.icon,
                        size: isMobile ? 14 : 16,
                        color: isSelected
                            ? Colors.white
                            : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        cat.label,
                        style: TextStyle(
                          fontSize: isMobile ? 11.5 : 13,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? Colors.white
                              : theme.colorScheme.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.25)
                              : theme.colorScheme.onSurface.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: isMobile ? 9.5 : 10.5,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? Colors.white
                                : theme.colorScheme.onSurface.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildContent(ThemeData theme, bool isMobile, int cols, double aspectRatio) {
    if (_searchQuery.trim().isNotEmpty) {
      final filtered = _filterTools(PdfToolType.values);
      if (filtered.isEmpty) {
        return _buildEmptySearchState(theme);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Search Results (${filtered.length})',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
          _buildGrid(filtered, theme, isMobile, cols, aspectRatio),
        ],
      );
    }

    if (_selectedCategory != PdfToolCategory.all) {
      final tools = PdfToolType.values.where((t) => t.category == _selectedCategory).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(_selectedCategory, tools.length, theme),
          _buildGrid(tools, theme, isMobile, cols, aspectRatio),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFeaturedCompressorCard(theme, isMobile),
        for (final cat in [
          PdfToolCategory.organize,
          PdfToolCategory.edit,
          PdfToolCategory.security,
        ]) ...[
          _buildSectionHeader(
            cat,
            cat == PdfToolCategory.security
                ? PdfToolType.values.where((t) => t.category == cat && t != PdfToolType.compress).length
                : PdfToolType.values.where((t) => t.category == cat).length,
            theme,
          ),
          _buildGrid(
            cat == PdfToolCategory.security
                ? PdfToolType.values.where((t) => t.category == cat && t != PdfToolType.compress).toList()
                : PdfToolType.values.where((t) => t.category == cat).toList(),
            theme,
            isMobile,
            cols,
            aspectRatio,
          ),
          SizedBox(height: isMobile ? 18 : 26),
        ],
      ],
    );
  }

  Widget _buildFeaturedCompressorCard(ThemeData theme, bool isMobile) {
    final isDark = theme.brightness == Brightness.dark;
    const accentColor = Color(0xFF10B981); // Emerald Green
    const gradientColors = [Color(0xFF059669), Color(0xFF10B981)];

    return Container(
      margin: EdgeInsets.only(bottom: isMobile ? 18 : 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  const Color(0xFF064E3B).withValues(alpha: 0.35),
                  const Color(0xFF0B1924),
                ]
              : [
                  const Color(0xFFF0FDF4),
                  Colors.white,
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(isMobile ? 16 : 20),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.35 : 0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: isDark ? 0.12 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _isProcessing ? null : () => _handleToolSelected(PdfToolType.compress),
          borderRadius: BorderRadius.circular(isMobile ? 16 : 20),
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 14 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: isMobile ? 38 : 46,
                      height: isMobile ? 38 : 46,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(isMobile ? 11 : 13),
                        boxShadow: [
                          BoxShadow(
                            color: accentColor.withValues(alpha: 0.36),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.tune_rounded,
                        color: Colors.white,
                        size: isMobile ? 20 : 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                'Compress PDF',
                                style: TextStyle(
                                  fontSize: isMobile ? 16 : 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: isDark ? 0.22 : 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: accentColor.withValues(alpha: 0.4),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Text(
                                  'Target Size',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: accentColor,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Strict Target Limit Optimizer',
                            style: TextStyle(
                              fontSize: isMobile ? 11 : 12.5,
                              fontWeight: FontWeight.w600,
                              color: accentColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.all(isMobile ? 7 : 9),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: isDark ? 0.20 : 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: isMobile ? 16 : 18,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: isMobile ? 10 : 12),
                Text(
                  'Reduce PDF to strict target sizes (100 KB, 500 KB, 1 MB, 2 MB, etc.) with lossless text and smart multi-pass offline optimization.',
                  style: TextStyle(
                    fontSize: isMobile ? 11.5 : 12.8,
                    height: 1.35,
                    color: isDark ? Colors.white.withValues(alpha: 0.72) : const Color(0xFF475569),
                  ),
                ),
                SizedBox(height: isMobile ? 12 : 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final size in ['100 KB', '200 KB', '500 KB', '1 MB', '2 MB', 'Custom'])
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isMobile ? 8 : 10,
                          vertical: isMobile ? 4 : 5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : const Color(0xFFCBD5E1),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          size,
                          style: TextStyle(
                            fontSize: isMobile ? 10.5 : 11.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white70 : const Color(0xFF334155),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(PdfToolCategory category, int count, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(category.icon, size: 16, color: theme.colorScheme.primary),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              category.label,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(List<PdfToolType> tools, ThemeData theme, bool isMobile, int cols, double aspectRatio) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        crossAxisSpacing: isMobile ? 10 : 16,
        mainAxisSpacing: isMobile ? 10 : 16,
        childAspectRatio: aspectRatio,
      ),
      itemCount: tools.length,
      itemBuilder: (context, index) {
        return _buildToolCard(tools[index], theme, isMobile);
      },
    );
  }

  Widget _buildToolCard(PdfToolType tool, ThemeData theme, bool isMobile) {
    final isDark = theme.brightness == Brightness.dark;
    return AppCard(
      onTap: _isProcessing ? null : () => _handleToolSelected(tool),
      padding: EdgeInsets.all(isMobile ? 10 : 16),
      borderRadius: isMobile ? 14 : 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: isMobile ? 32 : 42,
                height: isMobile ? 32 : 42,
                decoration: BoxDecoration(
                  color: tool.accentColor.withValues(alpha: isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(isMobile ? 9 : 12),
                ),
                child: Icon(
                  tool.icon,
                  color: tool.accentColor,
                  size: isMobile ? 17 : 22,
                ),
              ),
              if (tool.badge != null)
                Flexible(
                  child: Container(
                    margin: const EdgeInsets.only(left: 4),
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 5 : 8,
                      vertical: isMobile ? 2 : 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: tool.accentColor.withValues(alpha: isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: tool.accentColor.withValues(alpha: 0.3),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      tool.badge!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isMobile ? 8.5 : 10.5,
                        fontWeight: FontWeight.w700,
                        color: tool.accentColor,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                )
              else
                Icon(
                  Icons.arrow_forward_rounded,
                  size: isMobile ? 14 : 16,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tool.title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: isMobile ? 12 : 14.5,
                  letterSpacing: -0.2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                tool.description,
                style: TextStyle(
                  fontSize: isMobile ? 9.5 : 11.5,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  height: 1.2,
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

  Widget _buildEmptySearchState(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 48,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 12),
            Text(
              'No PDF tools found matching "$_searchQuery"',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Text(
              'Try searching for "merge", "password", "sign", or "compress"',
              style: TextStyle(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
              icon: const Icon(Icons.clear_rounded, size: 16),
              label: const Text('Clear Search'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProcessingBanner(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryBlue.withValues(alpha: 0.3),
        ),
      ),
      child: const Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Executing PDF tool operation offline...',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryBlue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
