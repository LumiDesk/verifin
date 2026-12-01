part of 'platform_bridge.dart';

/// 桌面小组件与原生之间的通道：共享状态、刷新、预览渲染、配置会话与点击路由。
///
/// 原生实现是 `widget/WidgetBridge.kt`。这里只做参数编码与缺失插件的降级，
/// 不复制任何存储/布局逻辑。
class AppWidgetBridge {
  AppWidgetBridge._();

  static Future<void> Function(Map<String, Object?> args)? _routeHandler;

  static void setRouteHandler(
    Future<void> Function(Map<String, Object?> args) handler,
  ) {
    _routeHandler = handler;
    _ensureInboundDispatcher();
  }

  static void clearRouteHandler() {
    _routeHandler = null;
    _ensureInboundDispatcher();
  }

  static bool get hasRouteHandler => _routeHandler != null;

  static Future<void> handleRoute(Map<String, Object?> args) async {
    await _routeHandler?.call(args);
  }

  /// 写入一份完整投影（快照/账本/语言）。返回 false 时调用方不得把它标记为已发布。
  static Future<bool> saveWidgetState({
    required String snapshots,
    required String books,
    required String locale,
  }) async {
    try {
      return await _channel.invokeMethod<bool>(
            'saveWidgetState',
            <String, Object?>{
              'snapshots': snapshots,
              'books': books,
              'locale': locale,
            },
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 让原生刷新桌面上所有实例并重排下一次午夜更新。
  static Future<void> updateWidgets() async {
    try {
      await _channel.invokeMethod<void>('updateWidgets');
    } on MissingPluginException {
      // 非 Android / 测试宿主：忽略。
    } on PlatformException {
      // 原生刷新失败会在原生日志里记录；Dart 侧不把界面卡住。
    }
  }

  /// 配置页读取可选账本（原始 JSON 数组）；应用尚未推送过数据时为 null。
  static Future<String?> readWidgetBooks() async {
    try {
      return await _channel.invokeMethod<String>('readWidgetBooks');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 配置页读取应用语言（如 `zh` / `en`）。
  static Future<String?> readWidgetLocale() async {
    try {
      return await _channel.invokeMethod<String>('readWidgetLocale');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 当前配置会话的 appWidgetId；非配置入口返回 null。
  static Future<int?> widgetConfigurationId() async {
    try {
      return await _channel.invokeMethod<int>('widgetConfigurationId');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 实例模板与真实落格尺寸（配置页预览用）。
  static Future<Map<String, Object?>?> widgetConfigurationInfo(
    int widgetId,
  ) async {
    try {
      return await _channel.invokeMapMethod<String, Object?>(
        'widgetConfigurationInfo',
        <String, Object?>{'widgetId': widgetId},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<String?> readWidgetConfig(int widgetId) async {
    try {
      return await _channel.invokeMethod<String>(
        'readWidgetConfig',
        <String, Object?>{'widgetId': widgetId},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<bool> writeWidgetConfig(int widgetId, String config) async {
    try {
      return await _channel.invokeMethod<bool>(
            'writeWidgetConfig',
            <String, Object?>{'widgetId': widgetId, 'config': config},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 配置成功后让宿主确认 `RESULT_OK` 并关闭配置页。
  static Future<void> finishWidgetConfiguration() async {
    try {
      await _channel.invokeMethod<void>('finishWidgetConfiguration');
    } on MissingPluginException {
      // 测试宿主没有原生配置 Activity。
    } on PlatformException {
      // 页面仍可停留，由用户重试或返回；不在这里伪造成功。
    }
  }

  /// 请求原生用真实 RemoteViews 渲染一张预览图。
  ///
  /// [widgetId] 大于 0 时原生按实例真实 options 取尺寸；否则使用 width/height。
  static Future<Uint8List?> renderPreview({
    required String template,
    required int widthDp,
    required int heightDp,
    int widgetId = 0,
    String bookId = '',
    String appearance = 'system',
    String surface = 'default',
    int opacity = 100,
    String accent = 'royal',
    bool hideAmounts = false,
    int trendDays = 30,
    String budgetMetric = 'remaining',
    String backgroundImage = '',
    bool sample = false,
  }) async {
    try {
      return await _channel
          .invokeMethod<Uint8List>('renderWidgetPreview', <String, Object?>{
            'template': template,
            'widthDp': widthDp,
            'heightDp': heightDp,
            'widgetId': widgetId,
            'bookId': bookId,
            'appearance': appearance,
            'surface': surface,
            'opacity': opacity,
            'accent': accent,
            'hideAmounts': hideAmounts,
            'trendDays': trendDays,
            'budgetMetric': budgetMetric,
            'backgroundImage': backgroundImage,
            'sample': sample,
          });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 桌面上各模板的实例数（模板 key → 数量）。空表示没有实例，投影刷新可整体跳过。
  static Future<Map<String, int>> widgetInstanceCounts() async {
    try {
      return await _channel.invokeMapMethod<String, int>(
            'widgetInstanceCounts',
          ) ??
          const <String, int>{};
    } on MissingPluginException {
      return const <String, int>{};
    } on PlatformException {
      return const <String, int>{};
    }
  }

  /// 刷新一个实例（配置页保存后立即渲染）。
  static Future<void> refreshWidgetInstance(int widgetId) async {
    try {
      await _channel.invokeMethod<void>(
        'refreshWidgetInstance',
        <String, Object?>{'widgetId': widgetId},
      );
    } on MissingPluginException {
      // 测试宿主：忽略。
    } on PlatformException {
      // 原生会在日志里记录。
    }
  }

  /// 从配置页打开主应用（全新安装还没推送过账本时，用户需要先打开一次应用）。
  static Future<void> openApp() async {
    try {
      await _channel.invokeMethod<void>('openApp');
    } on MissingPluginException {
      // 非 Android / 测试宿主：忽略。
    } on PlatformException {
      // 忽略。
    }
  }

  static Future<Map<String, Object?>?> consumeInitialRoute() async {
    try {
      return await _channel.invokeMapMethod<String, Object?>(
        'consumeWidgetRoute',
      );
    } on MissingPluginException {
      return null;
    }
  }
}
