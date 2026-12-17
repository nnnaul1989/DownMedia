// ignore: deprecated_member_use
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../download/data/download_service.dart';
import '../../media/data/media_scanner.dart';
import '../../media/data/browser_session_settings.dart';
import '../../media/data/yt_dlp_service.dart';
import '../../media/domain/media_item.dart';
import '../../history/data/download_history_service.dart';
import '../../history/domain/download_record.dart';
import '../../history/presentation/history_page.dart';
import '../../storage/data/save_location_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _urlController = TextEditingController();
  late final YtDlpService _ytDlp;
  late final MediaScanner _scanner;
  late final DownloadService _downloads;
  final _history = DownloadHistoryService();
  final _locations = SaveLocationService();
  final _browserSessionSettings = BrowserSessionSettings();
  List<MediaItem> _items = [];
  final Set<String> _selected = {};
  final Map<String, String> _qualitySelection = {};
  String? _folder;
  bool _scanning = false;
  bool _saving = false;
  String? _status;
  String? _errorLog;
  bool _error = false;
  double _downloadProgress = 0;
  bool _downloadIndeterminate = false;
  String? _savedFilePath;
  String? _facebookCookieBrowser;
  bool _updatingFacebookSession = true;

  @override
  void initState() {
    super.initState();
    _ytDlp = YtDlpService();
    _scanner = MediaScanner(ytDlp: _ytDlp);
    _downloads = DownloadService(ytDlp: _ytDlp);
    _browserSessionSettings.loadFacebookBrowser().then((browser) {
      if (mounted) {
        setState(() {
          _facebookCookieBrowser = browser;
          _updatingFacebookSession = false;
        });
      }
    });
    _locations.suggestedFolder().then((folder) {
      if (mounted) setState(() => _folder = folder);
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    _scanner.dispose();
    _downloads.dispose();
    _ytDlp.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _scanning = true;
      _status = null;
      _errorLog = null;
      _items = [];
      _selected.clear();
      _qualitySelection.clear();
    });
    try {
      final items = await _scanner.scan(
        _urlController.text,
        cookieBrowser: _facebookCookieBrowser,
        onStatus: (message) {
          if (mounted) setState(() => _status = message);
        },
      );
      if (!mounted) return;
      setState(() {
        _items = items;
        _selected.addAll(items.map((item) => item.url));
        for (final item in items) {
          if (item.qualityOptions.isNotEmpty)
            _qualitySelection[item.url] =
                item.qualityOptions.first.formatSelector;
        }
      });
      _message(items.length == 1
          ? 'Đã tìm thấy 1 tệp media.'
          : 'Đã tìm thấy ${items.length} tệp media.');
    } catch (error) {
      final display = error is MediaExtractorException
          ? error.message
          : error.toString().replaceFirst('Exception: ', '');
      final diagnostic = error is MediaExtractorException
          ? error.diagnostic
          : error.toString();
      _message(display, isError: true, errorLog: diagnostic);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _chooseFolder() async {
    final folder = await _locations.chooseFolder();
    if (folder != null && mounted) setState(() => _folder = folder);
  }

  Future<void> _configureFacebookSession(bool enabled) async {
    if (!enabled) {
      setState(() => _updatingFacebookSession = true);
      try {
        await _browserSessionSettings.saveFacebookBrowser(null);
        if (mounted) setState(() => _facebookCookieBrowser = null);
      } catch (error) {
        if (mounted) _showSettingsError(error);
      } finally {
        if (mounted) setState(() => _updatingFacebookSession = false);
      }
      return;
    }

    final browser = await _chooseFacebookBrowser();
    if (browser == null || !mounted) return;
    setState(() => _updatingFacebookSession = true);
    try {
      await _browserSessionSettings.saveFacebookBrowser(browser);
      if (mounted) setState(() => _facebookCookieBrowser = browser);
    } catch (error) {
      if (mounted) _showSettingsError(error);
    } finally {
      if (mounted) setState(() => _updatingFacebookSession = false);
    }
  }

  Future<String?> _chooseFacebookBrowser() async {
    String? selected;
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Chọn trình duyệt đã đăng nhập Facebook'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'App chỉ yêu cầu yt-dlp đọc cookie từ trình duyệt này khi xử lý link Facebook. Cookie không được lưu vào app.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 10),
                ...BrowserSessionSettings.supportedBrowsers.entries.map(
                  (entry) => RadioListTile<String>(
                    value: entry.key,
                    groupValue: selected,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.value),
                    onChanged: (value) =>
                        setDialogState(() => selected = value),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: selected == null
                  ? null
                  : () => Navigator.pop(dialogContext, selected),
              child: const Text('Bật phiên Facebook'),
            ),
          ],
        ),
      ),
    );
  }

  void _showSettingsError(Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('Không lưu được thiết lập phiên đăng nhập: $error')),
    );
  }

  Future<void> _save() async {
    final folder = _folder;
    final chosen =
        _items.where((item) => _selected.contains(item.url)).toList();
    if (folder == null)
      return _message('Hãy chọn thư mục lưu trước.', isError: true);
    if (chosen.isEmpty)
      return _message('Hãy chọn ít nhất một tệp.', isError: true);
    setState(() {
      _saving = true;
      _downloadProgress = 0;
      _downloadIndeterminate = false;
      _savedFilePath = null;
      _status = 'Đang tải 0/${chosen.length}…';
    });
    var done = 0;
    final failures = <String>[];
    final historyFailures = <String>[];
    final errorLogs = <String>[];
    for (final item in chosen) {
      try {
        final file = await _downloads.download(item, folder,
            formatSelector: _qualitySelection[item.url],
            cookieBrowser: _facebookCookieBrowser, onProgress: (value) {
          if (mounted)
            setState(() {
              _downloadIndeterminate = value == null;
              if (value != null)
                _downloadProgress =
                    ((done + failures.length + value) / chosen.length)
                        .clamp(0, 1);
            });
        });
        done++;
        _savedFilePath = file.path;
        try {
          await _history.add(DownloadRecord(
            filePath: file.path,
            originalUrl: item.url,
            savedAt: DateTime.now(),
            kind: item.kind == MediaKind.video
                ? DownloadRecordKind.video
                : DownloadRecordKind.photo,
            sizeBytes: await file.length(),
            thumbnailUrl: item.thumbnailUrl,
          ));
        } catch (error) {
          historyFailures.add('${item.fileName}: $error');
          errorLogs.add(
              'Tệp đã tải nhưng không ghi được lịch sử:\n${item.fileName}\n$error');
        }
      } catch (error) {
        failures.add('${item.fileName}: $error');
        errorLogs.add(error is MediaExtractorException
            ? error.diagnostic
            : '${item.url}\n$error');
      }
      if (mounted)
        setState(() {
          _downloadProgress =
              ((failures.length + done) / chosen.length).clamp(0, 1);
          _downloadIndeterminate = false;
          _status = 'Đang tải ${failures.length + done}/${chosen.length}…';
        });
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (failures.isEmpty && historyFailures.isEmpty) {
      _message('Đã lưu $done tệp vào thư mục đã chọn.');
    } else {
      final summary = failures.isNotEmpty
          ? 'Đã tải $done/${chosen.length} tệp. ${failures.first}'
          : 'Đã tải $done tệp nhưng có ${historyFailures.length} mục chưa ghi vào lịch sử.';
      _message(summary, isError: true, errorLog: errorLogs.join('\n\n---\n\n'));
    }
  }

  Future<void> _revealSavedFile() async {
    final path = _savedFilePath;
    if (path == null) return;
    try {
      await _history.revealFile(path);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(error.toString().replaceFirst('Exception: ', ''))));
    }
  }

  void _message(String value, {bool isError = false, String? errorLog}) {
    if (!mounted) return;
    setState(() {
      _status = value;
      _error = isError;
      _errorLog = isError ? (errorLog ?? value) : null;
    });
  }

  Future<void> _openHistory() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => HistoryPage(
        service: _history,
        onRedownload: _redownloadRecord,
      ),
    ));
  }

  Future<void> _redownloadRecord(DownloadRecord record) async {
    Navigator.of(context).pop();
    if (!mounted) return;
    _urlController.text = record.originalUrl;
    await _scan();
    if (!mounted || _items.isEmpty) return;
    await _save();
  }

  Future<void> _copyErrorLog() async {
    final log = _errorLog;
    if (log == null || log.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: log));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã sao chép log lỗi.')));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: Stack(children: [
        const Positioned.fill(
            child: CustomPaint(painter: _InkLandscapePainter())),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(26, 30, 26, 46),
                children: [
                  Row(children: [
                    Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                            color: const Color(0xFFEAE2D2),
                            border: Border.all(color: const Color(0xFFB8AA91)),
                            borderRadius: BorderRadius.circular(18)),
                        child: const _InkSeal()),
                    const SizedBox(width: 15),
                    const Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('Media Saver',
                              style: TextStyle(
                                  fontFamily: 'Georgia',
                                  fontSize: 27,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF26312C))),
                          SizedBox(height: 4),
                          Text('Lưu lại những khoảnh khắc đẹp',
                              style: TextStyle(
                                  color: Color(0xFF6B7169), letterSpacing: .2))
                        ])),
                    Tooltip(
                        message: 'Lịch sử đã lưu',
                        child: IconButton(
                            onPressed: _openHistory,
                            icon: const _SealStamp(label: '墨'))),
                  ]),
                  const SizedBox(height: 26),
                  _Card(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        const _SectionTitle(kicker: '01', title: 'Đường dẫn'),
                        const SizedBox(height: 14),
                        TextField(
                            controller: _urlController,
                            keyboardType: TextInputType.url,
                            onSubmitted: (_) => _scan(),
                            decoration: const InputDecoration(
                                hintText:
                                    'Dán liên kết video, ảnh hoặc trang web',
                                prefixIcon: Icon(Icons.link_rounded),
                                contentPadding:
                                    EdgeInsets.symmetric(vertical: 17))),
                        if (Platform.isMacOS) ...[
                          const SizedBox(height: 4),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            value: _facebookCookieBrowser != null,
                            onChanged:
                                _updatingFacebookSession || _scanning || _saving
                                    ? null
                                    : _configureFacebookSession,
                            secondary: const Icon(Icons.lock_open_rounded,
                                color: Color(0xFF536456)),
                            title: const Text('Dùng phiên đăng nhập Facebook',
                                style: TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              _facebookCookieBrowser == null
                                  ? 'Tắt mặc định · Chỉ bật nếu Reel yêu cầu đăng nhập'
                                  : 'Đang dùng ${BrowserSessionSettings.supportedBrowsers[_facebookCookieBrowser]} · Cookie không được lưu trong app',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                                onPressed: _scanning || _saving ? null : _scan,
                                icon: _scanning
                                    ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: _TaijiSpinner())
                                    : const Icon(Icons.search_rounded),
                                label:
                                    Text(_scanning ? 'Đang tìm…' : 'Tìm media'),
                                style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 22, vertical: 14),
                                    backgroundColor: const Color(0xFF34423A),
                                    foregroundColor: const Color(0xFFF7F3E9)))),
                      ])),
                  if (_items.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Row(children: [
                      const Expanded(
                          child: _SectionTitle(
                              kicker: '02', title: 'Media tìm thấy')),
                      TextButton(
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                    if (_selected.length == _items.length) {
                                      _selected.clear();
                                    } else {
                                      _selected.addAll(
                                          _items.map((item) => item.url));
                                    }
                                  }),
                          child: Text(_selected.length == _items.length
                              ? 'Bỏ chọn'
                              : 'Chọn tất cả'))
                    ]),
                    const SizedBox(height: 8),
                    if (_items.any((item) => item.kind == MediaKind.video)) ...[
                      const _MediaGroupHeading(
                          icon: Icons.movie_outlined, label: 'VIDEO'),
                      ..._items
                          .where((item) => item.kind == MediaKind.video)
                          .map((item) => _MediaTile(
                                item: item,
                                selected: _selected.contains(item.url),
                                selectedFormat: _qualitySelection[item.url],
                                onQualityChanged: (value) => setState(
                                    () => _qualitySelection[item.url] = value),
                                onChanged: (value) => setState(() {
                                  if (value) {
                                    _selected.add(item.url);
                                  } else {
                                    _selected.remove(item.url);
                                  }
                                }),
                              )),
                    ],
                    if (_items.any((item) => item.kind == MediaKind.photo)) ...[
                      const _MediaGroupHeading(
                          icon: Icons.photo_outlined, label: 'ẢNH'),
                      ..._items
                          .where((item) => item.kind == MediaKind.photo)
                          .map((item) => _MediaTile(
                                item: item,
                                selected: _selected.contains(item.url),
                                selectedFormat: _qualitySelection[item.url],
                                onQualityChanged: (value) => setState(
                                    () => _qualitySelection[item.url] = value),
                                onChanged: (value) => setState(() {
                                  if (value) {
                                    _selected.add(item.url);
                                  } else {
                                    _selected.remove(item.url);
                                  }
                                }),
                              )),
                    ],
                  ],
                  const SizedBox(height: 22),
                  _Card(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        const _SectionTitle(kicker: '03', title: 'Nơi lưu'),
                        const SizedBox(height: 12),
                        Row(children: [
                          Icon(Icons.folder_outlined, color: colors.primary),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Text(
                                  _folder ?? 'Đang tìm thư mục mặc định…',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      const TextStyle(color: Colors.black87))),
                          const SizedBox(width: 8),
                          OutlinedButton(
                              onPressed: _saving ? null : _chooseFolder,
                              child: const Text('Chọn'))
                        ]),
                        if (_items.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          if (_saving) ...[
                            const SizedBox(height: 12),
                            ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                    value: _downloadIndeterminate
                                        ? null
                                        : _downloadProgress,
                                    minHeight: 9,
                                    backgroundColor: const Color(0xFFDCD7C9),
                                    color: const Color(0xFF536456))),
                            const SizedBox(height: 5),
                            Align(
                                alignment: Alignment.centerRight,
                                child: Text(
                                    _downloadIndeterminate
                                        ? 'Đang tải · chưa nhận được dung lượng từ máy chủ'
                                        : '${(_downloadProgress * 100).round()}%',
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF536456)))),
                          ],
                          if (!_saving && _savedFilePath != null) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                    onPressed: _revealSavedFile,
                                    icon: const Icon(
                                        Icons.drive_file_move_outline),
                                    label: const Text('Hiện file vừa lưu'))),
                          ],
                          SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                  onPressed: _saving ? null : _save,
                                  icon: _saving
                                      ? const SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: _TaijiSpinner())
                                      : const Icon(Icons.download_rounded),
                                  label: Text(_saving
                                      ? (_status ?? 'Đang tải…')
                                      : 'Lưu ${_selected.length} tệp'),
                                  style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 15),
                                      backgroundColor: const Color(0xFF34423A),
                                      foregroundColor:
                                          const Color(0xFFF7F3E9)))),
                        ],
                      ])),
                  if (_status != null) ...[
                    const SizedBox(height: 14),
                    Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            color: _error
                                ? const Color(0xFFF6E5DD)
                                : const Color(0xFFE5EBDD),
                            border: Border.all(
                                color: _error
                                    ? const Color(0xFFD19A84)
                                    : const Color(0xFFB4C1AA)),
                            borderRadius: BorderRadius.circular(12)),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                  _error
                                      ? Icons.info_outline
                                      : Icons.check_circle_outline,
                                  size: 20,
                                  color: _error
                                      ? const Color(0xFF8C382F)
                                      : const Color(0xFF435841)),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: SelectableText(_status!,
                                      style: TextStyle(
                                          color: _error
                                              ? const Color(0xFF612D25)
                                              : const Color(0xFF364734)))),
                              if (_error)
                                IconButton(
                                    tooltip: 'Sao chép log lỗi',
                                    onPressed: _copyErrorLog,
                                    icon: const Icon(Icons.copy_all_outlined,
                                        color: Color(0xFF8C382F)))
                            ])),
                  ],
                  const SizedBox(height: 20),
                  const Text('Video · Ảnh · YouTube trên macOS',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Color(0xFF71766F),
                          fontSize: 12,
                          letterSpacing: 1.1)),
                  const SizedBox(height: 8),
                  const Text('Tác giả · Nguyen Ngo Luan',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF85877E), fontSize: 11)),
                ],
              ),
            ),
          ),
        ),
        if (_scanning || _saving) const Positioned.fill(child: _LoadingVeil()),
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: const Color(0xFFF8F5ED).withValues(alpha: .94),
          border: Border.all(color: const Color(0xFFD7CFBE)),
          borderRadius: BorderRadius.circular(13),
          boxShadow: [
            BoxShadow(
                color: const Color(0xFF29291F).withValues(alpha: .045),
                blurRadius: 15,
                offset: const Offset(0, 5))
          ]),
      child: child);
}

class _MediaTile extends StatelessWidget {
  const _MediaTile(
      {required this.item,
      required this.selected,
      required this.onChanged,
      this.selectedFormat,
      required this.onQualityChanged});
  final MediaItem item;
  final bool selected;
  final ValueChanged<bool> onChanged;
  final String? selectedFormat;
  final ValueChanged<String> onQualityChanged;
  @override
  Widget build(BuildContext context) {
    final accent = item.kind == MediaKind.video
        ? const Color(0xFF596E62)
        : const Color(0xFFA36D4D);
    final selected = selectedFormat ??
        (item.qualityOptions.isEmpty
            ? null
            : item.qualityOptions.first.formatSelector);
    final thumbWidth = item.kind == MediaKind.photo ? 78.0 : 126.0;
    final thumbHeight = 76.0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: this.selected
              ? accent.withValues(alpha: .075)
              : const Color(0xFFF9F6EF).withValues(alpha: .97),
          border: Border(
            left: BorderSide(color: accent.withValues(alpha: .72), width: 3),
            top: const BorderSide(color: Color(0xFFD8D0C0)),
            right: const BorderSide(color: Color(0xFFD8D0C0)),
            bottom: const BorderSide(color: Color(0xFFD8D0C0)),
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF29291F).withValues(alpha: .035),
              blurRadius: 9,
              offset: const Offset(0, 3),
            ),
          ]),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Checkbox(
            value: this.selected,
            onChanged: (value) => onChanged(value ?? false),
            activeColor: const Color(0xFF34423A),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 4),
        _Thumbnail(item: item, width: thumbWidth, height: thumbHeight),
        const SizedBox(width: 13),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item.title ?? item.fileName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontWeight: FontWeight.w600, color: Color(0xFF28312B))),
          const SizedBox(height: 4),
          Text(
              item.sourceLabel ??
                  (item.kind == MediaKind.video ? 'Video' : 'Ảnh'),
              style: const TextStyle(fontSize: 12, color: Color(0xFF73776F))),
          if (item.qualityOptions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(children: [
              const Icon(Icons.tune_rounded,
                  size: 15, color: Color(0xFF617060)),
              const SizedBox(width: 5),
              const Text('Chất lượng',
                  style: TextStyle(fontSize: 11, color: Color(0xFF626A60)))
            ]),
            DropdownButton<String>(
                isExpanded: true,
                isDense: true,
                value: item.qualityOptions
                        .any((option) => option.formatSelector == selected)
                    ? selected
                    : item.qualityOptions.first.formatSelector,
                underline: const SizedBox.shrink(),
                style: const TextStyle(fontSize: 12, color: Color(0xFF28312B)),
                items: item.qualityOptions
                    .map((option) => DropdownMenuItem(
                        value: option.formatSelector,
                        child: Text(option.label,
                            overflow: TextOverflow.ellipsis)))
                    .toList(),
                onChanged: (value) {
                  if (value != null) onQualityChanged(value);
                }),
            const Text('Dung lượng ước tính · chất lượng cao cần FFmpeg',
                style: TextStyle(fontSize: 10, color: Color(0xFF85877E))),
          ],
        ])),
      ]),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail(
      {required this.item, required this.width, required this.height});
  final MediaItem item;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final source =
        item.thumbnailUrl ?? (item.kind == MediaKind.photo ? item.url : null);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
          width: width,
          height: height,
          child: Stack(fit: StackFit.expand, children: [
            if (source != null)
              Image.network(source,
                  fit: BoxFit.cover,
                  cacheWidth: (width * 2).round(),
                  cacheHeight: (height * 2).round(),
                  errorBuilder: (_, __, ___) => const _ThumbnailFallback())
            else
              const _ThumbnailFallback(),
            if (item.kind == MediaKind.video)
              const Center(
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: Color(0xB8212925), shape: BoxShape.circle),
                      child: Padding(
                          padding: EdgeInsets.all(7),
                          child: Icon(Icons.play_arrow_rounded,
                              color: Color(0xFFF8F5ED), size: 19)))),
          ])),
    );
  }
}

class _ThumbnailFallback extends StatelessWidget {
  const _ThumbnailFallback();
  @override
  Widget build(BuildContext context) => const ColoredBox(
      color: Color(0xFFE5E0D5),
      child: Center(
          child: Icon(Icons.landscape_outlined,
              color: Color(0xFF879083), size: 28)));
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.kicker, required this.title});
  final String kicker;
  final String title;
  @override
  Widget build(BuildContext context) => Row(children: [
        Text(kicker,
            style: const TextStyle(
                fontFamily: 'Georgia', fontSize: 12, color: Color(0xFFAA4E3A))),
        const SizedBox(width: 9),
        Text(title,
            style: const TextStyle(
                fontFamily: 'Georgia',
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: Color(0xFF29332D)))
      ]);
}

class _MediaGroupHeading extends StatelessWidget {
  const _MediaGroupHeading({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 9),
        child: Row(children: [
          Icon(icon, size: 17, color: const Color(0xFF536456)),
          const SizedBox(width: 8),
          Text(label,
              style: const TextStyle(
                  fontSize: 12,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF536456))),
          const SizedBox(width: 10),
          const Expanded(child: Divider(color: Color(0xFFCEC9BA)))
        ]),
      );
}

class _TaijiSpinner extends StatefulWidget {
  const _TaijiSpinner();
  @override
  State<_TaijiSpinner> createState() => _TaijiSpinnerState();
}

class _TaijiSpinnerState extends State<_TaijiSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(seconds: 2))
        ..repeat();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _controller,
      builder: (_, child) =>
          Transform.rotate(angle: _controller.value * 6.28318, child: child),
      child: const CustomPaint(size: Size(32, 32), painter: _TaijiPainter()));
}

class _TaijiPainter extends CustomPainter {
  const _TaijiPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final unit = size.shortestSide / 32;
    final ringColor = const Color(0xFF536456).withValues(alpha: .80);
    final ringPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8 * unit;
    canvas.drawCircle(center, size.shortestSide * .475, ringPaint);

    // Eight compact trigrams sit on the outer ring, in the same muted ink tone.
    const patterns = [7, 6, 5, 4, 0, 1, 2, 3];
    final trigramPaint = Paint()
      ..color = ringColor
      ..strokeWidth = 1.05 * unit
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < patterns.length; i++) {
      final angle = -1.5708 + i * 3.1415926 / 4;
      final radius = size.shortestSide * .385;
      canvas.save();
      canvas.translate(center.dx + radius * math.cos(angle),
          center.dy + radius * math.sin(angle));
      canvas.rotate(angle + 1.5708);
      for (var line = 0; line < 3; line++) {
        final y = (line - 1) * 2.1 * unit;
        final yang = patterns[i] & (1 << (2 - line)) != 0;
        if (yang) {
          canvas.drawLine(
              Offset(-2.8 * unit, y), Offset(2.8 * unit, y), trigramPaint);
        } else {
          canvas.drawLine(
              Offset(-2.8 * unit, y), Offset(-.65 * unit, y), trigramPaint);
          canvas.drawLine(
              Offset(.65 * unit, y), Offset(2.8 * unit, y), trigramPaint);
        }
      }
      canvas.restore();
    }

    final radius = size.shortestSide * .295;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(center, radius,
        Paint()..color = const Color(0xFFE7E1D2).withValues(alpha: .97));
    final dark = Paint()
      ..color = const Color(0xFF536456).withValues(alpha: .97);
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..arcTo(rect, -1.5708, 3.1416, false)
      ..quadraticBezierTo(center.dx - radius * .5, center.dy + radius * .5,
          center.dx, center.dy)
      ..quadraticBezierTo(center.dx + radius * .5, center.dy - radius * .5,
          center.dx, center.dy - radius)
      ..close();
    canvas.drawPath(path, dark);
    final dotRadius = radius * .13;
    canvas.drawCircle(Offset(center.dx, center.dy - radius * .5), dotRadius,
        Paint()..color = const Color(0xFFE7E1D2));
    canvas.drawCircle(Offset(center.dx, center.dy + radius * .5), dotRadius,
        Paint()..color = const Color(0xFF536456));
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = ringColor.withValues(alpha: .35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7 * unit);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LoadingVeil extends StatelessWidget {
  const _LoadingVeil();
  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: ColoredBox(
          color: const Color(0xFFF0ECE2).withValues(alpha: .22),
          child: Center(
              child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                      color: const Color(0xFFF8F5ED).withValues(alpha: .72),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                          color:
                              const Color(0xFFCEC5B3).withValues(alpha: .65))),
                  child: const SizedBox(
                      width: 52, height: 52, child: _TaijiSpinner())))));
}

class _InkSeal extends StatelessWidget {
  const _InkSeal();
  @override
  Widget build(BuildContext context) => const Center(
      child: Icon(Icons.landscape_rounded, color: Color(0xFF34423A), size: 32));
}

class _SealStamp extends StatelessWidget {
  const _SealStamp({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: const Color(0xFF9B4637),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: const Color(0xFF79372D), width: 1.5)),
      child: Text(label,
          style: const TextStyle(
              fontFamily: 'serif',
              color: Color(0xFFFFF3DE),
              fontWeight: FontWeight.bold,
              fontSize: 18)));
}

class _InkLandscapePainter extends CustomPainter {
  const _InkLandscapePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sky = Paint()..color = const Color(0xFFF0ECE2);
    canvas.drawRect(Offset.zero & size, sky);
    final mist = Paint()
      ..color = const Color(0xFFDDE0D6).withValues(alpha: .38)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(size.width * .78, size.height * .21),
            width: size.width * .55,
            height: 86),
        mist);
    final far = Paint()
      ..color = const Color(0xFF879187).withValues(alpha: .13)
      ..style = PaintingStyle.fill;
    final farMountain = Path()
      ..moveTo(0, size.height * .44)
      ..quadraticBezierTo(size.width * .1, size.height * .35, size.width * .19,
          size.height * .40)
      ..quadraticBezierTo(size.width * .32, size.height * .27, size.width * .45,
          size.height * .40)
      ..quadraticBezierTo(size.width * .61, size.height * .28, size.width * .78,
          size.height * .40)
      ..quadraticBezierTo(
          size.width * .91, size.height * .34, size.width, size.height * .42)
      ..lineTo(size.width, size.height * .58)
      ..lineTo(0, size.height * .58)
      ..close();
    canvas.drawPath(farMountain, far);
    final near = Paint()
      ..color = const Color(0xFF4E5E53).withValues(alpha: .12)
      ..style = PaintingStyle.fill;
    final nearMountain = Path()
      ..moveTo(0, size.height * .55)
      ..quadraticBezierTo(size.width * .12, size.height * .46, size.width * .29,
          size.height * .54)
      ..quadraticBezierTo(size.width * .42, size.height * .40, size.width * .58,
          size.height * .53)
      ..quadraticBezierTo(
          size.width * .75, size.height * .42, size.width, size.height * .52)
      ..lineTo(size.width, size.height * .67)
      ..lineTo(0, size.height * .67)
      ..close();
    canvas.drawPath(nearMountain, near);
    final river = Paint()
      ..color = const Color(0xFF83968B).withValues(alpha: .18)
      ..style = PaintingStyle.fill;
    final water = Path()
      ..moveTo(0, size.height * .70)
      ..quadraticBezierTo(size.width * .28, size.height * .61, size.width * .50,
          size.height * .72)
      ..quadraticBezierTo(
          size.width * .76, size.height * .83, size.width, size.height * .69)
      ..lineTo(size.width, size.height * .84)
      ..quadraticBezierTo(size.width * .72, size.height * .96, size.width * .47,
          size.height * .83)
      ..quadraticBezierTo(
          size.width * .22, size.height * .72, 0, size.height * .86)
      ..close();
    canvas.drawPath(water, river);
    final bambooPaint = Paint()
      ..color = const Color(0xFF405347).withValues(alpha: .24)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final x in [
      size.width * .055,
      size.width * .095,
      size.width * .91,
      size.width * .955
    ]) {
      final lean = x < size.width / 2 ? 1.0 : -1.0;
      final stalk = Path()
        ..moveTo(x, size.height * .03)
        ..quadraticBezierTo(
            x + lean * 8, size.height * .24, x + lean * 3, size.height * .53);
      canvas.drawPath(stalk, bambooPaint);
      for (var i = 0; i < 4; i++) {
        final y = size.height * (.12 + i * .085);
        canvas.drawLine(
            Offset(x, y), Offset(x + lean * 11, y - 9), bambooPaint);
        canvas.drawLine(
            Offset(x, y + 8), Offset(x - lean * 10, y + 2), bambooPaint);
        canvas.drawLine(Offset(x, size.height * (.08 + i * .105)),
            Offset(x, size.height * (.11 + i * .105)), bambooPaint);
      }
    }
    final haze = Paint()
      ..color = const Color(0xFFF5F1E8).withValues(alpha: .62)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 17);
    canvas.drawRect(
        Rect.fromLTWH(0, size.height * .48, size.width, size.height * .07),
        haze);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
