import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/veri_fin_controller.dart';
import 'package:verifin/app/widgets/widget_instance_config.dart';
import 'package:verifin/app/widgets/widget_projection.dart';
import 'package:verifin/app/widgets/widget_service.dart';

import 'support/test_harness.dart';

/// 投影刷新的三道闸门：同一版本不重复算、没有实例不写不刷、内容没变不重复写。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  useTestDatabases();

  const app = MethodChannel('verifin/app');
  final calls = <String>[];
  final saved = <String, String>{};

  Completer<void>? firstSaveStarted;
  Completer<void>? releaseFirstSave;
  var saveCalls = 0;

  void mockChannels(Map<String, int> counts) {
    calls.clear();
    saved.clear();
    firstSaveStarted = null;
    releaseFirstSave = null;
    saveCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(app, (call) async {
          calls.add('app:${call.method}');
          switch (call.method) {
            case 'widgetInstanceCounts':
              return counts;
            case 'saveWidgetState':
              if (saveCalls++ == 0 && releaseFirstSave != null) {
                firstSaveStarted?.complete();
                await releaseFirstSave!.future;
              }
              final args = call.arguments as Map;
              saved[widgetSnapshotsKey] = args['snapshots'] as String;
              saved[widgetBooksKey] = args['books'] as String;
              saved[widgetLocaleKey] = args['locale'] as String;
              return true;
            case 'updateWidgets':
              return null;
          }
          return null;
        });
  }

  tearDown(() {
    resetWidgetProjectionCache();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(app, null);
  });

  test('桌面上没有实例时，数据变化不产生任何写入或刷新', () async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    registerEntry(controller);
    mockChannels(const <String, int>{});
    resetWidgetProjectionCache();

    markWidgetDataChanged();
    await pushWidgetProjection(controller);

    expect(calls, <String>['app:widgetInstanceCounts']);
    expect(saved, isEmpty);
  });

  test('桌面上没有实例时，强制推送仍准备最新快照供之后新增组件读取', () async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    registerEntry(controller);
    mockChannels(const <String, int>{});
    resetWidgetProjectionCache();

    await pushWidgetProjection(controller, force: true);

    final snapshots =
        jsonDecode(saved[widgetSnapshotsKey]!) as Map<String, dynamic>;
    final book = snapshots[controller.activeBook.id] as Map<String, dynamic>;
    expect(
      ((book['quick_entry'] as Map<String, dynamic>)['today']
          as Map<String, dynamic>)['amount'],
      '20',
    );
    expect(
      calls.any((call) => call == 'app:updateWidgets'),
      isFalse,
      reason: '没有实例时只写共享快照，不向 Provider 发刷新',
    );
  });

  test('有实例时写入快照与账本，并触发一次原生全量刷新', () async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    registerEntry(controller);
    mockChannels(const <String, int>{'quick_entry': 1});
    resetWidgetProjectionCache();

    await pushWidgetProjection(controller, force: true);

    expect(
      saved.keys,
      containsAll(<String>[
        widgetSnapshotsKey,
        widgetBooksKey,
        widgetLocaleKey,
      ]),
    );
    expect(calls, contains('app:updateWidgets'));
    expect(
      calls.where((call) => call.contains('QuickEntryWidgetProvider')),
      isEmpty,
      reason: 'Provider 类名只由原生决定，Dart 不再逐个点名刷新',
    );

    final snapshots =
        jsonDecode(saved[widgetSnapshotsKey]!) as Map<String, dynamic>;
    expect(snapshots['version'], widgetSnapshotVersion);
    final book = controller.activeBook;
    final bookSnapshot = snapshots[book.id] as Map<String, dynamic>;
    expect(bookSnapshot['date'], isNotNull);
    expect(
      ((bookSnapshot['quick_entry'] as Map<String, dynamic>)['today']
          as Map<String, dynamic>)['amount'],
      '20',
    );
    expect(
      ((bookSnapshot['budget'] as Map<String, dynamic>)['remaining']
              as Map<String, dynamic>)
          .containsKey('usage'),
      isFalse,
      reason: '没有预算时不该给出使用率',
    );
    final trend = bookSnapshot['trend'] as Map<String, dynamic>;
    expect(
      trend.keys,
      containsAll(<String>['last7', 'last30', 'last90', 'week', 'month']),
      reason: '趋势快照应同时包含近期范围与自然周/月变体',
    );
    expect(
      (trend['week'] as Map<String, dynamic>)['points'],
      isA<List<dynamic>>(),
    );
  });

  test('内容没变化时第二次推送不再写共享存储', () async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    registerEntry(controller);
    mockChannels(const <String, int>{'quick_entry': 1});
    resetWidgetProjectionCache();

    await pushWidgetProjection(controller, force: true);
    final firstWrites = calls
        .where((call) => call == 'app:saveWidgetState')
        .length;
    expect(firstWrites, 1);

    calls.clear();
    markWidgetDataChanged();
    await pushWidgetProjection(controller);

    expect(calls.where((call) => call == 'app:saveWidgetState'), isEmpty);
    expect(calls.where((call) => call == 'app:updateWidgets'), isEmpty);
  });

  test('同一数据版本再推一次连实例数都不问', () async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    registerEntry(controller);
    mockChannels(const <String, int>{'quick_entry': 1});
    resetWidgetProjectionCache();

    await pushWidgetProjection(controller, force: true);
    calls.clear();
    await pushWidgetProjection(controller);

    expect(calls, isEmpty);
  });

  test('推送期间的新数据不会被旧版本标记为已发布', () async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    registerEntry(controller);
    controller.onWidgetDataChanged = markWidgetDataChanged;
    resetWidgetProjectionCache();
    mockChannels(const <String, int>{'quick_entry': 1});
    firstSaveStarted = Completer<void>();
    releaseFirstSave = Completer<void>();
    saveCalls = 0;

    final firstPush = pushWidgetProjection(controller, force: true);
    await firstSaveStarted!.future;

    controller.addEntry(
      LedgerEntry(
        id: 'entry-2',
        bookId: controller.activeBook.id,
        type: EntryType.expense,
        // 金额是 minor unit：¥30 = 3000 分。
        amount: 3000,
        categoryId: 'dining',
        accountId: '',
        note: '',
        occurredAt: DateTime.now(),
      ),
    );
    final secondPush = pushWidgetProjection(controller);

    releaseFirstSave!.complete();
    await Future.wait(<Future<void>>[firstPush, secondPush]);

    final snapshots =
        jsonDecode(saved[widgetSnapshotsKey]!) as Map<String, dynamic>;
    final book = snapshots[controller.activeBook.id] as Map<String, dynamic>;
    expect(
      ((book['quick_entry'] as Map<String, dynamic>)['today']
          as Map<String, dynamic>)['amount'],
      '50',
      reason: '后一次推送必须发布包含新交易的快照',
    );
  });
}

/// 记一笔支出，让投影有真实数据可对比。
void registerEntry(VeriFinController controller) {
  controller.addEntry(
    LedgerEntry(
      id: 'entry-1',
      bookId: controller.activeBook.id,
      type: EntryType.expense,
      // 金额是 minor unit：¥20 = 2000 分。
      amount: 2000,
      categoryId: 'dining',
      // 全新账本没有播种账户，用「无账户」记一笔只影响统计口径，不影响余额。
      accountId: '',
      note: '',
      occurredAt: DateTime.now(),
    ),
  );
}
