enum BatchTaskStatus {
  waiting,
  processing,
  completed,
  failed,
  cancelled,
}

class BatchTask {
  final String id;
  final String title;
  final String? inputFilePath;
  final int inputSizeBytes;
  final String outputFormat;
  final String? outputFilePath;
  final int outputSizeBytes;
  final BatchTaskStatus status;
  final double progress; // 0.0 to 1.0
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime? completedAt;

  const BatchTask({
    required this.id,
    required this.title,
    this.inputFilePath,
    this.inputSizeBytes = 0,
    required this.outputFormat,
    this.outputFilePath,
    this.outputSizeBytes = 0,
    this.status = BatchTaskStatus.waiting,
    this.progress = 0.0,
    this.errorMessage,
    required this.createdAt,
    this.completedAt,
  });

  BatchTask copyWith({
    String? id,
    String? title,
    String? inputFilePath,
    int? inputSizeBytes,
    String? outputFormat,
    String? outputFilePath,
    int? outputSizeBytes,
    BatchTaskStatus? status,
    double? progress,
    String? errorMessage,
    DateTime? createdAt,
    DateTime? completedAt,
  }) {
    return BatchTask(
      id: id ?? this.id,
      title: title ?? this.title,
      inputFilePath: inputFilePath ?? this.inputFilePath,
      inputSizeBytes: inputSizeBytes ?? this.inputSizeBytes,
      outputFormat: outputFormat ?? this.outputFormat,
      outputFilePath: outputFilePath ?? this.outputFilePath,
      outputSizeBytes: outputSizeBytes ?? this.outputSizeBytes,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt ?? this.createdAt,
      completedAt: completedAt ?? this.completedAt,
    );
  }

  Duration? get duration {
    if (completedAt != null) {
      return completedAt!.difference(createdAt);
    }
    return null;
  }
}
