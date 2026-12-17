// ignore: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';

import '../data/download_history_service.dart';
import '../domain/download_record.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage(
      {super.key, required this.service, required this.onRedownload});

  final DownloadHistoryService service;
  final Future<void> Function(DownloadRecord record) onRedownload;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<DownloadRecord>> _records;
  final Set<String> _selected = {};
  final TextEditingController _search = TextEditingController();
  _HistorySort _sort = _HistorySort.newest;

  @override
  void initState() {
    super.initState();
    _records = widget.service.load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<DownloadRecord> _visibleRecords(List<DownloadRecord> records) {
    final query = _search.text.trim().toLowerCase();
    final visible = records
        .where((record) =>
            query.isEmpty ||
            record.fileName.toLowerCase().contains(query) ||
            record.filePath.toLowerCase().contains(query) ||
            record.originalUrl.toLowerCase().contains(query) ||
            (record.kind == DownloadRecordKind.video ? 'video' : 'ảnh photo')
                .contains(query) ||
            (record.sizeBytes?.toString().contains(query) ?? false) ||
            _formatDate(record.savedAt).toLowerCase().contains(query))
        .toList();
    visible.sort((a, b) {
      final byDate = b.savedAt.compareTo(a.savedAt);
      switch (_sort) {
        case _HistorySort.newest:
          return byDate;
        case _HistorySort.oldest:
          return a.savedAt.compareTo(b.savedAt);
        case _HistorySort.largest:
          return (b.sizeBytes ?? -1).compareTo(a.sizeBytes ?? -1);
        case _HistorySort.smallest:
          return (a.sizeBytes ?? 1 << 62).compareTo(b.sizeBytes ?? 1 << 62);
        case _HistorySort.videoFirst:
          final type = _kindOrder(a.kind).compareTo(_kindOrder(b.kind));
          return type == 0 ? byDate : type;
        case _HistorySort.photoFirst:
          final type = _kindOrder(b.kind).compareTo(_kindOrder(a.kind));
          return type == 0 ? byDate : type;
      }
    });
    return visible;
  }

  int _kindOrder(DownloadRecordKind kind) =>
      kind == DownloadRecordKind.video ? 0 : 1;

  String _formatDate(DateTime value) {
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty) return;
    await widget.service.deleteFiles(_selected);
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _records = widget.service.load();
    });
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Xóa toàn bộ lịch sử?'),
              content: const Text(
                  'Thao tác này chỉ xóa danh sách lịch sử, không xóa các tệp media đã lưu.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Hủy')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Xóa tất cả'))
              ],
            ));
    if (confirmed != true) return;
    await widget.service.clear();
    if (mounted)
      setState(() {
        _selected.clear();
        _records = widget.service.load();
      });
  }

  Future<void> _openFolder(DownloadRecord record) async {
    try {
      await widget.service.revealFile(record.filePath);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', ''))));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF0ECE2),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF0ECE2),
          title: const Text('Lịch sử đã lưu',
              style: TextStyle(fontFamily: 'Georgia')),
          actions: [
            if (_selected.isNotEmpty)
              IconButton(
                  tooltip: 'Xóa mục đã chọn',
                  onPressed: _deleteSelected,
                  icon: const Icon(Icons.delete_outline)),
            IconButton(
                tooltip: 'Xóa toàn bộ lịch sử',
                onPressed: _clearAll,
                icon: const Icon(Icons.delete_sweep_outlined)),
          ],
        ),
        body: Stack(children: [
          const Positioned.fill(
              child: CustomPaint(painter: _HistoryWashPainter())),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: FutureBuilder<List<DownloadRecord>>(
                future: _records,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                        child:
                            Text('Không đọc được lịch sử: ${snapshot.error}'));
                  }
                  final records = snapshot.data ?? const [];
                  final visible = _visibleRecords(records);
                  return Column(children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 16, 22, 10),
                      child: Column(children: [
                        TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Tìm tên file, URL hoặc ngày…',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Xóa tìm kiếm',
                                    onPressed: () {
                                      _search.clear();
                                      setState(() {});
                                    },
                                    icon: const Icon(Icons.close_rounded)),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(children: [
                          const Icon(Icons.sort_rounded,
                              size: 18, color: Color(0xFF536456)),
                          const SizedBox(width: 8),
                          const Text('Sắp xếp',
                              style: TextStyle(
                                  fontSize: 12, color: Color(0xFF536456))),
                          const SizedBox(width: 10),
                          Expanded(
                              child: DropdownButton<_HistorySort>(
                            value: _sort,
                            isExpanded: true,
                            isDense: true,
                            underline: const SizedBox.shrink(),
                            items: const [
                              DropdownMenuItem(
                                  value: _HistorySort.newest,
                                  child: Text('Ngày mới nhất')),
                              DropdownMenuItem(
                                  value: _HistorySort.oldest,
                                  child: Text('Ngày cũ nhất')),
                              DropdownMenuItem(
                                  value: _HistorySort.largest,
                                  child: Text('Dung lượng lớn nhất')),
                              DropdownMenuItem(
                                  value: _HistorySort.smallest,
                                  child: Text('Dung lượng nhỏ nhất')),
                              DropdownMenuItem(
                                  value: _HistorySort.videoFirst,
                                  child: Text('Loại · Video trước')),
                              DropdownMenuItem(
                                  value: _HistorySort.photoFirst,
                                  child: Text('Loại · Ảnh trước')),
                            ],
                            onChanged: (value) {
                              if (value != null) setState(() => _sort = value);
                            },
                          )),
                          Text('${visible.length}/${records.length}',
                              style: const TextStyle(
                                  fontSize: 11, color: Color(0xFF77796F))),
                        ]),
                      ]),
                    ),
                    Expanded(
                        child: visible.isEmpty
                            ? Center(
                                child: Text(records.isEmpty
                                    ? 'Chưa có video hoặc ảnh nào được lưu.'
                                    : 'Không tìm thấy mục phù hợp.'))
                            : ListView.separated(
                                padding:
                                    const EdgeInsets.fromLTRB(22, 8, 22, 36),
                                itemCount: visible.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) => _HistoryCard(
                                  record: visible[index],
                                  selected: _selected
                                      .contains(visible[index].filePath),
                                  onSelected: (value) => setState(() {
                                    value
                                        ? _selected.add(visible[index].filePath)
                                        : _selected
                                            .remove(visible[index].filePath);
                                  }),
                                  onOpenFolder: () =>
                                      _openFolder(visible[index]),
                                  onRedownload: () =>
                                      widget.onRedownload(visible[index]),
                                ),
                              )),
                  ]);
                },
              ),
            ),
          ),
        ]),
      );
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard(
      {required this.record,
      required this.onOpenFolder,
      required this.onRedownload,
      required this.selected,
      required this.onSelected});

  final DownloadRecord record;
  final VoidCallback onOpenFolder;
  final VoidCallback onRedownload;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final accent = record.kind == DownloadRecordKind.video
        ? const Color(0xFF596E62)
        : const Color(0xFFA36D4D);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F6EF).withValues(alpha: .97),
        border: Border.all(color: const Color(0xFFD7CFBE)),
        borderRadius: BorderRadius.circular(13),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF29291F).withValues(alpha: .035),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Checkbox(
          value: selected,
          onChanged: (value) => onSelected(value ?? false),
          visualDensity: VisualDensity.compact,
          activeColor: const Color(0xFF34423A),
        ),
        _HistoryThumbnail(record: record),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(record.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Color(0xFF28312B))),
            const SizedBox(height: 5),
            Wrap(
                spacing: 8,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .11),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                        record.kind == DownloadRecordKind.video
                            ? 'VIDEO'
                            : 'ẢNH',
                        style: TextStyle(
                            fontSize: 9,
                            letterSpacing: .7,
                            fontWeight: FontWeight.w700,
                            color: accent)),
                  ),
                  Text(_formatSize(record.sizeBytes),
                      style: const TextStyle(
                          fontSize: 10, color: Color(0xFF77796F))),
                  Text(_formatDate(record.savedAt),
                      style: const TextStyle(
                          fontSize: 10, color: Color(0xFF77796F))),
                ]),
            const SizedBox(height: 3),
            Tooltip(
              message: '${record.filePath}\n${record.originalUrl}',
              child: Text(record.originalUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: 10, color: Color(0xFF85877E))),
            ),
          ]),
        ),
        const SizedBox(width: 4),
        Column(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: 'Hiện file trong thư mục',
            visualDensity: VisualDensity.compact,
            onPressed: onOpenFolder,
            icon: const Icon(Icons.drive_file_move_outline, size: 19),
          ),
          IconButton.filledTonal(
            tooltip: 'Tải lại',
            visualDensity: VisualDensity.compact,
            onPressed: onRedownload,
            icon: const Icon(Icons.download_rounded, size: 18),
          ),
        ]),
      ]),
    );
  }

  String _formatDate(DateTime value) {
    final local = value.toLocal();
    final date =
        '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  String _formatSize(int? bytes) {
    if (bytes == null) return 'Chưa rõ';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(unit == 0 ? 0 : 1)} ${units[unit]}';
  }
}

class _HistoryThumbnail extends StatelessWidget {
  const _HistoryThumbnail({required this.record});

  final DownloadRecord record;

  @override
  Widget build(BuildContext context) {
    final image = record.thumbnailUrl;
    final isPhoto = record.kind == DownloadRecordKind.photo;
    Widget fallback() => Container(
          color: const Color(0xFFE9E5DB),
          alignment: Alignment.center,
          child: Icon(
            isPhoto ? Icons.image_outlined : Icons.play_arrow_rounded,
            color: const Color(0xFF657267),
            size: 27,
          ),
        );

    Widget localImage() => Image.file(
          File(record.filePath),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback(),
        );

    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        width: 70,
        height: 64,
        child: image != null && image.startsWith('http')
            ? Image.network(
                image,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    isPhoto ? localImage() : fallback(),
              )
            : isPhoto
                ? localImage()
                : fallback(),
      ),
    );
  }
}

enum _HistorySort { newest, oldest, largest, smallest, videoFirst, photoFirst }

class _HistoryWashPainter extends CustomPainter {
  const _HistoryWashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF879187).withValues(alpha: .10);
    final ridge = Path()
      ..moveTo(0, size.height * .72)
      ..quadraticBezierTo(size.width * .22, size.height * .55, size.width * .4,
          size.height * .70)
      ..quadraticBezierTo(
          size.width * .66, size.height * .47, size.width, size.height * .67)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(ridge, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
