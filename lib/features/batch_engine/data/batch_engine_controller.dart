import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/batch_task.dart';

final batchEngineProvider =
    NotifierProvider<BatchEngineNotifier, List<BatchTask>>(
      BatchEngineNotifier.new,
    );

class BatchEngineNotifier extends Notifier<List<BatchTask>> {
  @override
  List<BatchTask> build() => [];

  void addTask(BatchTask task) {
    state = [...state, task];
  }

  void addTasks(List<BatchTask> tasks) {
    state = [...state, ...tasks];
  }

  void updateProgress(String taskId, double progress) {
    state = [
      for (final task in state)
        if (task.id == taskId)
          task.copyWith(
            status: BatchTaskStatus.processing,
            progress: progress.clamp(0.0, 1.0),
          )
        else
          task,
    ];
  }

  void completeTask({
    required String taskId,
    required String outputFilePath,
    required int outputSizeBytes,
  }) {
    state = [
      for (final task in state)
        if (task.id == taskId)
          task.copyWith(
            status: BatchTaskStatus.completed,
            progress: 1.0,
            outputFilePath: outputFilePath,
            outputSizeBytes: outputSizeBytes,
            completedAt: DateTime.now(),
          )
        else
          task,
    ];
  }

  void failTask({required String taskId, required String errorMessage}) {
    state = [
      for (final task in state)
        if (task.id == taskId)
          task.copyWith(
            status: BatchTaskStatus.failed,
            errorMessage: errorMessage,
            completedAt: DateTime.now(),
          )
        else
          task,
    ];
  }

  void cancelTask(String taskId) {
    state = [
      for (final task in state)
        if (task.id == taskId &&
            (task.status == BatchTaskStatus.waiting ||
                task.status == BatchTaskStatus.processing))
          task.copyWith(
            status: BatchTaskStatus.cancelled,
            completedAt: DateTime.now(),
          )
        else
          task,
    ];
  }

  void cancelAll() {
    state = [
      for (final task in state)
        if (task.status == BatchTaskStatus.waiting ||
            task.status == BatchTaskStatus.processing)
          task.copyWith(
            status: BatchTaskStatus.cancelled,
            completedAt: DateTime.now(),
          )
        else
          task,
    ];
  }

  void clearCompleted() {
    state = state
        .where((task) => task.status != BatchTaskStatus.completed)
        .toList();
  }

  void clearAll() {
    state = [];
  }
}
