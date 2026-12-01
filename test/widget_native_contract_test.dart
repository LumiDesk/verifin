import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// RemoteViews 地基的原生契约：Provider/配置/尺寸/依赖树不能在后续改动中悄悄回退。
void main() {
  const providerInfos = <String, ({String template, int width, int height})>{
    'quick_entry': (template: 'widget_quick_entry', width: 110, height: 40),
    'budget': (template: 'widget_budget', width: 110, height: 110),
    'trend': (template: 'widget_trend', width: 250, height: 110),
    'net_worth': (template: 'widget_net_worth', width: 110, height: 110),
  };

  test('Provider XML 强制配置、复用实际布局并使用 canonical 尺寸', () {
    providerInfos.forEach((key, spec) {
      final xml = File(
        'android/app/src/main/res/xml/${key}_widget_info.xml',
      ).readAsStringSync();
      expect(
        xml,
        isNot(contains('configuration_optional')),
        reason: '$key 不能被 Launcher 跳过首次配置',
      );
      expect(xml, contains('android:widgetFeatures="reconfigurable"'));
      // 所有模板的可见卡片都有固定比例（2×1/4×2=2:1，2×2=1:1），
      // 静态 previewLayout 无法表达透明边距，统一用导出的 previewImage。
      expect(xml, isNot(contains('android:previewLayout=')));
      expect(xml, contains('android:previewImage='));
      expect(xml, contains('android:initialLayout="@layout/${spec.template}"'));
      expect(xml, contains('android:minWidth="${spec.width}dp"'));
      expect(xml, contains('android:minHeight="${spec.height}dp"'));
      expect(xml, contains('android:resizeMode="none"'));
      expect(
        xml,
        contains(
          'android:configure="top.talyra42.verifin.WidgetConfigurationActivity"',
        ),
      );
    });
  });

  test('快速记账左右内边距保持 12/8dp', () {
    final xml = File(
      'android/app/src/main/res/layout/widget_quick_entry.xml',
    ).readAsStringSync();
    expect(xml, contains('android:paddingStart="12dp"'));
    expect(xml, contains('android:paddingEnd="8dp"'));
    expect(xml, contains('android:layout_marginStart="8dp"'));
  });

  test('模板与状态布局都提供可着色背板', () {
    for (final layout in <String>[
      'widget_quick_entry',
      'widget_budget',
      'widget_trend',
      'widget_net_worth',
      'widget_message',
    ]) {
      final xml = File(
        'android/app/src/main/res/layout/$layout.xml',
      ).readAsStringSync();
      expect(
        xml,
        contains('android:id="@+id/widget_backdrop"'),
        reason: layout,
      );
    }
  });

  test('四个 Provider 类名保持发布契约不变', () {
    final providers = File(
      'android/app/src/main/kotlin/top/talyra42/verifin/VeriFinWidgetProviders.kt',
    ).readAsStringSync();
    for (final name in <String>[
      'QuickEntryWidgetProvider',
      'BudgetWidgetProvider',
      'TrendWidgetProvider',
      'NetWorthWidgetProvider',
    ]) {
      expect(providers, contains('class $name'));
    }
  });

  test('不再保留 Glance / home_widget 依赖与代码', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(pubspec, isNot(contains('home_widget')));
    expect(gradle, isNot(contains('glance')));
    expect(gradle, isNot(contains('kotlin.plugin.compose')));
  });
}
