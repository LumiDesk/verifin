import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart' show getDatabasesPath;
import 'package:verifin/app/models.dart';
import 'package:verifin/data/app_database.dart';
import 'package:verifin/data/ledger_repository.dart';

/// 设备侧 SQLite 冒烟：附件表写入在 Android 7–9 的系统 SQLite（3.9–3.22）上
/// 必须可用——旧实现使用 `INSERT ... ON CONFLICT DO UPDATE`（SQLite 3.24+），
/// minSdk 24 的旧机会直接 syntax error，导致含图片附件的保存/恢复全部失败。
///
/// 运行（需要 API 24–28 设备/模拟器）：
/// ```
/// flutter test integration_test/attachment_sqlite_test.dart -d <device-id> --flavor diagnostic
/// ```
/// API 29+ 的系统 SQLite 已支持 UPSERT，跑本用例只能防回归、不能证明旧机兼容。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('附件表保存/回读/整账本重建在设备系统 SQLite 上可用', (tester) async {
    final dir = await getDatabasesPath();
    final path = '$dir/verifin_attachment_device_test.db';
    final file = File(path);
    if (file.existsSync()) {
      file.deleteSync();
    }
    final app = await AppDatabase.open(path: path);
    var appClosed = false;
    final repository = SqliteLedgerRepository(app);
    try {
      final book = LedgerBook(
        id: defaultLedgerBookId,
        name: '设备冒烟',
        createdAt: DateTime(2026),
        isDefault: true,
      );
      final account = Account(
        id: 'cash',
        bookId: book.id,
        name: '现金',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 0,
        iconCode: 'wallet',
        note: '',
        includeInAssets: true,
        hidden: false,
      );
      final entry = LedgerEntry(
        id: 'e1',
        bookId: book.id,
        type: EntryType.expense,
        amount: 1000,
        baseAmount: 1000,
        accountAmount: 1000,
        categoryId: '',
        accountId: account.id,
        note: '附件冒烟',
        occurredAt: DateTime(2026, 5, 1),
      );
      const attachment = Attachment(
        id: 'att1',
        entryId: 'e1',
        mimeType: 'image/jpeg',
        byteSize: 3,
      );

      // 新插入 + 同 id 再保存（UPDATE 分支）都必须成功。
      await repository.saveEntryAggregate(
        entries: <LedgerEntry>[entry],
        attachments: const <Attachment>[attachment],
      );
      await repository.saveEntryAggregate(
        entries: <LedgerEntry>[entry],
        attachments: const <Attachment>[attachment],
      );
      expect((await repository.loadAttachments()).single.id, 'att1');
      expect((await repository.loadEntries()).single.id, 'e1');

      // 整账本重建（导入/恢复路径）同样走附件表 UPDATE-then-INSERT。
      await repository.replaceAllLedgerData(
        LedgerDataSnapshot(
          books: <LedgerBook>[book],
          accounts: <Account>[account],
          accountGroups: const <AccountGroup>[],
          categories: const <Category>[],
          tags: const <Tag>[],
          attachments: const <Attachment>[attachment],
          entries: <LedgerEntry>[entry],
          recurringRules: const <RecurringRule>[],
          monthlyBudgets: const <String, int>{},
          categoryBudgets: const <String, int>{},
          dailyBudgets: const <String, int>{},
        ),
      );
      expect((await repository.loadAttachments()).single.entryId, 'e1');

      // 追加一批交易后重新打开，验证冷启动读路径在旧设备上不报错。
      final many = <LedgerEntry>[
        for (var i = 0; i < 300; i++)
          LedgerEntry(
            id: 'bulk$i',
            bookId: book.id,
            type: EntryType.expense,
            amount: 100 + i,
            baseAmount: 100 + i,
            accountAmount: 100 + i,
            categoryId: '',
            accountId: account.id,
            note: 'bulk $i',
            occurredAt: DateTime(2026, 1, 1 + i % 28),
          ),
      ];
      await repository.saveEntryAggregate(
        entries: <LedgerEntry>[entry, ...many],
        attachments: const <Attachment>[attachment],
      );
      await app.close();
      appClosed = true;
      final reopened = await AppDatabase.open(path: path);
      final reloaded = SqliteLedgerRepository(reopened);
      expect((await reloaded.loadEntries()).length, 301);
      expect((await reloaded.loadAttachments()).single.id, 'att1');
      await reopened.close();
    } finally {
      if (!appClosed) {
        await app.close();
      }
      if (file.existsSync()) {
        file.deleteSync();
      }
    }
  });
}
