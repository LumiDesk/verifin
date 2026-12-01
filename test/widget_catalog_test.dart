import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/widgets/widget_catalog.dart';
import 'package:verifin/app/widgets/widget_projection.dart';

void main() {
  test('模板线上 key 与 Provider 映射稳定', () {
    expect(WidgetTemplate.values.map((t) => t.key).toList(), <String>[
      'quick_entry',
      'budget',
      'trend',
      'net_worth',
    ]);
    expect(
      WidgetTemplate.values.map((t) => t.providerComponent).toList(),
      <String>[
        'top.talyra42.verifin.QuickEntryWidgetProvider',
        'top.talyra42.verifin.BudgetWidgetProvider',
        'top.talyra42.verifin.TrendWidgetProvider',
        'top.talyra42.verifin.NetWorthWidgetProvider',
      ],
    );
    expect(WidgetTemplate.fromKey('net_worth'), WidgetTemplate.netWorth);
    expect(WidgetTemplate.fromKey('unknown'), isNull);
    expect(WidgetTemplate.fromKey(null), isNull);
  });

  test('外观默认跟随系统，未知值回退默认', () {
    expect(WidgetAppearance.fallback, WidgetAppearance.system);
    expect(WidgetAppearance.values.map((a) => a.key).toList(), <String>[
      'system',
      'light',
      'dark',
    ]);
    expect(WidgetAppearance.fromKey('dark'), WidgetAppearance.dark);
    expect(WidgetAppearance.fromKey('light'), WidgetAppearance.light);
    expect(WidgetAppearance.fromKey(null), WidgetAppearance.system);
    expect(WidgetAppearance.fromKey('sepia'), WidgetAppearance.system);
  });

  test('四个模板的可见卡片比例固定为 2:1 / 1:1', () {
    expect(WidgetTemplate.quickEntry.aspectRatio, 2);
    expect(WidgetTemplate.trend.aspectRatio, 2);
    expect(WidgetTemplate.budget.aspectRatio, 1);
    expect(WidgetTemplate.netWorth.aspectRatio, 1);
  });

  test('净资产曲线固定 30 天，趋势最大范围 90 天', () {
    expect(widgetChartDays, 30);
    expect(widgetTrendMaxDays, 90);
  });

  test('模板 × 指标 key 与原生契约完全一致', () {
    final kotlin = File(
      'android/app/src/main/kotlin/top/talyra42/verifin/widget/WidgetMetrics.kt',
    ).readAsStringSync();
    final nativeKeys = RegExp(
      r'const val \w+ = "([^"]+)"',
    ).allMatches(kotlin).map((match) => match.group(1)!).toSet();
    final dartKeys = <String>{
      for (final metric in WidgetQuickEntryMetric.values) metric.key,
      for (final metric in WidgetBudgetMetric.values) metric.key,
      for (final metric in WidgetTrendPeriod.values) metric.key,
      for (final metric in WidgetNetWorthMetric.values) metric.key,
    };
    expect(nativeKeys, dartKeys, reason: '两端指标 key 必须一一对应');
  });

  test('每个模板都有默认指标，未知或不属于该模板的指标回退默认', () {
    expect(WidgetTemplate.quickEntry.defaultMetricKey, 'today');
    expect(WidgetTemplate.budget.defaultMetricKey, 'remaining');
    expect(WidgetTemplate.trend.defaultMetricKey, 'last30');
    expect(WidgetTemplate.netWorth.defaultMetricKey, 'net');

    expect(WidgetTemplate.trend.metricKeyOrFallback('week'), 'week');
    expect(WidgetTemplate.trend.metricKeyOrFallback(null), 'last30');
    expect(WidgetTemplate.trend.metricKeyOrFallback('assets'), 'last30');
    expect(WidgetTemplate.quickEntry.supportsMetric('month'), isTrue);
    expect(WidgetTemplate.quickEntry.supportsMetric('last30'), isFalse);
    expect(WidgetTrendPeriod.fromLegacyDays(7), WidgetTrendPeriod.last7);
    expect(WidgetTrendPeriod.fromLegacyDays(45), isNull);
  });

  test('投影快照版本与原生渲染层一致', () {
    final kotlin = File(
      'android/app/src/main/kotlin/top/talyra42/verifin/widget/WidgetContract.kt',
    ).readAsStringSync();
    expect(
      kotlin,
      contains('const val SNAPSHOT_VERSION = $widgetSnapshotVersion'),
      reason: '快照结构改版时必须同时更新原生侧版本号',
    );
  });
}
