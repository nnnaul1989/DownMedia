import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

class SaveLocationService {
  Future<String?> chooseFolder() => FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Chọn thư mục lưu media',
      );

  Future<String?> suggestedFolder() async {
    if (Platform.isAndroid || Platform.isIOS) {
      return (await getApplicationDocumentsDirectory()).path;
    }
    final downloads = await getDownloadsDirectory();
    final fallback = await getApplicationDocumentsDirectory();
    return (downloads ?? fallback).path;
  }
}
