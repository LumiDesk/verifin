import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/data/app_database.dart';
import 'package:verifin/data/ledger_repository.dart';

/// Issue 134：一条超过 Android CursorWindow 2MB 单行上限的备注不能让冷启动读取
/// 失败。ffi 没有窗口语义，这里验证分块读取能完整还原内容、且不会把辅助列
/// （`*__length`）泄漏进行快照。
void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase database;
  late SqliteLedgerRepository repository;

  setUp(() async {
    database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    repository = SqliteLedgerRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('交易超长备注分块读取后完整还原', () async {
    final hugeNote = '长' * 1000000; // 约 3MB UTF-8，超过 2MB 窗口上限
    await repository.saveEntries(<LedgerEntry>[
      LedgerEntry(
        id: 'e1',
        bookId: defaultLedgerBookId,
        type: EntryType.expense,
        amount: 1234,
        categoryId: 'cat',
        accountId: 'acc',
        note: hugeNote,
        occurredAt: DateTime(2026, 1, 1, 12),
      ),
    ]);

    final loaded = await repository.loadEntries();
    expect(loaded, hasLength(1));
    expect(loaded.single.note, hugeNote);
    expect(loaded.single.amount, 1234);
  });

  test('账户超长备注分块读取后完整还原', () async {
    final hugeNote = '账' * 1000000;
    await repository.saveAccounts(<Account>[
      Account(
        id: 'acc',
        bookId: defaultLedgerBookId,
        name: '现金',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 0,
        iconCode: 'asset:payment_006',
        note: hugeNote,
        includeInAssets: true,
        hidden: false,
      ),
    ]);

    final loaded = await repository.loadAccounts();
    expect(loaded, hasLength(1));
    expect(loaded.single.note, hugeNote);
  });
}
