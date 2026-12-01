import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/app_lock.dart';
import 'package:verifin/app/native_widget_preview.dart';
import 'package:verifin/app/widgets/widget_catalog.dart';
import 'package:verifin/app/widgets/widget_instance_config.dart';
import 'package:verifin/pages/widget_configuration_page.dart';
import 'package:verifin/pages/app_lock_page.dart';

import 'support/test_harness.dart';

void main() {
  const app = MethodChannel('verifin/app');
  const booksJson = '[{"id":"book-1","name":"个人"},{"id":"book-2","name":"旅行"}]';

  final calls = <String>[];
  final saved = <String, String>{};
  var bookReads = 0;

  void mockChannels({
    String books = booksJson,
    String? booksAfterRetry,
    String? config,
    String template = 'net_worth',
  }) {
    calls.clear();
    saved.clear();
    bookReads = 0;
    var stored = config;
    final (widthDp, heightDp) = switch (template) {
      'trend' => (276, 220),
      'quick_entry' => (130, 102),
      _ => (130, 220),
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(app, (call) async {
          calls.add('app:${call.method}');
          switch (call.method) {
            case 'widgetConfigurationId':
              return 42;
            case 'widgetConfigurationInfo':
              return <String, Object?>{
                'widgetId': 42,
                'template': template,
                'provider': 'top.talyra42.verifin.NetWorthWidgetProvider',
                'widthDp': widthDp,
                'heightDp': heightDp,
              };
            case 'readWidgetBooks':
              bookReads += 1;
              return bookReads > 1 && booksAfterRetry != null
                  ? booksAfterRetry
                  : books;
            case 'readWidgetConfig':
              return stored;
            case 'writeWidgetConfig':
              stored = (call.arguments as Map)['config'] as String;
              saved['${widgetConfigPrefix}42'] = stored!;
              return true;
            case 'readWidgetLocale':
              return 'zh';
          }
          return null;
        });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(app, null);
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      zhMaterialApp(home: const WidgetConfigurationPage()),
    );
    await tester.pumpAndSettle();
  }

  bool saveEnabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.byKey(const Key('widget_save')))
          .onPressed !=
      null;

  NativeWidgetPreview draftPreview(WidgetTester tester) =>
      tester.widget<NativeWidgetPreview>(
        find.byKey(const Key('widget_draft_preview')),
      );

  testWidgets('语言偏好为空时按系统语言启动，不触发 Locale 断言', (tester) async {
    mockChannels();
    await tester.pumpWidget(const WidgetConfigurationApp(locale: ''));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(WidgetConfigurationPage), findsOneWidget);
  });

  testWidgets('未选账本时保存禁用，外观默认跟随系统且预览走样例态', (tester) async {
    mockChannels();
    await pumpPage(tester);

    expect(find.text('配置小组件'), findsOneWidget);
    expect(find.text('净资产'), findsWidgets, reason: '页头副标题应是模板名');
    expect(find.text('请选择账本'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);
    expect(draftPreview(tester).sample, isTrue);
    expect(draftPreview(tester).appearance, WidgetAppearance.system);
    expect(draftPreview(tester).bookId, '');
    // 2×2 预览保持 180dp 的桌面观感，不会随内容宽整体放大。
    expect(draftPreview(tester).width, 180);
  });

  testWidgets('选账本后可以保存，外观切换会同步到预览', (tester) async {
    mockChannels();
    await pumpPage(tester);

    await tester.tap(find.byKey(const Key('widget_book')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('旅行').last);
    await tester.pumpAndSettle();
    expect(find.text('请选择账本'), findsNothing);
    expect(saveEnabled(tester), isTrue);
    // 选了账本就换成真实数据预览。
    expect(draftPreview(tester).sample, isFalse);
    expect(draftPreview(tester).bookId, 'book-2');

    await tester.ensureVisible(find.byKey(const Key('widget_appearance')));
    await tester.tap(find.byKey(const Key('widget_appearance')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色').last);
    await tester.pumpAndSettle();
    expect(draftPreview(tester).appearance, WidgetAppearance.dark);

    expect(find.byKey(const Key('widget_surface')), findsNothing);
    expect(find.byKey(const Key('widget_accent')), findsNothing);
    expect(find.byKey(const Key('widget_background_image')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('widget_opacity_slider')));
    tester
        .widget<Slider>(find.byKey(const Key('widget_opacity_slider')))
        .onChanged!(85);
    await tester.pumpAndSettle();
    expect(draftPreview(tester).opacity, 85);

    await tester.ensureVisible(find.byKey(const Key('widget_hide_amounts')));
    await tester.tap(find.byKey(const Key('widget_hide_amounts')));
    await tester.pumpAndSettle();
    expect(draftPreview(tester).hideAmounts, isTrue);

    await tester.tap(find.byKey(const Key('widget_save')));
    // 保存成功后由原生关闭本页；测试里没有原生，页面停在「保存中」
    // （按钮里的进度圈会一直转），因此这里只推进固定的几帧。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(jsonDecode(saved['${widgetConfigPrefix}42']!), <String, Object?>{
      'v': 2,
      'bookId': 'book-2',
      'appearance': 'dark',
      'surface': 'default',
      'opacity': 85,
      'hideAmounts': true,
      'metric': 'net',
      'backgroundImage': '',
    });
    expect(calls, contains('app:refreshWidgetInstance'));
    expect(calls, contains('app:finishWidgetConfiguration'));
  });

  testWidgets('旧实例的背板材质在重新配置时保留，预览与保存结果一致', (tester) async {
    // v1.23.2 之后 surface 不再出现在配置页，但旧实例仍按它渲染。
    mockChannels(
      config:
          '{"v":1,"bookId":"book-1","appearance":"dark","surface":"soft","opacity":85}',
    );
    await pumpPage(tester);

    expect(saveEnabled(tester), isTrue);
    expect(draftPreview(tester).surface, 'soft');

    await tester.tap(find.byKey(const Key('widget_save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final config =
        jsonDecode(saved['${widgetConfigPrefix}42']!) as Map<String, Object?>;
    expect(config['surface'], 'soft');
    expect(config['metric'], 'net');
    expect(config.containsKey('accent'), isFalse);
  });

  testWidgets('预算模板可选剩余/已用并同步预览', (tester) async {
    mockChannels(template: 'budget');
    await pumpPage(tester);

    await tester.drag(find.byType(ListView), const Offset(0, -220));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget_book')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('旅行').last);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget_metric')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('已用预算').last);
    await tester.pumpAndSettle();
    expect(draftPreview(tester).metric, 'used');

    await tester.tap(find.byKey(const Key('widget_save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final config =
        jsonDecode(saved['${widgetConfigPrefix}42']!) as Map<String, Object?>;
    expect(config['metric'], 'used');
  });

  testWidgets('快速记账组件预览宽度受模板上限约束并留出面板内边距', (tester) async {
    mockChannels(template: 'quick_entry');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    await pumpPage(tester);

    final panel = tester.getRect(find.byKey(const Key('widget_preview_panel')));
    final card = tester.getRect(find.byKey(const Key('widget_draft_preview')));
    expect(card.width, 200);
    expect(panel.width, 361);
    expect(card.left - panel.left, greaterThanOrEqualTo(16));
    expect(panel.right - card.right, greaterThanOrEqualTo(16));
    expect(card.top - panel.top, greaterThanOrEqualTo(16));
    expect(panel.bottom - card.bottom, greaterThanOrEqualTo(16));
  });

  testWidgets('4×2 预览把卡片缩到 320dp，不再占满整个预览面板', (tester) async {
    mockChannels(template: 'trend');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    await pumpPage(tester);

    final panel = tester.getRect(find.byKey(const Key('widget_preview_panel')));
    final card = tester.getRect(find.byKey(const Key('widget_draft_preview')));
    // 内容宽 361：卡片缩到 320，面板四周至少留 16dp。
    expect(panel.width, 361);
    expect(card.width, 320);
    expect(card.left - panel.left, greaterThanOrEqualTo(16));
    expect(panel.right - card.right, greaterThanOrEqualTo(16));
    expect(card.top - panel.top, greaterThanOrEqualTo(16));
    expect(panel.bottom - card.bottom, greaterThanOrEqualTo(16));
  });

  testWidgets('首次添加时账本为空，重读或回到前台后自动解锁配置', (tester) async {
    mockChannels(books: '[]', booksAfterRetry: booksJson);
    await pumpPage(tester);

    expect(find.byKey(const Key('widget_open_app')), findsOneWidget);
    expect(find.byKey(const Key('widget_save')), findsNothing);

    await tester.tap(find.byKey(const Key('widget_reload_books')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('widget_book')), findsOneWidget);
    expect(find.byKey(const Key('widget_save')), findsOneWidget);
    expect(bookReads, 2);
  });

  testWidgets('首次添加后从主应用回到配置页会重新读取账本', (tester) async {
    mockChannels(books: '[]', booksAfterRetry: booksJson);
    await pumpPage(tester);
    expect(find.byKey(const Key('widget_open_app')), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('widget_book')), findsOneWidget);
    expect(bookReads, 2);
  });

  testWidgets('趋势模板可选近 7/30/90 日与本周/本月并随保存写入', (tester) async {
    mockChannels(template: 'trend');
    await pumpPage(tester);

    await tester.drag(find.byType(ListView), const Offset(0, -220));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget_book')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('旅行').last);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget_metric')));
    await tester.pumpAndSettle();
    // 菜单里同时提供近期范围与自然周/月。
    expect(find.text('近 7 日').last, findsOneWidget);
    expect(find.text('本周').last, findsOneWidget);
    expect(find.text('本月').last, findsOneWidget);
    await tester.tap(find.text('近 7 日').last);
    await tester.pumpAndSettle();
    expect(draftPreview(tester).metric, 'last7');

    await tester.tap(find.byKey(const Key('widget_metric')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本周').last);
    await tester.pumpAndSettle();
    expect(draftPreview(tester).metric, 'week');

    await tester.tap(find.byKey(const Key('widget_save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final config =
        jsonDecode(saved['${widgetConfigPrefix}42']!) as Map<String, Object?>;
    expect(config['metric'], 'week');
  });

  testWidgets('快速记账模板可选今日/本周/本月，选项写回 metric', (tester) async {
    mockChannels(template: 'quick_entry');
    await pumpPage(tester);
    await tester.tap(find.byKey(const Key('widget_book')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('旅行').last);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget_metric')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本月').last);
    await tester.pumpAndSettle();
    expect(draftPreview(tester).metric, 'month');

    await tester.tap(find.byKey(const Key('widget_save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final config =
        jsonDecode(saved['${widgetConfigPrefix}42']!) as Map<String, Object?>;
    expect(config['metric'], 'month');
  });

  testWidgets('净资产模板可选净资产/总资产/总负债', (tester) async {
    mockChannels();
    await pumpPage(tester);
    await tester.tap(find.byKey(const Key('widget_book')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('旅行').last);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget_metric')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('总资产').last);
    await tester.pumpAndSettle();
    expect(draftPreview(tester).metric, 'assets');
  });

  testWidgets('360dp 下样式设置不溢出且保存按钮固定可见', (tester) async {
    mockChannels();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    await pumpPage(tester);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('widget_save')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('widget_hide_amounts')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('widget_hide_amounts')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('360dp + 2 倍字体下配置页不溢出', (tester) async {
    mockChannels();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpPage(tester);

    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('widget_hide_amounts')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('读取已保存配置时回填账本与外观', (tester) async {
    mockChannels(
      config: jsonEncode(<String, String>{
        'bookId': 'book-1',
        'appearance': 'light',
      }),
    );
    await pumpPage(tester);

    expect(find.text('个人'), findsOneWidget);
    expect(find.text('浅色'), findsOneWidget);
    expect(draftPreview(tester).appearance, WidgetAppearance.light);
    expect(draftPreview(tester).bookId, 'book-1');
    expect(draftPreview(tester).sample, isFalse);
    expect(saveEnabled(tester), isTrue);
  });

  testWidgets('应用还没推送过账本时给出去向而不是空表单', (tester) async {
    mockChannels(books: '[]');
    await pumpPage(tester);

    expect(find.byKey(const Key('widget_save')), findsNothing);
    expect(find.textContaining('请先打开一次 Veri Fin'), findsOneWidget);
    expect(find.byKey(const Key('widget_open_app')), findsOneWidget);
  });

  testWidgets('页面失败态不谎报可保存', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(app, (call) async {
          if (call.method == 'widgetConfigurationId') {
            return null;
          }
          return null;
        });
    await pumpPage(tester);

    expect(find.byKey(const Key('widget_save')), findsNothing);
    expect(find.textContaining('无法读取此小组件'), findsOneWidget);
  });

  testWidgets('启用应用锁时先验证，解锁前不读取账本', (tester) async {
    mockChannels();
    final lock = AppLockConfig.fromSecret(
      kind: AppLockKind.pin,
      secret: '123456',
    );
    await tester.pumpWidget(WidgetConfigurationApp(appLock: lock));
    await tester.pumpAndSettle();

    expect(find.byType(AppLockScreen), findsOneWidget);
    expect(find.byKey(const Key('widget_save')), findsNothing);
    expect(find.byKey(const Key('app_lock_forgot')), findsNothing);
    expect(bookReads, 0);

    for (final digit in '123456'.split('')) {
      await tester.tap(find.byKey(Key('pin_key_$digit')));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.byType(AppLockScreen), findsNothing);
    expect(find.byKey(const Key('widget_book')), findsOneWidget);
    expect(bookReads, 1);
  });
}
