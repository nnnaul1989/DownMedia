import 'dart:io';

import 'package:http/http.dart' as http;

import '../../media/data/yt_dlp_service.dart';
import '../../media/domain/media_item.dart';

class DownloadService {
  DownloadService({http.Client? client, YtDlpService? ytDlp})
      : _client = client ?? http.Client(),
        _ytDlp = ytDlp;
  final http.Client _client;
  final YtDlpService? _ytDlp;

  Future<File> download(MediaItem item, String directory,
      {String? formatSelector,
      String? cookieBrowser,
      void Function(double?)? onProgress}) async {
    if (item.provider == MediaProvider.ytDlp) {
      final extractor = _ytDlp;
      if (extractor == null)
        throw Exception('Bộ tải nguồn video đặc biệt chưa được khởi tạo.');
      return extractor.download(item, directory,
          formatSelector: formatSelector,
          cookieBrowser: cookieBrowser,
          onProgress: onProgress);
    }
    final response =
        await _client.send(http.Request('GET', Uri.parse(item.url)));
    if (response.statusCode < 200 || response.statusCode >= 400) {
      throw Exception(
          'Không tải được ${item.fileName} (HTTP ${response.statusCode}).');
    }
    final folder = Directory(directory);
    if (!await folder.exists()) await folder.create(recursive: true);
    final file = await _uniqueFile(folder, item.fileName);
    final sink = file.openWrite();
    try {
      var received = 0;
      final contentRange = response.headers['content-range'];
      final rangeTotal = contentRange == null
          ? null
          : int.tryParse(
              RegExp(r'/([0-9]+)$').firstMatch(contentRange)?.group(1) ?? '');
      final contentLength = response.contentLength;
      final total = contentLength != null && contentLength > 0
          ? contentLength
          : rangeTotal;
      if (total == null || total <= 0) onProgress?.call(null);
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total != null && total > 0)
          onProgress?.call((received / total).clamp(0, 1));
      }
      await sink.flush();
      await sink.close();
      onProgress?.call(1);
      return file;
    } catch (_) {
      await sink.close();
      if (await file.exists()) await file.delete();
      rethrow;
    }
  }

  Future<File> _uniqueFile(Directory directory, String name) async {
    var candidate = File('${directory.path}${Platform.pathSeparator}$name');
    if (!await candidate.exists()) return candidate;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final extension = dot > 0 ? name.substring(dot) : '';
    for (var index = 1; index < 10000; index++) {
      candidate = File(
          '${directory.path}${Platform.pathSeparator}$stem ($index)$extension');
      if (!await candidate.exists()) return candidate;
    }
    throw Exception('Không thể tạo tên tệp mới cho $name.');
  }

  void dispose() => _client.close();
}
