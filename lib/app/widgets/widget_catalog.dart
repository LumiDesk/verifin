import '../../l10n/app_localizations.dart';

/// 桌面小组件模板词表——**唯一来源**。
///
/// [key] 是发布契约：原生共享存储、Provider 与选择器都按它对齐，
/// 一经发布不得修改。新增模板必须同一批改完：本枚举、Kotlin 渲染分支、
/// `res/xml/<key>_widget_info.xml`、选择器预览布局与 `docs/dev/home-widgets.md`。
///
/// 模板与指标是 1:1 的：一个模板恰好展示一个指标、一种呈现方式，因此本项目
/// **不存在独立的指标词表**——桌面上显示的指标文案由原生 `strings.xml` 提供，
/// 应用内名称由 [name] 提供，两者由 `test/widget_string_parity_test.dart` 强制一致。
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

/// 趋势模板与净资产曲线固定的日历日窗口（以今天收尾）。
const int widgetChartDays = 30;

/// 趋势模板支持的最大统计范围（7/30/90 天）。
const int widgetTrendMaxDays = 90;

/// 实例背景。只提供少量预设，避免任意色导致桌面可读性失控。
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

  String label(AppLocalizations l10n) => switch (this) {
    WidgetSurfaceStyle.defaultSurface => l10n.widgetSurfaceDefault,
    WidgetSurfaceStyle.soft => l10n.widgetSurfaceSoft,
  };
}

/// 实例不透明度。低于 70% 会让深色壁纸上的文字对比度不可控，不再提供。
enum WidgetOpacity {
  full(100),
  light(85),
  veil(70);

  const WidgetOpacity(this.value);

  final int value;

  static WidgetOpacity fromValue(int? value) {
    for (final opacity in values) {
      if (opacity.value == value) return opacity;
    }
    return full;
  }

  String label(AppLocalizations l10n) => switch (this) {
    WidgetOpacity.full => l10n.widgetOpacityFull,
    WidgetOpacity.light => l10n.widgetOpacityLight,
    WidgetOpacity.veil => l10n.widgetOpacityVeil,
  };
}

/// 强调色只影响环、曲线和快速记账按钮，不改变文字主色。
enum WidgetAccent {
  royal('royal'),
  mint('mint'),
  amber('amber'),
  indigo('indigo');

  const WidgetAccent(this.key);

  final String key;

  static WidgetAccent fromKey(String? key) {
    for (final accent in values) {
      if (accent.key == key) return accent;
    }
    return royal;
  }

  String label(AppLocalizations l10n) => switch (this) {
    WidgetAccent.royal => l10n.widgetAccentRoyal,
    WidgetAccent.mint => l10n.widgetAccentMint,
    WidgetAccent.amber => l10n.widgetAccentAmber,
    WidgetAccent.indigo => l10n.widgetAccentIndigo,
  };
}

/// 趋势模板的统计范围。投影同时生成 7/30/90 天数据，配置只决定读哪一段。
enum WidgetTrendPeriod {
  days7(7),
  days30(30),
  days90(90);

  const WidgetTrendPeriod(this.days);

  final int days;

  static WidgetTrendPeriod fromDays(int? days) {
    for (final period in values) {
      if (period.days == days) return period;
    }
    return days30;
  }

  String label(AppLocalizations l10n) => switch (this) {
    WidgetTrendPeriod.days7 => l10n.widgetTrend7,
    WidgetTrendPeriod.days30 => l10n.widgetTrend30,
    WidgetTrendPeriod.days90 => l10n.widgetTrend90,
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
