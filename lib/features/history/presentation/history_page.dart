// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/download_history_service.dart';
import '../domain/download_record.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.service});

  final DownloadHistoryService service;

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
      await widget.service.openFolder(record.folderPath);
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
      required this.selected,
      required this.onSelected});

  final DownloadRecord record;
  final VoidCallback onOpenFolder;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F5ED).withValues(alpha: .96),
          border: Border.all(color: const Color(0xFFD7CFBE)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Checkbox(
                value: selected,
                onChanged: (value) => onSelected(value ?? false)),
            Icon(
                record.kind == DownloadRecordKind.video
                    ? Icons.movie_outlined
                    : Icons.image_outlined,
                color: const Color(0xFF435841)),
            const SizedBox(width: 9),
            Expanded(
                child: Text(record.fileName,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF28312B)))),
          ]),
          const SizedBox(height: 10),
          Text('Dung lượng: ${_formatSize(record.sizeBytes)}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF77796F))),
          const SizedBox(height: 7),
          const Text('Đường dẫn tệp',
              style: TextStyle(fontSize: 11, color: Color(0xFF77796F))),
          SelectableText(record.filePath,
              style: const TextStyle(fontSize: 12, color: Color(0xFF3B433D))),
          const SizedBox(height: 7),
          const Text('URL gốc',
              style: TextStyle(fontSize: 11, color: Color(0xFF77796F))),
          SelectableText(record.originalUrl,
              maxLines: 3,
              style: const TextStyle(fontSize: 12, color: Color(0xFF3B433D))),
          const SizedBox(height: 7),
          Text('Đã lưu: ${_formatDate(record.savedAt)}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF77796F))),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: onOpenFolder,
              icon: const Icon(Icons.folder_open_outlined, size: 18),
              label: const Text('Mở thư mục'),
            ),
          ),
        ]),
      );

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
