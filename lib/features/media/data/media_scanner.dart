import 'package:http/http.dart' as http;

import 'yt_dlp_service.dart';
import '../domain/media_item.dart';

class MediaScanner {
  MediaScanner({http.Client? client, YtDlpService? ytDlp})
      : _client = client ?? http.Client(),
        _ytDlp = ytDlp;

  final http.Client _client;
  final YtDlpService? _ytDlp;

  static final _mediaExtension = RegExp(
      r'\.(mp4|m4v|mov|webm|mkv|jpg|jpeg|png|webp|gif|heic|avif|bmp|svg)(?:$|[?#])',
      caseSensitive: false);
  static final _videoExtension =
      RegExp(r'\.(mp4|m4v|mov|webm|mkv)(?:$|[?#])', caseSensitive: false);

  Future<List<MediaItem>> scan(String input,
      {void Function(String message)? onStatus, String? cookieBrowser}) async {
    final uri = Uri.tryParse(input.trim());
    if (uri == null ||
        !uri.hasScheme ||
        !{'http', 'https'}.contains(uri.scheme)) {
      throw const FormatException(
          'Vui lòng nhập một URL bắt đầu bằng http:// hoặc https://.');
    }

    if (_mediaExtension
        .hasMatch(uri.path + (uri.hasQuery ? '?${uri.query}' : ''))) {
      return [_item(uri.toString())];
    }

    if (_isDynamicMediaHost(uri.host)) {
      return _scanDynamic(input, onStatus, cookieBrowser: cookieBrowser);
    }

    final response = await _client.get(uri, headers: const {
      'User-Agent': 'MediaSaver/1.0'
    }).timeout(const Duration(seconds: 25));
    if (response.statusCode < 200 || response.statusCode >= 400) {
      throw Exception('Trang trả về mã HTTP ${response.statusCode}.');
    }
    final contentType =
        response.headers['content-type']?.split(';').first.toLowerCase();
    if (contentType != null &&
        (contentType.startsWith('video/') ||
            contentType.startsWith('image/'))) {
      return [_item(uri.toString(), contentType: contentType)];
    }
    final html = response.body;
    final found = <String>{};
    final videoPosters = <String, String>{};
    String? pagePreview;
    final tags = RegExp(r'<(?:video|source|img)\b[^>]*>', caseSensitive: false);
    for (final tag in tags.allMatches(html)) {
      final fullTag = tag.group(0)!;
      final isVideo = RegExp(r'<(?:video|source)\b', caseSensitive: false)
          .hasMatch(fullTag);
      final attrNames =
          isVideo ? r'(?:src|data-src|data-video)' : r'(?:src|data-src)';
      final attr = RegExp('$attrNames\\s*=\\s*["\\x27]([^"\\x27]+)["\\x27]',
              caseSensitive: false)
          .firstMatch(fullTag);
      final raw = attr?.group(1);
      if (raw != null && raw.trim().isNotEmpty) {
        final resolved = _resolve(raw, response.request?.url ?? uri);
        found.add(resolved);
        final poster = _attribute(fullTag, 'poster');
        if (isVideo && poster != null)
          videoPosters[resolved] =
              _resolve(poster, response.request?.url ?? uri);
      }
    }
    final metas = RegExp(r'<meta\b[^>]*>', caseSensitive: false);
    for (final match in metas.allMatches(html)) {
      final tag = match.group(0)!;
      final name = _attribute(tag, 'property') ?? _attribute(tag, 'name');
      if (name != null &&
          {'og:image', 'twitter:image'}.contains(name.toLowerCase())) {
        final content = _attribute(tag, 'content');
        if (content != null) {
          final resolved = _resolve(content, response.request?.url ?? uri);
          found.add(resolved);
          pagePreview ??= resolved;
        }
      }
    }
    final items = found
        .where((url) => _mediaExtension.hasMatch(Uri.parse(url).path +
            (Uri.parse(url).hasQuery ? '?${Uri.parse(url).query}' : '')))
        .map((url) => _item(url,
            thumbnailUrl: videoPosters[url] ??
                (_videoExtension.hasMatch(Uri.parse(url).path)
                    ? pagePreview
                    : null)))
        .toList();
    if (items.isEmpty && _ytDlp != null) {
      return _scanDynamic(input, onStatus, cookieBrowser: cookieBrowser);
    }
    if (items.isEmpty)
      throw Exception(
          'Không tìm thấy URL video hoặc ảnh trực tiếp trong trang này.');
    return items;
  }

  Future<List<MediaItem>> _scanDynamic(
      String url, void Function(String message)? onStatus,
      {String? cookieBrowser}) async {
    final extractor = _ytDlp;
    if (extractor == null) {
      throw Exception(
          'Nguồn video này cần bộ trích xuất macOS; hiện chưa hỗ trợ trên nền tảng này.');
    }
    return extractor.scan(url,
        onStatus: onStatus, cookieBrowser: cookieBrowser);
  }

  bool _isDynamicMediaHost(String host) {
    final normalized = host.toLowerCase();
    return normalized == 'youtu.be' ||
        normalized == 'youtube.com' ||
        normalized.endsWith('.youtube.com') ||
        normalized == 'fb.watch' ||
        _isDomain(normalized, 'dailymotion.com') ||
        _isDomain(normalized, 'dai.ly') ||
        _isDomain(normalized, 'facebook.com') ||
        _isDomain(normalized, 'instagram.com') ||
        _isDomain(normalized, 'tiktok.com') ||
        _isDomain(normalized, 'vimeo.com') ||
        _isDomain(normalized, 'x.com') ||
        _isDomain(normalized, 'twitter.com');
  }

  bool _isDomain(String host, String domain) =>
      host == domain || host.endsWith('.$domain');

  String _resolve(String value, Uri base) {
    final cleaned = value.replaceAll('&amp;', '&').trim();
    return base.resolve(cleaned).toString();
  }

  String? _attribute(String tag, String name) => RegExp(
        '$name\\s*=\\s*["\\x27]([^"\\x27]*)["\\x27]',
        caseSensitive: false,
      ).firstMatch(tag)?.group(1);

  MediaItem _item(String url, {String? contentType, String? thumbnailUrl}) {
    final uri = Uri.parse(url);
    final pathName = uri.pathSegments.isEmpty ? 'media' : uri.pathSegments.last;
    var name =
        Uri.decodeComponent(pathName).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final hasExtension = name.contains('.') && !name.endsWith('.');
    if (!hasExtension && contentType != null) {
      final extension = switch (contentType) {
        'video/mp4' => '.mp4',
        'video/quicktime' => '.mov',
        'video/webm' => '.webm',
        'image/jpeg' => '.jpg',
        'image/png' => '.png',
        'image/gif' => '.gif',
        'image/webp' => '.webp',
        'image/avif' => '.avif',
        'image/svg+xml' => '.svg',
        _ => contentType.startsWith('video/') ? '.mp4' : '.jpg',
      };
      final lastDot = name.lastIndexOf('.');
      if (lastDot > 0) name = name.substring(0, lastDot);
      name = '$name$extension';
    }
    return MediaItem(
      url: url,
      kind: _videoExtension.hasMatch(uri.path) ||
              contentType?.startsWith('video/') == true
          ? MediaKind.video
          : MediaKind.photo,
      fileName: name.isEmpty ? 'media' : name,
      thumbnailUrl:
          thumbnailUrl ?? (_videoExtension.hasMatch(uri.path) ? null : url),
    );
  }

  void dispose() => _client.close();
}
