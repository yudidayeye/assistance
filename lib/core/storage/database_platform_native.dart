import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void initializeDatabaseFactory() {
  if (Platform.isWindows || Platform.isLinux) {
    try {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    } catch (error) {
      debugPrint('SQLite FFI initialization failed: $error');
      rethrow;
    }
  }
}

Future<String> resolveDatabasePath() async {
  if (Platform.isWindows || Platform.isLinux) {
    final supportDir = await getApplicationSupportDirectory();
    final appDir = p.join(supportDir.path, 'my_assistant');
    await Directory(appDir).create(recursive: true);
    return p.join(appDir, 'toolbox.db');
  }
  return p.join(await getDatabasesPath(), 'toolbox.db');
}
