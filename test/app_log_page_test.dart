import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/common_widgets.dart';
import 'package:verifin/app/logging/app_logger.dart';
import 'package:verifin/app/veri_fin_controller.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/local_storage/local_storage.dart';
import 'package:verifin/pages/app_log_page.dart';

import 'support/in_memory_ledger_repository.dart';
import 'support/test_harness.dart';

void main() {
  useTestDatabases();

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => null,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<({AppLogger logger, VeriFinController controller})> pumpLogPage(
    WidgetTester tester,
  ) async {
    final store = LocalKeyValueStore();
    final logger = AppLogger(store);
    logger.error(
      'boom',
      source: 'flutter',
      error: StateError('exploded'),
      stackTrace: StackTrace.fromString(
        '#0      main (package:verifin/main.dart:1:1)',
      ),
    );
    final controller = await createTestController(
      store,
      repository: InMemoryLedgerRepository(),
      logger: logger,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(home: const AppLogPage()),
      ),
    );
    await tester.pumpAndSettle();
    return (logger: logger, controller: controller);
  }

  testWidgets('默认只显示消息，展开后显示堆栈', (tester) async {
    await pumpLogPage(tester);

    expect(find.textContaining('boom: Bad state: exploded'), findsOneWidget);
    expect(find.textContaining('main.dart:1:1'), findsNothing);

    await tester.tap(find.textContaining('boom: Bad state: exploded'));
    await tester.pumpAndSettle();

    expect(find.textContaining('main.dart:1:1'), findsOneWidget);
    expect(find.byType(SelectableText), findsWidgets);
  });

  testWidgets('可以单独复制一条带堆栈的日志', (tester) async {
    await pumpLogPage(tester);

    await tester.tap(find.byTooltip('复制这条'));
    await tester.pump();
    await tester.pump();

    expect(find.text('已复制到剪贴板'), findsOneWidget);
  });

  testWidgets('日志行的圆点与级别同轴，复制按钮贴右', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(414, 800);
    addTearDown(tester.view.reset);
    await pumpLogPage(tester);
    final card = tester.getRect(find.byType(VeriCard).first);
    final dotFinder = find.descendant(
      of: find.byType(VeriCard).first,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
      ),
    );
    final dot = tester.getRect(dotFinder.first);
    final level = tester.getRect(find.text('ERROR').first);
    expect(
      (dot.center.dy - level.center.dy).abs(),
      lessThan(2),
      reason: '圆点应与级别文字同一水平线',
    );

    // 最右侧的动作按钮（无堆栈时是复制，有堆栈时是展开）的按钮框应贴住内容右缘。
    final lastAction = tester.getRect(
      find
          .descendant(
            of: find.byType(VeriCard).first,
            matching: find.byType(IconButton),
          )
          .last,
    );
    // 卡片左右内边距 14，行内左右内边距 4。
    expect(
      card.right - 18 - lastAction.right,
      lessThan(2),
      reason: '行尾动作按钮应贴住卡片右缘，而不是停在时间后面',
    );
  });

  testWidgets('窄屏 360dp 下日志行不溢出', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    await pumpLogPage(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('清空日志走统一的破坏性确认弹窗', (tester) async {
    final context = await pumpLogPage(tester);

    await tester.tap(find.byTooltip('清空日志'));
    await tester.pumpAndSettle();

    expect(find.text('确定要清空全部日志吗？'), findsOneWidget);
    // 共享 helper：取消是文字按钮，破坏性确认是红色 FilledButton。
    expect(find.widgetWithText(TextButton, '取消'), findsOneWidget);
    final confirm = find.widgetWithText(FilledButton, '清除');
    expect(confirm, findsOneWidget);

    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(context.logger.records, isEmpty);
    expect(find.text('暂无日志记录'), findsOneWidget);
  });
}
