import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../common/widgets/app_card.dart';
import '../../common/widgets/metric_badge.dart';
import '../data/history_repository.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _selectedFilter = 'All';

  Future<void> _exportReport() async {
    final repo = ref.read(historyRepositoryProvider);
    final reportText = await repo.exportReportAsText();

    final tempDir = await FileService.getTempProcessingDirectory();
    final reportFile = File('$tempDir/processing_report.txt');
    await reportFile.writeAsString(reportText);

    await FileService.shareFile(
      reportFile.path,
      text: 'Image to PDF Pro - Processing Report',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final history = ref.watch(historyListProvider);

    final filtered = _selectedFilter == 'All'
        ? history
        : history
              .where((item) => item.operationType.contains(_selectedFilter))
              .toList();

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Processing History',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'All local operations and generated documents are logged here',
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface.withOpacity(0.6),
                      ),
                    ),
                  ],
                ),
                if (history.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _exportReport,
                        icon: const Icon(Icons.download_outlined, size: 16),
                        label: const Text('Export Report'),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            ref.read(historyListProvider.notifier).clearAll(),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                        label: const Text('Clear All'),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 20),

            // Filter Chips
            Wrap(
              spacing: 8,
              children: ['All', 'PDF', 'Convert', 'Resize', 'Compress'].map((
                f,
              ) {
                final isSelected = _selectedFilter == f;
                return ChoiceChip(
                  label: Text(f),
                  selected: isSelected,
                  onSelected: (_) => setState(() => _selectedFilter = f),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            if (filtered.isEmpty)
              AppCard(
                padding: const EdgeInsets.symmetric(
                  vertical: 48,
                  horizontal: 24,
                ),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.history_toggle_off,
                        size: 48,
                        color: theme.colorScheme.onSurface.withOpacity(0.3),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No history records found',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface.withOpacity(0.7),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Convert images or run PDF tools to see detailed logs here.',
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.onSurface.withOpacity(0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = filtered[index];
                  final fileExists = File(item.outputFile).existsSync();

                  return Dismissible(
                    key: ValueKey(item.id),
                    direction: DismissDirection.horizontal,
                    background: Container(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: AppColors.successGreen,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.share, color: Colors.white, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'Share',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    secondaryBackground: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            'Delete',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(Icons.delete_outline, color: Colors.white, size: 20),
                        ],
                      ),
                    ),
                    confirmDismiss: (direction) async {
                      HapticService.medium();
                      if (direction == DismissDirection.startToEnd) {
                        if (fileExists) {
                          FileService.shareFile(item.outputFile);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('File not found or has been moved.'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        }
                        return false;
                      } else {
                        ref.read(historyListProvider.notifier).deleteEntry(item.id);
                        return true;
                      }
                    },
                    child: AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: item.isSuccess
                                ? AppColors.primaryBlue.withOpacity(0.1)
                                : Colors.red.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            item.isSuccess
                                ? Icons.description_outlined
                                : Icons.error_outline,
                            color: item.isSuccess
                                ? AppColors.primaryBlue
                                : Colors.red,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                FileUtils.getFileName(item.outputFile),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  MetricBadge(label: item.operationType),
                                  MetricBadge(
                                    label: FileUtils.formatBytes(
                                      item.outputBytes,
                                    ),
                                  ),
                                  if (item.reductionPercentage > 0)
                                    MetricBadge(
                                      label:
                                          '-${item.reductionPercentage.toStringAsFixed(1)}%',
                                      color: Colors.green.withOpacity(0.12),
                                      textColor: Colors.green.shade700,
                                    ),
                                  MetricBadge(
                                    label: '${item.duration.inMilliseconds} ms',
                                  ),
                                  MetricBadge(
                                    label: item.timestamp
                                        .toLocal()
                                        .toString()
                                        .split('.')
                                        .first,
                                  ),
                                ],
                              ),
                              if (item.notes != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  item.notes!,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: theme.colorScheme.onSurface
                                        .withOpacity(0.6),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (fileExists) ...[
                          IconButton(
                            icon: const Icon(Icons.folder_open_outlined, size: 18),
                            tooltip: 'Open in Folder',
                            onPressed: () =>
                                FileService.openContainingFolder(item.outputFile),
                          ),
                          IconButton(
                            icon: const Icon(Icons.share_outlined, size: 18),
                            tooltip: 'Share File',
                            onPressed: () =>
                                FileService.shareFile(item.outputFile),
                          ),
                          IconButton(
                            icon: const Icon(Icons.open_in_new, size: 18),
                            tooltip: 'Open File',
                            onPressed: () =>
                                FileService.openFile(item.outputFile),
                          ),
                        ],
                      ],
                    ),
                  ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
