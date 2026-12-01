import 'dart:convert';

import '../platform_bridge.dart';
import 'widget_catalog.dart';

/// 桌面组件共享存储中与小组件相关的键。数据只在本设备，不进备份。
const String widgetSnapshotsKey = 'verifin.widget.snapshots';
const String widgetBooksKey = 'verifin.widget.books';
const String widgetLocaleKey = 'verifin.widget.locale';
const String widgetConfigPrefix = 'verifin.widget.config.';

/// 单个桌面实例的配置：账本必选；指标、外观、背景、不透明度与隐藏金额可选。
///
/// [metric] 是**模板内指标**（例如趋势的 `last7`/`week`），只存一个字符串，
/// 含义由实例的模板解释；旧版的 `trendDays` / `budgetMetric` 在解码时映射成
/// 等价指标。配置按 Android `appWidgetId` 隔离，删除实例时由原生 Receiver
/// 清理，不进备份。
class WidgetInstanceConfig {
  const WidgetInstanceConfig({
    required this.bookId,
    required this.appearance,
    this.surface = WidgetSurfaceStyle.defaultSurface,
    this.opacity = 100,
    this.hideAmounts = false,
    this.backgroundImage = '',
    this.metric = '',
    this.legacyTrendDays,
    this.legacyBudgetMetric,
  });

  static const int schemaVersion = 2;

  final String bookId;
  final WidgetAppearance appearance;

  /// 旧实例的背板材质；配置页已不开放，重新配置时必须原样保留。
  final WidgetSurfaceStyle surface;

  /// 背景不透明度百分比（0–100）。
  final int opacity;
  final bool hideAmounts;

  /// 已裁剪的实例背景图 data URL；空串表示使用 surface 纯色。
  final String backgroundImage;

  /// 模板内指标 key；空串表示旧配置，由 [metricFor] 按模板回退。
  final String metric;

  /// 旧版趋势统计天数（仅解码兼容，不再写入）。
  final int? legacyTrendDays;

  /// 旧版预算口径（仅解码兼容，不再写入）。
  final String? legacyBudgetMetric;

  /// 该实例实际生效的指标：新配置优先；旧配置按模板把历史字段映射成指标。
  String metricFor(WidgetTemplate template) {
    if (template.supportsMetric(metric)) return metric;
    if (template == WidgetTemplate.trend) {
      final legacy = WidgetTrendPeriod.fromLegacyDays(legacyTrendDays);
      if (legacy != null) return legacy.key;
    }
    if (template == WidgetTemplate.budget && legacyBudgetMetric != null) {
      for (final value in WidgetBudgetMetric.values) {
        if (value.key == legacyBudgetMetric) return value.key;
      }
    }
    return template.defaultMetricKey;
  }

  static WidgetInstanceConfig? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final bookId = decoded['bookId'];
      if (bookId is! String || bookId.isEmpty) return null;
      final appearance = decoded['appearance'];
      final metric = decoded['metric'];
      final legacyTrendDays = decoded['trendDays'];
      final legacyBudgetMetric = decoded['budgetMetric'];
      return WidgetInstanceConfig(
        bookId: bookId,
        appearance: appearance is String
            ? WidgetAppearance.fromKey(appearance)
            : WidgetAppearance.fallback,
        surface: WidgetSurfaceStyle.fromKey(decoded['surface'] as String?),
        opacity: ((decoded['opacity'] as int?) ?? 100).clamp(0, 100),
        hideAmounts: decoded['hideAmounts'] == true,
        backgroundImage: decoded['backgroundImage'] as String? ?? '',
        metric: metric is String ? metric : '',
        legacyTrendDays: legacyTrendDays is int ? legacyTrendDays : null,
        legacyBudgetMetric: legacyBudgetMetric is String
            ? legacyBudgetMetric
            : null,
      );
    } on Object {
      // 共享存储可能被旧版本/手工修改成任意形状；解析失败一律当作未配置。
      return null;
    }
  }

  String encode() => jsonEncode(<String, Object?>{
    'v': schemaVersion,
    'bookId': bookId,
    'appearance': appearance.key,
    'surface': surface.key,
    'opacity': opacity,
    'hideAmounts': hideAmounts,
    'metric': metric,
    'backgroundImage': backgroundImage,
  });
}

/// 读取可用账本（`id` → 名称），供配置页选择；应用尚未推送过数据时为空。
Future<Map<String, String>> readWidgetBooks() async {
  final raw = await AppWidgetBridge.readWidgetBooks();
  if (raw == null || raw.isEmpty) return <String, String>{};
  try {
    final books = <String, String>{};
    for (final book in (jsonDecode(raw) as List).whereType<Map>()) {
      final id = book['id'];
      if (id is String && id.isNotEmpty) {
        books[id] = book['name']?.toString() ?? '';
      }
    }
    return books;
  } on Object {
    return <String, String>{};
  }
}

/// 读取某个实例已保存的配置；未配置（或配置不可解析）返回 `null`。
Future<WidgetInstanceConfig?> readWidgetInstanceConfig(int widgetId) async =>
    WidgetInstanceConfig.decode(
      await AppWidgetBridge.readWidgetConfig(widgetId),
    );

/// 一次配置会话只服务一个桌面实例，**不构造 Controller、不读数据库**。
class WidgetSetupSession {
  const WidgetSetupSession({
    required this.widgetId,
    required this.template,
    required this.books,
    required this.config,
    required this.widthDp,
    required this.heightDp,
  });

  final int widgetId;
  final WidgetTemplate template;

  /// 可选账本（`id` → 名称）；空表示应用还没推送过账本，此时无法保存。
  final Map<String, String> books;

  /// 已保存的配置；`null` 表示这个实例还没配置过。
  final WidgetInstanceConfig? config;

  /// 该实例在 launcher 上的真实落格尺寸（配置页预览与桌面同比例）。
  final int widthDp;
  final int heightDp;

  /// 该实例实际生效的指标（旧配置按模板回退到默认指标）。
  String get metricKey =>
      config?.metricFor(template) ?? template.defaultMetricKey;

  static Future<WidgetSetupSession> load() async {
    final widgetId = await AppWidgetBridge.widgetConfigurationId();
    if (widgetId == null || widgetId <= 0) {
      throw StateError('Invalid widget instance');
    }
    final info = await AppWidgetBridge.widgetConfigurationInfo(widgetId);
    if (info == null) throw StateError('Widget metadata unavailable');
    final template = WidgetTemplate.fromKey(info['template'] as String?);
    if (template == null) throw StateError('Unknown widget template');
    return WidgetSetupSession(
      widgetId: widgetId,
      template: template,
      books: await readWidgetBooks(),
      config: await readWidgetInstanceConfig(widgetId),
      widthDp: (info['widthDp'] as int? ?? template.defaultWidthDp).clamp(
        100,
        600,
      ),
      heightDp: (info['heightDp'] as int? ?? template.defaultHeightDp).clamp(
        56,
        400,
      ),
    );
  }

  /// 保存实例配置。写回后**重新读取校验**，再让原生立即重渲染该实例，
  /// 最后才向启动器确认配置完成——任一步失败都不谎报成功。
  Future<void> save(WidgetInstanceConfig config) async {
    if (!books.containsKey(config.bookId)) {
      throw StateError('Invalid widget book');
    }
    if (!template.supportsMetric(config.metric)) {
      throw StateError('Invalid widget metric');
    }
    final encoded = config.encode();
    if (!await AppWidgetBridge.writeWidgetConfig(widgetId, encoded)) {
      throw StateError('Widget preference write failed');
    }
    if (await AppWidgetBridge.readWidgetConfig(widgetId) != encoded) {
      throw StateError('Widget preference verification failed');
    }
    await AppWidgetBridge.refreshWidgetInstance(widgetId);
    await AppWidgetBridge.finishWidgetConfiguration();
  }
}
