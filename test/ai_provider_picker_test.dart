import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/pages/sheets.dart';

import 'support/test_harness.dart';

Future<void> _tapProviderGroup(WidgetTester tester, String key) async {
  final finder = find.byKey(Key('ai_provider_group_$key'));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  useTestDatabases();

  testWidgets('渠道宫格支持分组、搜索与选择', (tester) async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    String? selected;
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await showAiProviderSelectionSheet(
                    context: context,
                    selected: 'deepseek',
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('选择 AI 渠道'), findsOneWidget);
    expect(find.text('DeepSeek'), findsOneWidget);

    await _tapProviderGroup(tester, 'aggregator');
    expect(find.text('OpenRouter'), findsOneWidget);
    expect(find.text('AI/ML API'), findsOneWidget);
    expect(find.text('多模型聚合与路由平台'), findsNothing);
    expect(find.text('多模型 AI 服务聚合平台'), findsNothing);
    await tester.tap(find.byKey(const Key('ai_provider_option_aimlapi')));
    await tester.pumpAndSettle();
    expect(selected, 'aimlapi');

    selected = null;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _tapProviderGroup(tester, 'local');
    expect(find.text('Ollama'), findsOneWidget);
    expect(find.text('DeepSeek'), findsNothing);

    await _tapProviderGroup(tester, 'all');
    await tester.enterText(
      find.byKey(const Key('ai_provider_search_field')),
      '火山',
    );
    await tester.pumpAndSettle();
    expect(find.text('火山方舟'), findsOneWidget);
    expect(find.text('DeepSeek'), findsNothing);

    await tester.tap(
      find.byKey(const Key('ai_provider_search_result_volcengine-ark')),
    );
    await tester.pumpAndSettle();
    expect(selected, 'volcengine-ark');
  });

  testWidgets('渠道宫格固定四列，名称下不显示灰色说明', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await makeController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showAiProviderSelectionSheet(
                  context: context,
                  selected: 'deepseek',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    Rect tile(String id) =>
        tester.getRect(find.byKey(Key('ai_provider_option_$id')));

    final firstRow = <Rect>[
      tile('deepseek'),
      tile('volcengine-ark'),
      tile('kimi'),
      tile('zhipu-glm'),
    ];
    for (final rect in firstRow.skip(1)) {
      expect(rect.top, moreOrLessEquals(firstRow.first.top, epsilon: 0.5));
      expect(rect.width, moreOrLessEquals(firstRow.first.width, epsilon: 0.5));
    }
    final nextRow = tile('dashscope');
    expect(nextRow.top, greaterThan(firstRow.first.bottom));
    expect(nextRow.left, moreOrLessEquals(firstRow.first.left, epsilon: 0.5));
    expect(firstRow.last.right, lessThanOrEqualTo(393));
    expect(find.text('DeepSeek 官方 OpenAI 兼容接口'), findsNothing);

    await _tapProviderGroup(tester, 'aggregator');
    expect(find.text('OpenRouter'), findsOneWidget);
    expect(find.text('AI/ML API'), findsOneWidget);
    expect(find.text('多模型聚合与路由平台'), findsNothing);
    expect(find.text('多模型 AI 服务聚合平台'), findsNothing);
    expect(
      tile('aimlapi').top,
      moreOrLessEquals(tile('openrouter').top, epsilon: 0.5),
    );
  });

  testWidgets('渠道选择器在 360dp 和大字号下不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final controller = await makeController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showAiProviderSelectionSheet(
                  context: context,
                  selected: 'custom',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _tapProviderGroup(tester, 'aggregator');
    expect(tester.takeException(), isNull);
  });
}
