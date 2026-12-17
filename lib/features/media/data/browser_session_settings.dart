import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Stores only the user's browser choice. Browser cookies remain in the browser.
class BrowserSessionSettings {
  static const supportedBrowsers = <String, String>{
    'safari': 'Safari',
    'chrome': 'Google Chrome',
    'firefox': 'Firefox',
    'edge': 'Microsoft Edge',
    'brave': 'Brave',
  };

  Future<File> _settingsFile() async {
    final support = await getApplicationSupportDirectory();
    final folder =
        Directory('${support.path}${Platform.pathSeparator}media_saver');
    if (!await folder.exists()) await folder.create(recursive: true);
    return File('${folder.path}${Platform.pathSeparator}browser_session.json');
  }

  Future<String?> loadFacebookBrowser() async {
    try {
      final file = await _settingsFile();
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      final browser = json is Map ? json['facebookBrowser'] : null;
      return browser is String && supportedBrowsers.containsKey(browser)
          ? browser
          : null;
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  Future<void> saveFacebookBrowser(String? browser) async {
    if (browser != null && !supportedBrowsers.containsKey(browser)) {
      throw ArgumentError.value(browser, 'browser', 'Unsupported browser');
    }
    final file = await _settingsFile();
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert({'facebookBrowser': browser}),
      flush: true,
    );
  }
}
