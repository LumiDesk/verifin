import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:verifin/data/app_database.dart';

/// 旧版 APK 降级安装时，sqflite 默认不会报错，而是把 `user_version` 改低后
/// 继续在更高版本 schema 上读写。这里守住两条不变量：
/// 1. 降级打开直接失败；
/// 2. 失败后数据库文件仍在、版本没有被改写。
void main() {
  setUpAll(sqfliteFfiInit);

  test('降级打开被拒绝且不修改 user_version', () async {
    final tempDir = await Directory.systemTemp.createTemp('verifin_downgrade');
    final path = '${tempDir.path}/downgrade.db';
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final app = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    await app.close();

    await expectLater(
      databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion - 1,
          onDowngrade: AppDatabase.rejectDowngrade,
        ),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('请安装最新版本'),
        ),
      ),
    );

    final raw = await databaseFactoryFfi.openDatabase(path);
    addTearDown(raw.close);
    final version = (await raw.rawQuery(
      'PRAGMA user_version',
    )).single.values.single;
    expect(version, AppDatabase.schemaVersion);
    final tables = await raw.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='entries'",
    );
    expect(tables, isNotEmpty, reason: '拒绝降级不能删除或重建数据库');
  });
}
