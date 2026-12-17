import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Saves app data as one JSON file in the app's private documents folder.
/// Writes go to a temp file first and are then renamed, so a crash mid-write
/// can't corrupt the saved data.
class Store {
  final File file;
  Store(this.file);

  static Future<Store> open() async {
    final dir = await getApplicationDocumentsDirectory();
    return Store(File('${dir.path}/vaani_data.json'));
  }

  Future<Map<String, dynamic>?> read() async {
    try {
      if (!await file.exists()) return null;
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return null; // unreadable file → start fresh rather than crash
    }
  }

  Future<void> write(Map<String, dynamic> data) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(file.path);
  }

  Future<void> clear() async {
    if (await file.exists()) await file.delete();
  }
}
