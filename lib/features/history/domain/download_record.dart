import 'dart:io';

enum DownloadRecordKind { video, photo }

class DownloadRecord {
  const DownloadRecord({
    required this.filePath,
    required this.originalUrl,
    required this.savedAt,
    required this.kind,
  });

  final String filePath;
  final String originalUrl;
  final DateTime savedAt;
  final DownloadRecordKind kind;

  String get fileName => Uri.file(filePath).pathSegments.last;
  String get folderPath => File(filePath).parent.path;

  Map<String, Object?> toJson() => {
        'filePath': filePath,
        'originalUrl': originalUrl,
        'savedAt': savedAt.toIso8601String(),
        'kind': kind.name,
      };

  factory DownloadRecord.fromJson(Map<String, dynamic> json) => DownloadRecord(
        filePath: json['filePath'] as String,
        originalUrl: json['originalUrl'] as String,
        savedAt: DateTime.parse(json['savedAt'] as String),
        kind: DownloadRecordKind.values.firstWhere(
          (value) => value.name == json['kind'],
          orElse: () => DownloadRecordKind.video,
        ),
      );
}
