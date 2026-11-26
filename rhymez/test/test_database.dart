/// A database of its own for a test.
///
/// The test files run at the same time, and one in-memory database is shared
/// by all of them, so their tables land on top of each other. Every test
/// opens its own file instead, and takes it away when it is done.
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

export 'package:sqflite_common_ffi/sqflite_ffi.dart' show Database;

final _random = Random();

/// Opens a database that no other test can see.
Future<Database> openTestDatabase() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  final path = p.join(
    Directory.systemTemp.path,
    'rhymez-test-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}.db',
  );
  final db = await openDatabase(path);
  addTearDown(() async {
    await db.close();
    try {
      await File(path).delete();
    } catch (_) {
      // A file that will not go stays in the temporary folder.
    }
  });
  return db;
}
