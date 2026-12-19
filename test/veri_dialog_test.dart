import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/app_theme.dart';
import 'package:verifin/app/common_widgets.dart';
import 'package:verifin/pages/sheets.dart';

import 'support/test_harness.dart';

void main() {
  useTestDatabases();

  Future<void> pumpHost(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(414, 800),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      zhMaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  testWidgets('确认弹窗渲染自绘壳并按确认返回 true', (tester) async {
    late BuildContext pageContext;
    bool? confirmed;
    await pumpHost(
      tester,
      Builder(
        builder: (context) {
          pageContext = context;
          return TextButton(
            onPressed: () async {
              confirmed = await showVeriConfirmDialog(
                pageContext,
                title: '删除账户',
                message: '删除后无法恢复。',
                confirmLabel: '删除',
                destructive: true,
              );
            },
            child: const Text('打开'),
          );
        },
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.byType(SolidDialog), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(find.text('删除账户'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(confirmed, isTrue);
    expect(find.byType(SolidDialog), findsNothing);
  });

  testWidgets('两个操作等宽并排，取消在左', (tester) async {
    late BuildContext pageContext;
    await pumpHost(
      tester,
      Builder(
        builder: (context) {
          pageContext = context;
          return TextButton(
            onPressed: () => showVeriConfirmDialog(
              pageContext,
              title: '确认',
              message: '继续吗？',
            ),
            child: const Text('打开'),
          );
        },
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    final cancel = tester.getRect(find.widgetWithText(TextButton, '取消'));
    final confirm = tester.getRect(find.widgetWithText(FilledButton, '确认'));
    expect(cancel.center.dy, closeTo(confirm.center.dy, 1));
    expect(cancel.width, closeTo(confirm.width, 2));
    expect(cancel.center.dx, lessThan(confirm.center.dx));
  });

  testWidgets('进度弹窗显示百分比，取消回调可触发，任务结束自动关闭', (tester) async {
    final progress = ValueNotifier<SolidDialogProgress?>(
      const SolidDialogProgress(label: '正在打包', fraction: 0.4),
    );
    addTearDown(progress.dispose);
    final completer = Completer<int>();
    late BuildContext pageContext;
    var cancelled = false;
    int? result;
    await pumpHost(
      tester,
      Builder(
        builder: (context) {
          pageContext = context;
          return TextButton(
            onPressed: () async {
              result = await runWithVeriProgressDialog<int>(
                context: pageContext,
                title: '正在备份',
                progress: progress,
                onCancel: () => cancelled = true,
                task: () => completer.future,
              );
            },
            child: const Text('打开'),
          );
        },
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.text('正在打包'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pump();
    expect(cancelled, isTrue);

    completer.complete(42);
    await tester.pumpAndSettle();
    expect(result, 42);
    expect(find.byType(SolidDialog), findsNothing);
  });

  testWidgets('文本输入弹窗 trim 返回值，取消返回 null', (tester) async {
    late BuildContext pageContext;
    String? entered;
    await pumpHost(
      tester,
      Builder(
        builder: (context) {
          pageContext = context;
          return TextButton(
            onPressed: () async {
              entered = await showVeriTextInputDialog(
                context: pageContext,
                title: '重命名',
                label: '名称',
              );
            },
            child: const Text('打开'),
          );
        },
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  新名称  ');
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(entered, '新名称');

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(entered, isNull);
  });

  testWidgets('窄屏 360dp 下长文案弹窗不溢出', (tester) async {
    late BuildContext pageContext;
    await pumpHost(
      tester,
      Builder(
        builder: (context) {
          pageContext = context;
          return TextButton(
            onPressed: () => showVeriConfirmDialog(
              pageContext,
              title: '这个标题比较长，用来验证窄屏下会自动换行',
              message:
                  '这是一段比较长的说明文字，用来确认在 360dp 的窄屏上标题与正文都会正常换行，'
                  '按钮也不会把卡片撑破或溢出屏幕边缘。',
            ),
            child: const Text('打开'),
          );
        },
      ),
      size: const Size(360, 800),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.byType(SolidDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('弹窗内输入框有可见的填充与启用态描边', (tester) async {
    late BuildContext pageContext;
    await pumpHost(
      tester,
      Builder(
        builder: (context) {
          pageContext = context;
          return TextButton(
            onPressed: () => showSolidDialog<void>(
              context: pageContext,
              builder: (dialogContext) => SolidDialog(
                title: '输入',
                content: const TextField(
                  decoration: InputDecoration(labelText: '名称'),
                ),
                actions: <SolidDialogAction>[
                  SolidDialogAction(
                    label: '关闭',
                    onPressed: (context) => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            child: const Text('打开'),
          );
        },
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    final fieldTheme = tester
        .widget<Theme>(find.byKey(const ValueKey('solid_dialog_theme')))
        .data;
    final decoration = fieldTheme.inputDecorationTheme;
    expect(decoration.fillColor, isNotNull);
    expect(
      decoration.fillColor,
      isNot(veriContentSurfaceColor(fieldTheme.brightness)),
      reason: '弹窗输入框的填充不能与卡片同色，否则未聚焦时看不见',
    );
    final enabled = decoration.enabledBorder;
    expect(enabled, isA<OutlineInputBorder>());
    expect(
      (enabled as OutlineInputBorder).borderSide.color,
      isNot(Colors.transparent),
    );
  });
}
