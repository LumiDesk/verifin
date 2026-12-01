import '../../l10n/app_localizations.dart';

/// 桌面小组件模板词表——**唯一来源**。
///
/// [key] 是发布契约：原生共享存储、Provider 与选择器都按它对齐，
/// 一经发布不得修改。新增模板必须同一批改完：本枚举、指标枚举（Dart 与
/// `WidgetMetrics.kt`）、Kotlin 渲染分支、`res/xml/<key>_widget_info.xml`、
/// 选择器预览布局与 `docs/dev/home-widgets.md`。
///
/// 模板决定「怎么排版」，指标决定「展示哪个数字」：每个模板有一组可选的指标
/// （见下方各枚举），配置里只存一个 `metric` 字符串，由模板解释。桌面上显示的
/// 指标文案由原生 `strings.xml` 提供，应用内选项文案由各枚举的 [label] 提供。
enum WidgetTemplate {
  quickEntry('quick_entry', 'QuickEntryWidgetProvider', 130, 102, 2),
  budget('budget', 'BudgetWidgetProvider', 130, 220, 1),
  trend('trend', 'TrendWidgetProvider', 276, 220, 2),
  netWorth('net_worth', 'NetWorthWidgetProvider', 130, 220, 1);

  const WidgetTemplate(
    this.key,
    this.providerClassName,
    this.defaultWidthDp,
    this.defaultHeightDp,
    this.aspectRatio,
  );

  /// 线上契约键（Dart 与原生共用的字符串标识）。
  final String key;

  /// 该模板的 AppWidgetProvider 类名（`top.talyra42.verifin` 包内）。
  final String providerClassName;

  /// 典型手机网格上的默认落格尺寸（dp）。用于没有实例 options 时的预览兜底。
  final int defaultWidthDp;
  final int defaultHeightDp;

  /// 可见卡片的宽高比；预览展示卡片本身，不展示 Launcher 格子外的透明边距。
  final double aspectRatio;

  /// 完整 Android 组件名；Provider 类名是桌面实例的发布契约。
  String get providerComponent => 'top.talyra42.verifin.$providerClassName';

  static WidgetTemplate? fromKey(String? key) {
    if (key == null) return null;
    for (final template in values) {
      if (template.key == key) return template;
    }
    return null;
  }

  /// 应用内使用的规范名称；必须与 Android `values/strings.xml` 的同名资源一致。
  String name(AppLocalizations l10n) => switch (this) {
    WidgetTemplate.quickEntry => l10n.widgetTemplateQuickEntry,
    WidgetTemplate.budget => l10n.widgetTemplateBudget,
    WidgetTemplate.trend => l10n.widgetTemplateTrend,
    WidgetTemplate.netWorth => l10n.widgetTemplateNetWorth,
  };
}

/// 模板 × 指标的契约：默认指标、是否支持某个 key、旧配置回退。
extension WidgetTemplateMetrics on WidgetTemplate {
  /// 实例没有记录指标（旧配置）或记录值不适用时使用的指标。
  String get defaultMetricKey => switch (this) {
    WidgetTemplate.quickEntry => WidgetQuickEntryMetric.today.key,
    WidgetTemplate.budget => WidgetBudgetMetric.remaining.key,
    WidgetTemplate.trend => WidgetTrendPeriod.last30.key,
    WidgetTemplate.netWorth => WidgetNetWorthMetric.net.key,
  };

  bool supportsMetric(String? key) => switch (this) {
    WidgetTemplate.quickEntry => WidgetQuickEntryMetric.values.any(
      (metric) => metric.key == key,
    ),
    WidgetTemplate.budget => WidgetBudgetMetric.values.any(
      (metric) => metric.key == key,
    ),
    WidgetTemplate.trend => WidgetTrendPeriod.values.any(
      (metric) => metric.key == key,
    ),
    WidgetTemplate.netWorth => WidgetNetWorthMetric.values.any(
      (metric) => metric.key == key,
    ),
  };

  /// 配置里记录的指标；未知、缺失或不属于该模板时回退默认值。
  String metricKeyOrFallback(String? key) =>
      supportsMetric(key) ? key! : defaultMetricKey;
}

/// 单个桌面实例的外观。默认 [system]（跟随系统深浅色），可在配置页覆盖。
enum WidgetAppearance {
  system('system'),
  light('light'),
  dark('dark');

  const WidgetAppearance(this.key);

  /// 与原生共享存储一致的字符串标识。
  final String key;

  static const WidgetAppearance fallback = WidgetAppearance.system;

  static WidgetAppearance fromKey(String? key) {
    for (final appearance in values) {
      if (appearance.key == key) return appearance;
    }
    return fallback;
  }

  String label(AppLocalizations l10n) => switch (this) {
    WidgetAppearance.system => l10n.themeSystem,
    WidgetAppearance.light => l10n.themeLight,
    WidgetAppearance.dark => l10n.themeDark,
  };
}

/// 趋势/净资产曲线固定的日历日窗口（以今天收尾）。
const int widgetChartDays = 30;

/// 趋势模板支持的最大统计范围（近 90 日）。
const int widgetTrendMaxDays = 90;

/// 实例背景材质。**只保留给旧实例兼容**：v1.23.2 起配置页不再开放这个选项，
/// 渲染层按历史值决定背板底色，新实例一律写 [defaultSurface]。
enum WidgetSurfaceStyle {
  defaultSurface('default'),
  soft('soft');

  const WidgetSurfaceStyle(this.key);

  final String key;

  static WidgetSurfaceStyle fromKey(String? key) {
    for (final style in values) {
      if (style.key == key) return style;
    }
    return defaultSurface;
  }
}

/// 快速记账模板的统计区间：今日 / 本周 / 本月支出。
enum WidgetQuickEntryMetric {
  today('today'),
  week('week'),
  month('month');

  const WidgetQuickEntryMetric(this.key);

  final String key;

  static const WidgetQuickEntryMetric fallback = today;

  static WidgetQuickEntryMetric fromKey(String? key) {
    for (final metric in values) {
      if (metric.key == key) return metric;
    }
    return fallback;
  }

  String label(AppLocalizations l10n) => switch (this) {
    WidgetQuickEntryMetric.today => l10n.widgetToday,
    WidgetQuickEntryMetric.week => l10n.timeWeek,
    WidgetQuickEntryMetric.month => l10n.thisMonth,
  };
}

/// 趋势模板的统计范围：近 7/30/90 日，以及自然的本周、本月。
///
/// 本周从周一开始、本月从 1 号开始，曲线只画已经过去的日子（不补未来的 0 点）。
enum WidgetTrendPeriod {
  last7('last7'),
  last30('last30'),
  last90('last90'),
  week('week'),
  month('month');

  const WidgetTrendPeriod(this.key);

  final String key;

  static const WidgetTrendPeriod fallback = last30;

  static WidgetTrendPeriod fromKey(String? key) {
    for (final period in values) {
      if (period.key == key) return period;
    }
    return fallback;
  }

  /// 旧配置只存「近 N 日」的天数；用于解码旧实例。
  int? get legacyDays => switch (this) {
    WidgetTrendPeriod.last7 => 7,
    WidgetTrendPeriod.last30 => 30,
    WidgetTrendPeriod.last90 => 90,
    WidgetTrendPeriod.week || WidgetTrendPeriod.month => null,
  };

  static WidgetTrendPeriod? fromLegacyDays(int? days) {
    for (final period in values) {
      if (period.legacyDays == days) return period;
    }
    return null;
  }

  /// 自然周/自然月：跨期后旧快照不能冒充本期数据。
  bool get isCalendarPeriod =>
      this == WidgetTrendPeriod.week || this == WidgetTrendPeriod.month;

  String label(AppLocalizations l10n) => switch (this) {
    WidgetTrendPeriod.last7 => l10n.widgetTrend7,
    WidgetTrendPeriod.last30 => l10n.widgetTrend30,
    WidgetTrendPeriod.last90 => l10n.widgetTrend90,
    WidgetTrendPeriod.week => l10n.timeWeek,
    WidgetTrendPeriod.month => l10n.thisMonth,
  };
}

/// 预算模板显示「剩余」还是「已用」。两者共用同一使用率和预算口径。
enum WidgetBudgetMetric {
  remaining('remaining'),
  used('used');

  const WidgetBudgetMetric(this.key);

  final String key;

  static WidgetBudgetMetric fromKey(String? key) {
    for (final metric in values) {
      if (metric.key == key) return metric;
    }
    return remaining;
  }

  String label(AppLocalizations l10n) => switch (this) {
    WidgetBudgetMetric.remaining => l10n.widgetBudgetRemaining,
    WidgetBudgetMetric.used => l10n.widgetBudgetUsed,
  };
}

/// 净资产模板的显示口径：净资产 / 总资产 / 总负债（本位币，缺汇率时不给部分和）。
enum WidgetNetWorthMetric {
  net('net'),
  assets('assets'),
  liabilities('liabilities');

  const WidgetNetWorthMetric(this.key);

  final String key;

  static const WidgetNetWorthMetric fallback = net;

  static WidgetNetWorthMetric fromKey(String? key) {
    for (final metric in values) {
      if (metric.key == key) return metric;
    }
    return fallback;
  }

  String label(AppLocalizations l10n) => switch (this) {
    WidgetNetWorthMetric.net => l10n.widgetNetWorth,
    WidgetNetWorthMetric.assets => l10n.widgetTotalAssets,
    WidgetNetWorthMetric.liabilities => l10n.widgetTotalLiabilities,
  };
}
