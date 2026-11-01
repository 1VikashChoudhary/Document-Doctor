import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/services/review_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../common/widgets/app_card.dart';
import '../../history/data/history_repository.dart';
import '../../history/domain/models/history_entry.dart';
import '../../settings/data/settings_controller.dart';
import '../domain/models/pdf_tool_item.dart';
import '../domain/services/pdf_tools_service.dart';
import '../../common/widgets/digital_signature_dialog.dart';
import 'widgets/pdf_visual_organizer_dialog.dart';

class PdfToolsScreen extends ConsumerStatefulWidget {
  const PdfToolsScreen({super.key});

  @override
  ConsumerState<PdfToolsScreen> createState() => _PdfToolsScreenState();
}

class _PdfToolsScreenState extends ConsumerState<PdfToolsScreen> {
  bool _isProcessing = false;

  Future<void> _handleToolSelected(PdfToolType type) async {
    switch (type) {
      case PdfToolType.merge:
        await _runMergePdfs();
        break;
      case PdfToolType.split:
        await _runSplitPdf();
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
      case PdfToolType.viewMetadata:
        await _runViewMetadata();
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

  Future<void> _runCompressPdf() async {
    final files = await FileService.pickPdfFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;

    final outDir = await FileService.getEffectiveOutputDirectory(ref.read(settingsProvider).defaultOutputDirectory);
    final base = FileUtils.getFileNameWithoutExtension(files.first);
    final outPath = FileUtils.getSafeUniquePath(
      outDir,
      '${base}_compressed',
      'pdf',
    );

    setState(() => _isProcessing = true);
    try {
      final startTime = DateTime.now();
      await PdfToolsService.compressPdf(
        inputPath: files.first,
        outputPath: outPath,
      );
      final duration = DateTime.now().difference(startTime);

      await _recordHistory('Compress PDF', files, outPath, duration);
      if (mounted) {
        _showSuccessDialog('PDF Compressed Successfully', outPath);
      }
    } catch (e) {
      _showError('Compression failed: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      for (final f in files) {
        FileService.deleteFileIfCached(f).ignore();
      }
      FileService.cleanTempProcessingDirectory().ignore();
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Text Watermark'),
        content: TextField(
          controller: textCtrl,
          decoration: const InputDecoration(labelText: 'Watermark Text'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Apply'),
          ),
        ],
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

    // Position Selection Dialog
    String selectedPos = 'bottom_right';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: const Text('Signature Placement'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Where should your signature be placed?'),
              const SizedBox(height: 16),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'bottom_left',
                    label: Text('Bottom Left'),
                  ),
                  ButtonSegment(
                    value: 'center',
                    label: Text('Center'),
                  ),
                  ButtonSegment(
                    value: 'bottom_right',
                    label: Text('Bottom Right'),
                  ),
                ],
                selected: {selectedPos},
                onSelectionChanged: (set) =>
                    setDState(() => selectedPos = set.first),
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
              child: const Text('Apply Signature'),
            ),
          ],
        ),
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
              Icons.check_circle,
              color: AppColors.successGreen,
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text('File created at:\n$outputPath'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          OutlinedButton.icon(
            onPressed: () => FileService.shareFile(outputPath),
            icon: const Icon(Icons.share, size: 16),
            label: const Text('Share'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              FileService.openFile(outputPath);
            },
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Open File'),
          ),
        ],
      ),
    );
  }

  void _showError(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PDF Tools Suite',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Comprehensive offline PDF utilities for merging, splitting, compressing, watermarking & protecting',
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.onSurface.withOpacity(0.6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            if (_isProcessing) ...[
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text('Executing PDF tool operation...'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],

            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth > 950
                    ? 3
                    : constraints.maxWidth > 650
                    ? 2
                    : 1;

                return GridView.count(
                  crossAxisCount: cols,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: cols == 1 ? 1.9 : 1.65,
                  children: PdfToolType.values.map((tool) {
                    return AppCard(
                      onTap: _isProcessing
                          ? null
                          : () => _handleToolSelected(tool),
                      padding: const EdgeInsets.all(16),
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
                                  color: AppColors.primaryBlue.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  tool.icon,
                                  color: AppColors.primaryBlue,
                                  size: 22,
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: theme.colorScheme.onSurface.withOpacity(
                                  0.4,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tool.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tool.description,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurface
                                      .withOpacity(0.6),
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
