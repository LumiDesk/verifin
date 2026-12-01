import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/native_widget_preview.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/pages/widget_gallery_page.dart';

import 'support/test_harness.dart';

void main() {
  useTestDatabases();

  // 预览走 MethodChannel；测试宿主没有原生实现，未挂 mock 的调用会一直挂起
  // （预览停在加载态 → pumpAndSettle 超时），所以这里显式给出空实现。
  void mockChannels() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('verifin/app'),
          (call) async => null,
        );
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('verifin/app'), null);
  });

  Future<void> pumpGallery(WidgetTester tester, Size size) async {
    mockChannels();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final controller = await makeController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(home: const WidgetGalleryPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final size in const <Size>[Size(393, 852), Size(360, 800)]) {
    testWidgets('模板画廊 $size 是两列瀑布流且卡片保持比例', (tester) async {
      await pumpGallery(tester, size);

      expect(tester.takeException(), isNull);
      for (final key in <String>[
        'widget_gallery_trend',
        'widget_gallery_quick_entry',
        'widget_gallery_budget',
        'widget_gallery_net_worth',
      ]) {
        expect(find.byKey(ValueKey<String>(key)), findsOneWidget, reason: key);
      }
      expect(find.byType(NativeWidgetPreview), findsNWidgets(4));

      final trend = tester.getRect(
        find.byKey(const ValueKey<String>('widget_gallery_trend')),
      );
      final quick = tester.getRect(
        find.byKey(const ValueKey<String>('widget_gallery_quick_entry')),
      );
      final budget = tester.getRect(
        find.byKey(const ValueKey<String>('widget_gallery_budget')),
      );
      final netWorth = tester.getRect(
        find.byKey(const ValueKey<String>('widget_gallery_net_worth')),
      );

      // 4×2 保留整宽（= 两列 + 间距），并且位于瀑布流上方。
      expect(trend.width, closeTo(quick.width * 2 + 12, 1));
      expect(trend.top, lessThan(quick.top));

      // 两列等宽、同一顶线开始；净资产接在较矮的左列下方，与右列的预算卡
      // 错位排布——这正是瀑布流与「按行对齐」的区别。
      expect(quick.width, closeTo(budget.width, 1));
      expect(quick.top, closeTo(budget.top, 1));
      expect(budget.left, greaterThan(quick.right));
      expect(netWorth.left, closeTo(quick.left, 1));
      expect(netWorth.top, greaterThan(quick.bottom));
      expect(netWorth.top, lessThan(budget.bottom));

      // 说明卡补在右列末尾，不单独占一整行。
      final howTo = tester.getTopLeft(find.textContaining('长按桌面空白处'));
      expect(howTo.dx, closeTo(budget.left + 14, 1));
      expect(howTo.dy, greaterThan(budget.bottom));

      // 画廊展示可见卡片比例，不展示 Launcher 格子外的透明边距。
      for (final entry in <String, double>{
        'widget_gallery_trend': 2,
        'widget_gallery_quick_entry': 2,
        'widget_gallery_budget': 1,
        'widget_gallery_net_worth': 1,
      }.entries) {
        final card = tester.getSize(find.byKey(ValueKey<String>(entry.key)));
        expect(
          card.width / card.height,
          closeTo(entry.value, 0.02),
          reason: entry.key,
        );
      }

      // 两列都落在统一页边距内，不会被固定像素宽度撑出右边缘。
      final pageRight = size.width - 16;
      expect(budget.right, lessThanOrEqualTo(pageRight + 0.01));

      expect(find.textContaining('长按桌面空白处'), findsOneWidget);
    });
  }

  testWidgets('画廊页沿用统一页边距（14，有效 16）', (tester) async {
    await pumpGallery(tester, const Size(393, 852));
    final listView = tester.widget<ListView>(
      find
          .descendant(
            of: find.byType(WidgetGalleryPage),
            matching: find.byType(ListView),
          )
          .first,
    );
    expect(listView.padding, const EdgeInsets.fromLTRB(14, 8, 14, 28));
  });
}
