enum MediaKind { video, photo }
enum MediaProvider { direct, ytDlp }

class VideoQualityOption {
  const VideoQualityOption({
    required this.formatSelector,
    required this.height,
    required this.estimatedSizeBytes,
  });

  final String formatSelector;
  final int height;
  final int? estimatedSizeBytes;

  String get label => '${height}p · ${_formatSize(estimatedSizeBytes)}';

  static String _formatSize(int? bytes) {
    if (bytes == null || bytes <= 0) return 'dung lượng chưa rõ';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var amount = bytes.toDouble();
    var unit = 0;
    while (amount >= 1024 && unit < units.length - 1) {
      amount /= 1024;
      unit++;
    }
    final digits = unit == 0 || amount >= 100 ? 0 : amount >= 10 ? 1 : 2;
    return '~${amount.toStringAsFixed(digits)} ${units[unit]}';
  }
}

class MediaItem {
  const MediaItem({
    required this.url,
    required this.kind,
    required this.fileName,
    this.title,
    this.provider = MediaProvider.direct,
    this.sourceLabel,
    this.thumbnailUrl,
    this.qualityOptions = const [],
  });

  final String url;
  final MediaKind kind;
  final String fileName;
  final String? title;
  final MediaProvider provider;
  final String? sourceLabel;
  final String? thumbnailUrl;
  final List<VideoQualityOption> qualityOptions;
}
