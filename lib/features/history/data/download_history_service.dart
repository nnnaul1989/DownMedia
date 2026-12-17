import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/download_record.dart';

class DownloadHistoryService {
  Future<File> _historyFile() async {
    final support = await getApplicationSupportDirectory();
    final folder =
        Directory('${support.path}${Platform.pathSeparator}media_saver');
    if (!await folder.exists()) await folder.create(recursive: true);
    return File('${folder.path}${Platform.pathSeparator}download_history.json');
  }

  Future<List<DownloadRecord>> load() async {
    final file = await _historyFile();
    if (!await file.exists()) return const [];
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! List)
      throw const FormatException(
          'Tệp lịch sử tải xuống không đúng định dạng.');
    final records = decoded
        .whereType<Map<String, dynamic>>()
        .map(DownloadRecord.fromJson)
        .toList()
      ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    for (var index = 0; index < records.length; index++) {
      if (records[index].sizeBytes != null) continue;
      try {
        final stat = await File(records[index].filePath).stat();
        if (stat.type == FileSystemEntityType.file)
          records[index] = records[index].copyWith(sizeBytes: stat.size);
      } on FileSystemException {
        // Older records may point to files that have since been moved or removed.
      }
    }
    return records;
  }

  Future<void> add(DownloadRecord record) async {
    final file = await _historyFile();
    final records = await load();
    final updated =
        [record, ...records].take(500).map((value) => value.toJson()).toList();
    await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(updated),
        flush: true);
  }

  Future<void> deleteFiles(Set<String> filePaths) async {
    final file = await _historyFile();
    final records = await load();
    final updated = records
        .where((record) => !filePaths.contains(record.filePath))
        .map((value) => value.toJson())
        .toList();
    await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(updated),
        flush: true);
  }

  Future<void> clear() async {
    final file = await _historyFile();
    await file.writeAsString('[]', flush: true);
  }

  Future<void> openFolder(String folderPath) async {
    late final ProcessResult result;
    if (Platform.isMacOS) {
      result = await Process.run('open', [folderPath]);
    } else if (Platform.isWindows) {
      result = await Process.run('explorer.exe', [folderPath]);
    } else if (Platform.isLinux) {
      result = await Process.run('xdg-open', [folderPath]);
    } else {
      throw UnsupportedError(
          'Mở thư mục từ lịch sử hiện chỉ hỗ trợ trên máy tính.');
    }
    if (result.exitCode != 0) {
      throw Exception(
          'Không mở được thư mục: ${result.stderr.toString().trim()}');
    }
  }

  Future<void> revealFile(String filePath) async {
    late final ProcessResult result;
    if (Platform.isMacOS) {
      result = await Process.run('open', ['-R', filePath]);
    } else if (Platform.isWindows) {
      result = await Process.run('explorer.exe', ['/select,', filePath]);
    } else if (Platform.isLinux) {
      result = await Process.run('xdg-open', [File(filePath).parent.path]);
    } else {
      throw UnsupportedError(
          'Hiện file trong thư mục hiện chỉ hỗ trợ trên máy tính.');
    }
    if (result.exitCode != 0) {
      throw Exception(
          'Không hiện được tệp: ${result.stderr.toString().trim()}');
    }
  }
}
