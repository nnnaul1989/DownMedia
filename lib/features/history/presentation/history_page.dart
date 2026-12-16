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

  @override
  void initState() {
    super.initState();
    _records = widget.service.load();
  }

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty) return;
    await widget.service.deleteFiles(_selected);
    if (!mounted) return;
    setState(() { _selected.clear(); _records = widget.service.load(); });
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Xóa toàn bộ lịch sử?'),
      content: const Text('Thao tác này chỉ xóa danh sách lịch sử, không xóa các tệp media đã lưu.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Xóa tất cả'))],
    ));
    if (confirmed != true) return;
    await widget.service.clear();
    if (mounted) setState(() { _selected.clear(); _records = widget.service.load(); });
  }

  Future<void> _openFolder(DownloadRecord record) async {
    try {
      await widget.service.openFolder(record.folderPath);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF0ECE2),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF0ECE2),
          title: const Text('Lịch sử đã lưu', style: TextStyle(fontFamily: 'Georgia')),
          actions: [
            if (_selected.isNotEmpty) IconButton(tooltip: 'Xóa mục đã chọn', onPressed: _deleteSelected, icon: const Icon(Icons.delete_outline)),
            IconButton(tooltip: 'Xóa toàn bộ lịch sử', onPressed: _clearAll, icon: const Icon(Icons.delete_sweep_outlined)),
          ],
        ),
        body: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: _HistoryWashPainter())),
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
                    return Center(child: Text('Không đọc được lịch sử: ${snapshot.error}'));
                  }
                  final records = snapshot.data ?? const [];
                  if (records.isEmpty) {
                    return const Center(child: Text('Chưa có video hoặc ảnh nào được lưu.'));
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 36),
                    itemCount: records.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _HistoryCard(
                      record: records[index],
                      selected: _selected.contains(records[index].filePath),
                      onSelected: (value) => setState(() { value ? _selected.add(records[index].filePath) : _selected.remove(records[index].filePath); }),
                      onOpenFolder: () => _openFolder(records[index]),
                    ),
                  );
                },
              ),
            ),
          ),
        ]),
      );
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.record, required this.onOpenFolder, required this.selected, required this.onSelected});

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
            Checkbox(value: selected, onChanged: (value) => onSelected(value ?? false)),
            Icon(record.kind == DownloadRecordKind.video ? Icons.movie_outlined : Icons.image_outlined, color: const Color(0xFF435841)),
            const SizedBox(width: 9),
            Expanded(child: Text(record.fileName, style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF28312B)))),
          ]),
          const SizedBox(height: 10),
          const Text('Đường dẫn tệp', style: TextStyle(fontSize: 11, color: Color(0xFF77796F))),
          SelectableText(record.filePath, style: const TextStyle(fontSize: 12, color: Color(0xFF3B433D))),
          const SizedBox(height: 7),
          const Text('URL gốc', style: TextStyle(fontSize: 11, color: Color(0xFF77796F))),
          SelectableText(record.originalUrl, maxLines: 3, style: const TextStyle(fontSize: 12, color: Color(0xFF3B433D))),
          const SizedBox(height: 7),
          Text('Đã lưu: ${_formatDate(record.savedAt)}', style: const TextStyle(fontSize: 11, color: Color(0xFF77796F))),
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
    final date = '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    final time = '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }
}

class _HistoryWashPainter extends CustomPainter {
  const _HistoryWashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF879187).withValues(alpha: .10);
    final ridge = Path()
      ..moveTo(0, size.height * .72)
      ..quadraticBezierTo(size.width * .22, size.height * .55, size.width * .4, size.height * .70)
      ..quadraticBezierTo(size.width * .66, size.height * .47, size.width, size.height * .67)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(ridge, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
