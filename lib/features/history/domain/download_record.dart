import 'dart:io';

enum DownloadRecordKind { video, photo }

class DownloadRecord {
  const DownloadRecord({
    required this.filePath,
    required this.originalUrl,
    required this.savedAt,
    required this.kind,
    this.sizeBytes,
    this.thumbnailUrl,
  });

  final String filePath;
  final String originalUrl;
  final DateTime savedAt;
  final DownloadRecordKind kind;
  final int? sizeBytes;
  final String? thumbnailUrl;

  String get fileName => Uri.file(filePath).pathSegments.last;
  String get folderPath => File(filePath).parent.path;

  Map<String, Object?> toJson() => {
        'filePath': filePath,
        'originalUrl': originalUrl,
        'savedAt': savedAt.toIso8601String(),
        'kind': kind.name,
        'sizeBytes': sizeBytes,
        'thumbnailUrl': thumbnailUrl,
      };

  factory DownloadRecord.fromJson(Map<String, dynamic> json) => DownloadRecord(
        filePath: json['filePath'] as String,
        originalUrl: json['originalUrl'] as String,
        savedAt: DateTime.parse(json['savedAt'] as String),
        kind: DownloadRecordKind.values.firstWhere(
          (value) => value.name == json['kind'],
          orElse: () => DownloadRecordKind.video,
        ),
        sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
        thumbnailUrl: json['thumbnailUrl'] as String?,
      );

  DownloadRecord copyWith({int? sizeBytes}) => DownloadRecord(
        filePath: filePath,
        originalUrl: originalUrl,
        savedAt: savedAt,
        kind: kind,
        sizeBytes: sizeBytes ?? this.sizeBytes,
        thumbnailUrl: thumbnailUrl,
      );
}
