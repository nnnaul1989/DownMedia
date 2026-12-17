import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'browser_session_settings.dart';
import '../domain/media_item.dart';

class MediaExtractorException implements Exception {
  const MediaExtractorException(this.message, this.diagnostic);

  final String message;
  final String diagnostic;

  @override
  String toString() => message;
}

class YtDlpService {
  YtDlpService({http.Client? client}) : _client = client ?? http.Client();

  static const _releaseRoot =
      'https://github.com/yt-dlp/yt-dlp/releases/latest/download';
  static const _denoRoot =
      'https://github.com/denoland/deno/releases/latest/download';
  final http.Client _client;
  Future<_EnginePaths>? _engineFuture;
  Future<String?>? _ffmpegPathFuture;

  Future<List<MediaItem>> scan(
    String url, {
    void Function(String message)? onStatus,
    String? cookieBrowser,
  }) async {
    if (!Platform.isMacOS) {
      throw UnsupportedError(
          'Trích xuất link từ website đặc biệt hiện được bật trên macOS trước.');
    }
    final engines = await _getEngines(onStatus);
    final uri = Uri.parse(url);
    final isPlaylist = _isPlaylistUrl(uri);
    if (isPlaylist)
      onStatus?.call('Đang đọc video và chất lượng trong playlist…');
    final args = <String>[
      '--ignore-config',
      '--no-warnings',
      '--no-update',
      '--no-cache-dir',
      '--js-runtimes',
      'deno:${engines.deno.path}',
      '--remote-components',
      'ejs:github',
      ..._facebookCookieArgs(uri, cookieBrowser),
      '--dump-single-json',
      '--skip-download',
      if (isPlaylist) ...['--no-flat-playlist', '--playlist-end', '100'] else
        '--no-playlist',
      url,
    ];
    final result =
        await Process.run(engines.ytDlp.path, args, runInShell: false);
    if (result.exitCode != 0) {
      throw _extractorError(result.stderr.toString());
    }
    final stdout = result.stdout.toString().trim();
    if (stdout.isEmpty)
      throw Exception('Nguồn này không trả về thông tin video.');
    final info = jsonDecode(stdout);
    if (info is! Map<String, dynamic>)
      throw Exception('Không đọc được thông tin media từ nguồn này.');
    final ffmpeg = await _findFfmpeg();
    final entries = info['entries'];
    if (entries is List) {
      final items = <MediaItem>[];
      for (final entry in entries.whereType<Map>()) {
        final item =
            _playlistItem(entry, info, uri, ffmpegAvailable: ffmpeg != null);
        if (item != null) items.add(item);
        if (items.length >= 100) break;
      }
      if (items.isNotEmpty) return items;
    }
    final item = _item(info, uri, ffmpegAvailable: ffmpeg != null);
    return item == null
        ? throw Exception('Nguồn này không có video hoặc ảnh tải được.')
        : [item];
  }

  Future<File> download(MediaItem item, String directory,
      {String? formatSelector,
      String? cookieBrowser,
      void Function(double?)? onProgress}) async {
    if (!Platform.isMacOS) {
      throw UnsupportedError(
          'Tải từ nguồn đặc biệt hiện được bật trên macOS trước.');
    }
    final engines = await _getEngines();
    final folder = Directory(directory);
    if (!await folder.exists()) await folder.create(recursive: true);
    final stem = await _uniqueStem(folder, _stem(item.fileName));
    final output = '${folder.path}${Platform.pathSeparator}$stem.%(ext)s';
    final selectedQualityNeedsFfmpeg =
        formatSelector?.contains('+bestaudio') ?? false;
    final args = <String>[
      '--ignore-config',
      '--no-warnings',
      '--no-update',
      '--no-cache-dir',
      '--js-runtimes',
      'deno:${engines.deno.path}',
      '--remote-components',
      'ejs:github',
      ..._facebookCookieArgs(Uri.tryParse(item.url), cookieBrowser),
      '--no-playlist',
      '--newline',
      '--progress',
      '--progress-template',
      'download:MEDIA_SAVER_PROGRESS:%(progress._percent_str)s',
      '--format',
      formatSelector ?? 'best',
      if (selectedQualityNeedsFfmpeg) ...[
        '--ffmpeg-location',
        (await _findFfmpeg()) ?? 'ffmpeg'
      ],
      '--output',
      output,
      '--print',
      'after_move:filepath',
      item.url,
    ];
    onProgress?.call(null);
    Future<(int, String, String)> run(List<String> commandArgs) async {
      final process = await Process.start(
        engines.ytDlp.path,
        commandArgs,
        runInShell: false,
      );
      Future<String> collect(Stream<List<int>> stream) async {
        final lines = <String>[];
        await for (final line
            in stream.transform(utf8.decoder).transform(const LineSplitter())) {
          lines.add(line);
          final match = RegExp(r'(\d+(?:\.\d+)?)%').firstMatch(line);
          if (match != null) {
            onProgress?.call(
              (double.parse(match.group(1)!) / 100).clamp(0, 1),
            );
          }
        }
        return lines.join('\n');
      }

      final stdoutFuture = collect(process.stdout);
      final stderrFuture = collect(process.stderr);
      final exitCode = await process.exitCode;
      return (exitCode, await stdoutFuture, await stderrFuture);
    }

    // yt-dlp versions and extractors may route progress differently; observe both pipes.
    var result = await run(args);
    if (result.$1 != 0 &&
        RegExp(r'Requested format is not available', caseSensitive: false)
            .hasMatch(result.$3)) {
      // Some sites expose separate audio/video streams only. Retry with yt-dlp's
      // standard paired-stream selector so the site can refresh its format list.
      onProgress?.call(null);
      final fallbackArgs = [...args];
      final formatIndex = fallbackArgs.indexOf('--format');
      if (formatIndex >= 0 && formatIndex + 1 < fallbackArgs.length) {
        fallbackArgs[formatIndex + 1] = 'bestvideo*+bestaudio/best';
      }
      final ffmpeg = await _findFfmpeg();
      if (ffmpeg != null) {
        final ffmpegIndex = fallbackArgs.indexOf('--ffmpeg-location');
        if (ffmpegIndex >= 0 && ffmpegIndex + 1 < fallbackArgs.length) {
          fallbackArgs[ffmpegIndex + 1] = ffmpeg;
        } else {
          final outputIndex = fallbackArgs.indexOf('--output');
          fallbackArgs.insertAll(outputIndex, ['--ffmpeg-location', ffmpeg]);
        }
      }
      final firstFailure = result.$3;
      result = await run(fallbackArgs);
      if (result.$1 != 0) {
        result = (
          result.$1,
          result.$2,
          'Selected format failed:\n$firstFailure\nFallback format failed:\n${result.$3}',
        );
      }
    }
    final stdout = result.$2;
    final stderr = result.$3;
    if (result.$1 != 0) {
      if (RegExp(r'ffmpeg.*(?:not found|not installed|could not be found)',
              caseSensitive: false)
          .hasMatch(stderr)) {
        throw MediaExtractorException(
          'Nguồn này tách video và âm thanh thành hai luồng; cần cài FFmpeg để ghép thành video.',
          'yt-dlp cần FFmpeg để ghép các luồng media:\n$stderr',
        );
      }
      throw _extractorError(stderr);
    }
    onProgress?.call(1);
    final printedPath = stdout
        .toString()
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .lastOrNull;
    if (printedPath != null) {
      final file = File(printedPath);
      if (await file.exists()) return file;
    }
    final matches = await folder
        .list()
        .where((entity) =>
            entity is File && _stem(entity.uri.pathSegments.last) == stem)
        .cast<File>()
        .toList();
    if (matches.isNotEmpty) return matches.first;
    throw Exception('yt-dlp hoàn tất nhưng không tìm thấy tệp đầu ra.');
  }

  Future<_EnginePaths> _ensureEngines(
      [void Function(String message)? onStatus]) async {
    final support = await getApplicationSupportDirectory();
    final folder = Directory(
        '${support.path}${Platform.pathSeparator}media_saver${Platform.pathSeparator}engines');
    if (!await folder.exists()) await folder.create(recursive: true);
    final ytDlp = File('${folder.path}${Platform.pathSeparator}yt-dlp_macos');
    final deno = File('${folder.path}${Platform.pathSeparator}deno');
    if (!await ytDlp.exists()) {
      onStatus?.call('Đang cài bộ đọc video cho macOS…');
      await _downloadVerified(
        Uri.parse('$_releaseRoot/yt-dlp_macos'),
        Uri.parse('$_releaseRoot/SHA2-256SUMS'),
        'yt-dlp_macos',
        ytDlp,
      );
      await _makeExecutable(ytDlp);
    }
    if (!await deno.exists()) {
      onStatus?.call('Đang cài runtime cần cho YouTube…');
      final architecture = await _macArchitecture();
      final asset = architecture == 'arm64'
          ? 'deno-aarch64-apple-darwin.zip'
          : 'deno-x86_64-apple-darwin.zip';
      final archive = File('${folder.path}${Platform.pathSeparator}$asset');
      await _downloadVerified(
        Uri.parse('$_denoRoot/$asset'),
        Uri.parse('$_denoRoot/$asset.sha256sum'),
        asset,
        archive,
      );
      final unzip = await Process.run(
          '/usr/bin/unzip', ['-oq', archive.path, '-d', folder.path]);
      if (unzip.exitCode != 0 || !await deno.exists()) {
        throw Exception('Không giải nén được Deno để xử lý link YouTube.');
      }
      await archive.delete();
      await _makeExecutable(deno);
    }
    return _EnginePaths(ytDlp, deno);
  }

  Future<_EnginePaths> _getEngines(
      [void Function(String message)? onStatus]) async {
    final pending = _engineFuture ??= _ensureEngines(onStatus);
    try {
      return await pending;
    } catch (_) {
      if (identical(_engineFuture, pending)) _engineFuture = null;
      rethrow;
    }
  }

  Future<void> _downloadVerified(Uri binaryUrl, Uri checksumUrl,
      String assetName, File destination) async {
    final checksumResponse =
        await _client.get(checksumUrl).timeout(const Duration(seconds: 45));
    if (checksumResponse.statusCode != 200) {
      throw Exception('Không lấy được checksum chính thức cho $assetName.');
    }
    final expected = _expectedChecksum(checksumResponse.body, assetName);
    final request = http.Request('GET', binaryUrl);
    final response =
        await _client.send(request).timeout(const Duration(minutes: 3));
    if (response.statusCode != 200)
      throw Exception('Không tải được bộ chạy $assetName.');
    final temporary = File('${destination.path}.download');
    final sink = temporary.openWrite();
    await response.stream.pipe(sink);
    final actual = (await sha256.bind(temporary.openRead()).first).toString();
    if (actual != expected) {
      await temporary.delete();
      throw Exception(
          'Checksum không khớp cho $assetName; tệp tải xuống đã bị loại bỏ.');
    }
    if (await destination.exists()) await destination.delete();
    await temporary.rename(destination.path);
  }

  String _expectedChecksum(String sums, String assetName) {
    for (final line in const LineSplitter().convert(sums)) {
      final match =
          RegExp(r'^([a-fA-F0-9]{64})\s+\*?(.+)$').firstMatch(line.trim());
      if (match != null && match.group(2)!.trim() == assetName)
        return match.group(1)!.toLowerCase();
    }
    final directHash =
        RegExp(r'^([a-fA-F0-9]{64})').firstMatch(sums.trim())?.group(1);
    if (directHash != null) return directHash.toLowerCase();
    throw Exception('Checksum chính thức không có mục $assetName.');
  }

  Future<void> _makeExecutable(File file) async {
    final result = await Process.run('/bin/chmod', ['700', file.path]);
    if (result.exitCode != 0)
      throw Exception(
          'Không thể chuẩn bị bộ chạy ${file.uri.pathSegments.last}.');
  }

  Future<String> _macArchitecture() async {
    final result = await Process.run('/usr/bin/uname', ['-m']);
    final architecture = result.stdout.toString().trim();
    if (architecture == 'arm64' || architecture == 'x86_64')
      return architecture;
    throw UnsupportedError('Kiến trúc macOS $architecture chưa được hỗ trợ.');
  }

  bool _isPlaylistUrl(Uri uri) {
    final listId = uri.queryParameters['list'];
    if (uri.path == '/playlist') return true;
    if (listId == null || listId.startsWith('RD')) return false;
    return !uri.queryParameters.containsKey('v');
  }

  List<String> _facebookCookieArgs(Uri? uri, String? browser) {
    if (uri == null ||
        browser == null ||
        !BrowserSessionSettings.supportedBrowsers.containsKey(browser)) {
      return const [];
    }
    final host = uri.host.toLowerCase();
    final isFacebook = host == 'fb.watch' ||
        host == 'facebook.com' ||
        host.endsWith('.facebook.com');
    return isFacebook ? ['--cookies-from-browser', browser] : const [];
  }

  MediaItem? _playlistItem(Map entry, Map<String, dynamic> playlist, Uri base,
      {required bool ffmpegAvailable}) {
    final id = entry['id']?.toString();
    final title = entry['title']?.toString();
    if (title == null || title.isEmpty) return null;
    final entryUrl = entry['webpage_url']?.toString() ??
        entry['original_url']?.toString() ??
        entry['url']?.toString();
    final extractor = (entry['extractor_key'] ??
            entry['extractor'] ??
            playlist['extractor_key'] ??
            '')
        .toString()
        .toLowerCase();
    String? resolved;
    if (entryUrl != null && Uri.tryParse(entryUrl)?.hasScheme == true) {
      resolved = entryUrl;
    } else if (id != null && extractor.contains('youtube')) {
      resolved = 'https://www.youtube.com/watch?v=$id';
    } else if (entryUrl != null) {
      resolved = base.resolve(entryUrl).toString();
    }
    if (resolved == null) return null;
    return _toMediaItem(
      url: resolved,
      title: title,
      id: id,
      ext: entry['ext']?.toString() ?? 'mp4',
      source: (playlist['extractor_key'] ?? playlist['extractor'] ?? 'yt-dlp')
          .toString(),
      thumbnailUrl: _thumbnail(entry),
      qualityOptions: _qualityOptions(entry, ffmpegAvailable: ffmpegAvailable),
    );
  }

  MediaItem? _item(Map<String, dynamic> info, Uri sourceUri,
      {required bool ffmpegAvailable}) {
    final title = info['title']?.toString();
    if (title == null || title.isEmpty) return null;
    final url = info['webpage_url']?.toString() ??
        info['original_url']?.toString() ??
        sourceUri.toString();
    return _toMediaItem(
      url: url,
      title: title,
      id: info['id']?.toString(),
      ext: info['ext']?.toString() ?? 'mp4',
      source:
          (info['extractor_key'] ?? info['extractor'] ?? 'yt-dlp').toString(),
      thumbnailUrl: _thumbnail(info),
      qualityOptions: _qualityOptions(info, ffmpegAvailable: ffmpegAvailable),
    );
  }

  MediaItem _toMediaItem({
    required String url,
    required String title,
    String? id,
    required String ext,
    required String source,
    String? thumbnailUrl,
    List<VideoQualityOption> qualityOptions = const [],
  }) {
    final safeTitle = _sanitize(title);
    final safeId = id == null || id.isEmpty ? '' : ' [$id]';
    final extension =
        RegExp(r'^[a-zA-Z0-9]{2,5}$').hasMatch(ext) ? ext.toLowerCase() : 'mp4';
    final kind =
        const {'jpg', 'jpeg', 'png', 'webp', 'gif', 'avif'}.contains(extension)
            ? MediaKind.photo
            : MediaKind.video;
    return MediaItem(
      url: url,
      kind: kind,
      fileName: '$safeTitle$safeId.$extension',
      title: title,
      provider: MediaProvider.ytDlp,
      sourceLabel: '$source • ${kind == MediaKind.video ? 'video' : 'ảnh'}',
      thumbnailUrl: thumbnailUrl,
      qualityOptions: qualityOptions,
    );
  }

  List<VideoQualityOption> _qualityOptions(Map info,
      {required bool ffmpegAvailable}) {
    final formats = info['formats'];
    if (formats is! List) return const [];
    final videoFormats = formats.whereType<Map>().where((format) {
      final height = format['height'];
      final codec = format['vcodec']?.toString();
      final hasAudio = format['acodec'] != null && format['acodec'] != 'none';
      return height is num &&
          height > 0 &&
          codec != null &&
          codec != 'none' &&
          (hasAudio || ffmpegAvailable);
    }).toList();
    final audioOnly = formats.whereType<Map>().where((format) {
      final codec = format['acodec']?.toString();
      return codec != null && codec != 'none' && format['vcodec'] == 'none';
    }).toList()
      ..sort((a, b) =>
          ((b['abr'] as num?) ?? 0).compareTo((a['abr'] as num?) ?? 0));
    final audioSize = audioOnly.isEmpty ? null : _formatSize(audioOnly.first);
    final byHeight = <int, Map>{};
    for (final format in videoFormats) {
      final height = (format['height'] as num).toInt();
      final old = byHeight[height];
      if (old == null ||
          ((format['tbr'] as num?) ?? 0) > ((old['tbr'] as num?) ?? 0))
        byHeight[height] = format;
    }
    final heights = byHeight.keys.toList()..sort((a, b) => b.compareTo(a));
    return heights.map((height) {
      final format = byHeight[height]!;
      final hasAudio = format['acodec'] != null && format['acodec'] != 'none';
      final estimate = _formatSize(format);
      final size = hasAudio
          ? estimate
          : (estimate == null || audioSize == null
              ? null
              : estimate + audioSize);
      // Avoid pinning to a site-specific format ID: extractors such as
      // Dailymotion can expose a different ID by the time the download starts.
      final selector = hasAudio
          ? 'best[height<=$height]/best'
          : 'bestvideo[height<=$height]+bestaudio/best[height<=$height]/best';
      return VideoQualityOption(
          formatSelector: selector, height: height, estimatedSizeBytes: size);
    }).toList();
  }

  int? _formatSize(Map format) =>
      (format['filesize'] as num?)?.toInt() ??
      (format['filesize_approx'] as num?)?.toInt();

  String? _thumbnail(Map info) {
    final direct = info['thumbnail']?.toString();
    if (direct != null && direct.startsWith('http')) return direct;
    final thumbnails = info['thumbnails'];
    if (thumbnails is List) {
      for (final thumbnail in thumbnails.reversed.whereType<Map>()) {
        final url = thumbnail['url']?.toString();
        if (url != null && url.startsWith('http')) return url;
      }
    }
    return null;
  }

  Future<String?> _findFfmpeg() async {
    final pending = _ffmpegPathFuture ??= () async {
      final candidates = <String>{
        '/opt/homebrew/bin/ffmpeg',
        '/usr/local/bin/ffmpeg',
        ...?Platform.environment['PATH']
            ?.split(Platform.isWindows ? ';' : ':')
            .map((folder) => '$folder${Platform.pathSeparator}ffmpeg'),
      };
      for (final candidate in candidates) {
        if (!await File(candidate).exists()) continue;
        try {
          final result = await Process.run(candidate, ['-version']);
          if (result.exitCode == 0) return candidate;
        } on ProcessException {
          continue;
        }
      }
      return null;
    }();
    return pending;
  }

  String _sanitize(String value) {
    final cleaned = value
        .replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001F]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'[. ]+$'), '');
    final truncated = String.fromCharCodes(cleaned.runes.take(120));
    return truncated.isEmpty ? 'video' : truncated;
  }

  String _stem(String name) {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  Future<String> _uniqueStem(Directory directory, String stem) async {
    final existing = <String>{};
    await for (final entity in directory.list()) {
      if (entity is File) existing.add(_stem(entity.uri.pathSegments.last));
    }
    var candidate = stem;
    var number = 1;
    while (existing.contains(candidate)) {
      candidate = '$stem (${number++})';
    }
    return candidate;
  }

  MediaExtractorException _extractorError(String stderr) {
    final diagnostic = stderr.trim().isEmpty
        ? 'yt-dlp báo lỗi nhưng không trả về log stderr.'
        : stderr.trim();
    final normalized = stderr
        .replaceAll(r'\.', '.')
        .replaceAll(r'\:', ':')
        .replaceAll(r'\/', '/');
    var decoded = normalized;
    try {
      decoded = Uri.decodeComponent(normalized);
    } on FormatException {
      // Keep the original diagnostic when Facebook returns malformed escapes.
    }
    final isFacebookStory =
        RegExp(r'facebook\.com/stories/', caseSensitive: false)
                .hasMatch(normalized) ||
            RegExp(r'facebook\.com/stories/', caseSensitive: false)
                .hasMatch(decoded);
    if (RegExp(
      r'(could not copy.*cookie|failed to decrypt.*cookie|could not find.*cookie.*database|cookies from browser|database.*locked|locked.*cookie)',
      caseSensitive: false,
    ).hasMatch(stderr)) {
      return MediaExtractorException(
        'Không đọc được phiên đăng nhập từ trình duyệt đã chọn. Hãy mở trình duyệt, đăng nhập Facebook và cấp quyền đọc dữ liệu trình duyệt cho Media Saver nếu macOS hỏi.',
        'Không thể nạp cookie từ trình duyệt đã chọn:\n$diagnostic',
      );
    }
    if (isFacebookStory &&
        RegExp(r'facebook\.com/login\.php|facebook\.com/checkpoint',
                caseSensitive: false)
            .hasMatch(normalized)) {
      return MediaExtractorException(
        'Facebook Stories (/stories/…) hiện chưa được app hỗ trợ. Link bị chuyển sang login.php trước khi yt-dlp tìm thấy URL media. Phiên trình duyệt có thể giúp với Reel/video Facebook được hỗ trợ, nhưng chưa bổ sung khả năng tải Stories.',
        'Facebook Story chuyển hướng sang trang đăng nhập:\n$diagnostic',
      );
    }
    if (RegExp(r'facebook\.com/login\.php|facebook\.com/checkpoint',
            caseSensitive: false)
        .hasMatch(normalized)) {
      return MediaExtractorException(
        'Facebook yêu cầu đăng nhập. Bật “Dùng phiên Facebook” và chọn trình duyệt đang đăng nhập; nội dung riêng tư hoặc Story có thể vẫn không truy cập được.',
        'Lỗi yt-dlp khi lấy URL Facebook:\n$diagnostic',
      );
    }
    final lines = stderr
        .split('\n')
        .map((line) => line.replaceFirst(RegExp(r'^\[.*?\]\s*'), '').trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final detail = lines.reversed.take(3).toList().reversed.join(' ');
    final message =
        detail.isEmpty ? 'Không thể lấy media từ nguồn này.' : detail;
    return MediaExtractorException(
      message.length > 360 ? '${message.substring(0, 357)}…' : message,
      'Lỗi yt-dlp:\n$diagnostic',
    );
  }

  void dispose() => _client.close();
}

class _EnginePaths {
  const _EnginePaths(this.ytDlp, this.deno);
  final File ytDlp;
  final File deno;
}
