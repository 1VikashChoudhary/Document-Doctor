class HistoryEntry {
  final String id;
  final String operationType; // e.g. "Image to PDF", "Image Converter"
  final List<String> inputFiles;
  final String outputFile;
  final int inputTotalBytes;
  final int outputBytes;
  final DateTime timestamp;
  final Duration duration;
  final bool isSuccess;
  final String? notes;

  const HistoryEntry({
    required this.id,
    required this.operationType,
    required this.inputFiles,
    required this.outputFile,
    required this.inputTotalBytes,
    required this.outputBytes,
    required this.timestamp,
    required this.duration,
    required this.isSuccess,
    this.notes,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'operationType': operationType,
      'inputFiles': inputFiles,
      'outputFile': outputFile,
      'inputTotalBytes': inputTotalBytes,
      'outputBytes': outputBytes,
      'timestamp': timestamp.toIso8601String(),
      'durationMs': duration.inMilliseconds,
      'isSuccess': isSuccess,
      'notes': notes,
    };
  }

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    return HistoryEntry(
      id: json['id'] as String,
      operationType: json['operationType'] as String,
      inputFiles:
          (json['inputFiles'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      outputFile: json['outputFile'] as String? ?? '',
      inputTotalBytes: json['inputTotalBytes'] as int? ?? 0,
      outputBytes: json['outputBytes'] as int? ?? 0,
      timestamp:
          DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      duration: Duration(milliseconds: json['durationMs'] as int? ?? 0),
      isSuccess: json['isSuccess'] as bool? ?? true,
      notes: json['notes'] as String?,
    );
  }

  double get reductionPercentage {
    if (inputTotalBytes <= 0 || outputBytes <= 0) return 0.0;
    final diff = inputTotalBytes - outputBytes;
    return (diff / inputTotalBytes) * 100.0;
  }
}
