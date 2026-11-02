import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../domain/models/history_entry.dart';

final historyRepositoryProvider = Provider<HistoryRepository>((ref) {
  return HistoryRepository();
});

final historyListProvider =
    NotifierProvider<HistoryNotifier, List<HistoryEntry>>(HistoryNotifier.new);

class HistoryRepository {
  List<HistoryEntry> _cached = [];
  bool _initialized = false;

  Future<File> _getHistoryFile() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'documentdoctor_history.json'));
    return file;
  }

  Future<File> _getLegacyHistoryFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'imagetopdf_history.json'));
  }

  Future<List<HistoryEntry>> loadHistory() async {
    if (_initialized) return _cached;
    try {
      var file = await _getHistoryFile();
      if (!file.existsSync()) {
        final legacy = await _getLegacyHistoryFile();
        if (legacy.existsSync()) file = legacy;
      }
      if (file.existsSync()) {
        final content = await file.readAsString();
        final List<dynamic> list = jsonDecode(content);
        _cached = list
            .map((e) => HistoryEntry.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {
      _cached = [];
    }
    _initialized = true;
    return _cached;
  }

  Future<void> saveEntry(HistoryEntry entry) async {
    await loadHistory();
    _cached.insert(0, entry);
    if (_cached.length > 100) {
      _cached = _cached.sublist(0, 100);
    }
    await _persist();
  }

  Future<void> clearHistory() async {
    _cached.clear();
    await _persist();
  }

  Future<void> deleteEntry(String id) async {
    await loadHistory();
    _cached.removeWhere((e) => e.id == id);
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final file = await _getHistoryFile();
      final jsonStr = jsonEncode(_cached.map((e) => e.toJson()).toList());
      await file.writeAsString(jsonStr, flush: true);
    } catch (_) {}
  }

  Future<String> exportReportAsText() async {
    await loadHistory();
    final sb = StringBuffer();
    sb.writeln('===========================================');
    sb.writeln('DOCUMENT DOCTOR - PROCESSING REPORT');
    sb.writeln('Generated: ${DateTime.now().toLocal()}');
    sb.writeln('Total Operations Logged: ${_cached.length}');
    sb.writeln('===========================================\n');

    for (final item in _cached) {
      sb.writeln('[${item.timestamp.toLocal()}] ${item.operationType}');
      sb.writeln('Status: ${item.isSuccess ? "Success" : "Failed"}');
      sb.writeln(
        'Input items: ${item.inputFiles.length} (${item.inputTotalBytes} bytes)',
      );
      sb.writeln('Output: ${item.outputFile} (${item.outputBytes} bytes)');
      sb.writeln('Duration: ${item.duration.inMilliseconds} ms');
      if (item.reductionPercentage != 0) {
        sb.writeln(
          'Size change: ${item.reductionPercentage.toStringAsFixed(2)}%',
        );
      }
      if (item.notes != null) {
        sb.writeln('Notes: ${item.notes}');
      }
      sb.writeln('-------------------------------------------');
    }
    return sb.toString();
  }
}

class HistoryNotifier extends Notifier<List<HistoryEntry>> {
  @override
  List<HistoryEntry> build() {
    _load();
    return [];
  }

  HistoryRepository get _repo => ref.read(historyRepositoryProvider);

  Future<void> _load() async {
    final list = await _repo.loadHistory();
    state = List.from(list);
  }

  Future<void> addEntry(HistoryEntry entry) async {
    await _repo.saveEntry(entry);
    state = List.from(await _repo.loadHistory());
  }

  Future<void> clearAll() async {
    await _repo.clearHistory();
    state = [];
  }

  Future<void> deleteEntry(String id) async {
    await _repo.deleteEntry(id);
    state = List.from(await _repo.loadHistory());
  }
}
