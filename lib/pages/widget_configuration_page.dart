import 'dart:async';
import 'dart:math' as math;

import 'package:anchored_menu/anchored_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/app_theme.dart';
import '../app/avatar_picker.dart';
import '../app/image_cropper.dart';
import '../app/app_lock.dart';
import '../app/common_widgets.dart';
import '../app/feedback.dart';
import '../app/haptics.dart';
import '../app/logging/app_logger.dart';
import '../app/native_widget_preview.dart';
import '../app/platform_bridge.dart';
import '../app/widgets/widget_catalog.dart';
import '../app/widgets/widget_instance_config.dart';
import '../local_storage/local_storage.dart';
import '../l10n/app_localizations.dart';
import 'sheets.dart';
import 'app_lock_page.dart';

/// 桌面实例配置页的入口。独立引擎、独立会话，**不构造 Controller、不读数据库**：
/// 账本列表由主应用推送，这里只做选择与保存。
///
/// 页面主题跟随系统：这个引擎不读应用的主题偏好（那是主应用的 KV 状态）。
/// 组件的深/浅色由实例自己的外观设置决定，与这里显示的选项一致。
///
/// 初始化本身必须**有界**：这是由桌面组件拉起的独立引擎，一旦卡在 `runApp`
/// 之前，用户看到的是配置页的空白窗口，表现和主应用「黑屏」一模一样。
Future<void> runWidgetConfiguration() async {
  WidgetsFlutterBinding.ensureInitialized();
  LocalKeyValueStore? store;
  try {
    store = await LocalKeyValueStore.create().timeout(
      const Duration(seconds: 5),
    );
  } on Object {
    // 读不到偏好就无法判断应用锁是否启用：下面会以「不可用页」收场，
    // 绝不绕过锁展示账本名称与预览。
    store = null;
  }
  final logger = store == null ? null : AppLogger.widgetConfiguration(store);
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    logger?.error(
      details.exceptionAsString(),
      source: 'flutter/widget-config',
      stackTrace: details.stack,
    );
    previousOnError?.call(details);
  };
  if (store == null) {
    runApp(const _WidgetConfigurationUnavailableApp());
    return;
  }
  final appLock = AppLockConfig.fromStorage(store.read(appLockStorageKey));
  // 独立引擎不构造 Controller：触感开关直接从同一份 KV 恢复，
  // 锁屏才与主应用一样遵守「关闭后不震动」（旧实现硬编码为始终开启）。
  VeriHaptics.enabled = store.read(VeriHaptics.storageKey) != 'false';
  String? locale;
  try {
    // 语言只是显示偏好：拿不到就跟随系统，不阻塞配置页。
    final value = await AppWidgetBridge.readWidgetLocale().timeout(
      const Duration(seconds: 3),
    );
    locale = value == null || value.trim().isEmpty ? null : value.trim();
  } on Object catch (error, stackTrace) {
    logger?.error(
      'Widget configuration locale unavailable',
      source: 'widgets',
      error: error,
      stackTrace: stackTrace,
    );
  }
  runApp(
    WidgetConfigurationApp(logger: logger, locale: locale, appLock: appLock),
  );
}

/// 读不到本机偏好时的兜底页（fail closed：不展示任何账本信息）。
class _WidgetConfigurationUnavailableApp extends StatelessWidget {
  const _WidgetConfigurationUnavailableApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildVeriFinTheme(Brightness.light),
      darkTheme: buildVeriFinTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: Builder(
        builder: (context) {
          final l10n = AppLocalizations.of(context);
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        l10n.widgetConfigurationFailed,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: SystemNavigator.pop,
                        child: Text(l10n.commonBack),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class WidgetConfigurationApp extends StatefulWidget {
  const WidgetConfigurationApp({
    super.key,
    this.logger,
    this.locale,
    this.appLock = const AppLockConfig.none(),
  });

  final AppLogger? logger;
  final String? locale;
  final AppLockConfig appLock;

  @override
  State<WidgetConfigurationApp> createState() => _WidgetConfigurationAppState();
}

class _WidgetConfigurationAppState extends State<WidgetConfigurationApp> {
  final _feedback = VeriFeedbackController();

  @override
  void dispose() {
    _feedback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rawLocale = widget.locale?.trim();
    final language = rawLocale == null || rawLocale.isEmpty
        ? null
        : rawLocale.split('_').first;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: language == null ? null : Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildVeriFinTheme(Brightness.light),
      darkTheme: buildVeriFinTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      builder: (context, child) =>
          VeriFeedbackHost(controller: _feedback, child: child!),
      home: _WidgetConfigurationLockGate(
        appLock: widget.appLock,
        child: WidgetConfigurationPage(logger: widget.logger),
      ),
    );
  }
}

class _WidgetConfigurationLockGate extends StatefulWidget {
  const _WidgetConfigurationLockGate({
    required this.appLock,
    required this.child,
  });

  final AppLockConfig appLock;
  final Widget child;

  @override
  State<_WidgetConfigurationLockGate> createState() =>
      _WidgetConfigurationLockGateState();
}

class _WidgetConfigurationLockGateState
    extends State<_WidgetConfigurationLockGate> {
  late bool _locked = widget.appLock.enabled;

  @override
  Widget build(BuildContext context) {
    if (!_locked) {
      return widget.child;
    }
    return AppLockScreen(
      config: widget.appLock,
      onUnlocked: () => setState(() => _locked = false),
    );
  }
}

class WidgetConfigurationPage extends StatefulWidget {
  const WidgetConfigurationPage({super.key, this.logger});

  final AppLogger? logger;

  @override
  State<WidgetConfigurationPage> createState() =>
      _WidgetConfigurationPageState();
}

class _WidgetConfigurationPageState extends State<WidgetConfigurationPage>
    with WidgetsBindingObserver {
  WidgetSetupSession? _session;
  String _bookId = '';
  WidgetAppearance _appearance = WidgetAppearance.fallback;
  int _opacity = 100;
  String _backgroundImage = '';
  bool _hideAmounts = false;
  WidgetTrendPeriod _trendDays = WidgetTrendPeriod.days30;
  WidgetBudgetMetric _budgetMetric = WidgetBudgetMetric.remaining;
  bool _loading = true, _failed = false, _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _saving) return;
    // 首次添加时配置页可能比主应用更早启动，账本列表还是空的。用户点「打开应用」
    // 创建完账本返回后，必须自动重读，否则只能取消重加。
    if (_failed || (_session?.books.isEmpty ?? true)) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final session = await WidgetSetupSession.load();
      if (!mounted) return;
      setState(() {
        _session = session;
        _failed = false;
        _bookId = session.config?.bookId ?? '';
        _appearance = session.config?.appearance ?? WidgetAppearance.fallback;
        _opacity = session.config?.opacity ?? 100;
        _backgroundImage = session.config?.backgroundImage ?? '';
        _hideAmounts = session.config?.hideAmounts ?? false;
        _trendDays = session.config?.trendDays ?? WidgetTrendPeriod.days30;
        _loading = false;
      });
    } on Object catch (error) {
      widget.logger?.error(
        'Widget configuration load failed',
        source: 'widgets',
        error: error,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _save() async {
    final session = _session;
    if (_saving || session == null || !_canSave(session)) return;
    setState(() => _saving = true);
    try {
      await session.save(
        WidgetInstanceConfig(
          bookId: _bookId,
          appearance: _appearance,
          surface: _preservedSurface,
          opacity: _opacity,
          hideAmounts: _hideAmounts,
          backgroundImage: _backgroundImage,
          trendDays: _trendDays,
          budgetMetric: _budgetMetric,
        ),
      );
      // 成功时由原生 finishWidgetConfiguration 关闭本页。
    } on Object catch (error) {
      widget.logger?.error(
        'Widget configuration save failed',
        source: 'widgets',
        error: error,
      );
      if (!mounted) return;
      setState(() => _saving = false);
      unawaited(
        VeriFeedbackHost.of(context).showMessage(
          message: AppLocalizations.of(context).saveFailed,
          tone: VeriFeedbackTone.error,
        ),
      );
    }
  }

  /// 账本必选：没有可选账本、或用户还没选账本时都不允许保存。
  bool _canSave(WidgetSetupSession session) =>
      session.books.isNotEmpty && session.books.containsKey(_bookId);

  /// 背板材质已不在配置页开放（v1.23.2 起）；旧实例重新配置时沿用原值，
  /// 否则用户只想换个账本，桌面外观却被悄悄改回默认。
  WidgetSurfaceStyle get _preservedSurface =>
      _session?.config?.surface ?? WidgetSurfaceStyle.defaultSurface;

  Future<void> _pickBackgroundImage(WidgetSetupSession session) async {
    final l = AppLocalizations.of(context);
    final rawImage = await pickRawImageDataUrl();
    if (rawImage == null || !mounted) return;
    final crop = await showImageCropper(
      context: context,
      imageDataUrl: rawImage,
      title: l.coverCropTitle,
      aspectRatio: session.template.aspectRatio,
    );
    if (crop == null || !mounted) return;
    final dataUrl = await runWithLoadingDialog<String?>(
      context: context,
      message: l.coverGenerating,
      task: () => cropImageDataUrl(
        sourceDataUrl: rawImage,
        targetWidth: 1200,
        targetHeight: (1200 / session.template.aspectRatio).round(),
        zoom: crop.zoom,
        offsetX: crop.offsetX,
        offsetY: crop.offsetY,
      ),
    );
    if (dataUrl != null && dataUrl.isNotEmpty && mounted) {
      setState(() => _backgroundImage = dataUrl);
    }
  }

  Future<void> _pickBook(WidgetSetupSession session) async {
    final selected = await showOptionSheet<String>(
      context: context,
      title: AppLocalizations.of(context).widgetBook,
      values: session.books.keys.toList(growable: false),
      // 未选账本时不标记任何一项：刻意不给「默认账本」，避免静默替用户决定。
      selected: _bookId,
      labelOf: (id) => session.books[id] ?? id,
    );
    if (selected != null && mounted && !_saving) {
      setState(() => _bookId = selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final session = _session;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        body: SafeArea(
          child: VeriPage(
            child: Column(
              children: <Widget>[
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                    children: <Widget>[
                      VeriHeader(
                        title: l.widgetConfigTitle,
                        subtitle: session?.template.name(l),
                        showBack: true,
                        onBack: _saving ? () {} : () => SystemNavigator.pop(),
                      ),
                      if (_loading)
                        const Center(child: CircularProgressIndicator())
                      else if (_failed || session == null)
                        Text(l.widgetConfigurationFailed)
                      else if (session.books.isEmpty)
                        _EmptyLedgerNotice(
                          onOpenApp: () => unawaited(AppWidgetBridge.openApp()),
                          onReload: () => unawaited(_load()),
                        )
                      else ...<Widget>[
                        _WidgetDraftPreview(
                          template: session.template,
                          widgetId: session.widgetId,
                          widthDp: session.widthDp,
                          heightDp: session.heightDp,
                          bookId: _bookId,
                          appearance: _appearance,
                          surface: _preservedSurface,
                          opacity: _opacity,
                          hideAmounts: _hideAmounts,
                          backgroundImage: _backgroundImage,
                          trendDays: _trendDays,
                          budgetMetric: _budgetMetric,
                        ),
                        const SizedBox(height: 20),
                        VeriCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          child: Column(
                            children: <Widget>[
                              SettingsRow(
                                key: const Key('widget_book'),
                                icon: Icons.account_balance_wallet_outlined,
                                title: l.widgetBook,
                                trailing: _bookId.isEmpty
                                    ? l.widgetBookPlaceholder
                                    : session.books[_bookId] ?? _bookId,
                                onTap: _saving
                                    ? null
                                    : () => _pickBook(session),
                              ),
                              const Divider(height: 1),
                              AnchoredMenuChoice<WidgetAppearance>(
                                values: WidgetAppearance.values,
                                selected: _appearance,
                                idOf: (value) =>
                                    'widget_appearance_${value.key}',
                                labelOf: (value) => value.label(l),
                                iconOf: (value) => switch (value) {
                                  WidgetAppearance.system =>
                                    Icons.brightness_auto,
                                  WidgetAppearance.light =>
                                    Icons.light_mode_outlined,
                                  WidgetAppearance.dark =>
                                    Icons.dark_mode_outlined,
                                },
                                onSelected: _saving
                                    ? (_) {}
                                    : (value) =>
                                          setState(() => _appearance = value),
                                semanticLabel: l.widgetAppearance,
                                builder: (context, openMenu, menuOpen) =>
                                    SettingsRow(
                                      key: const Key('widget_appearance'),
                                      icon: Icons.dark_mode_outlined,
                                      title: l.widgetAppearance,
                                      trailing: _appearance.label(l),
                                      trailingIcon: Icons.expand_more,
                                      onTap: _saving ? null : openMenu,
                                    ),
                              ),
                              const Divider(height: 1),
                              SettingsRow(
                                key: const Key('widget_background_image'),
                                icon: Icons.image_outlined,
                                title: l.widgetBackgroundImage,
                                trailing: _backgroundImage.isEmpty
                                    ? l.widgetBackgroundImageNone
                                    : l.widgetBackgroundImageSet,
                                trailingIcon: Icons.chevron_right,
                                onTap: _saving
                                    ? null
                                    : () => _pickBackgroundImage(session),
                              ),
                              if (_backgroundImage.isNotEmpty) ...<Widget>[
                                const Divider(height: 1),
                                SettingsRow(
                                  key: const Key(
                                    'widget_background_image_clear',
                                  ),
                                  icon: Icons.hide_image_outlined,
                                  title: l.widgetBackgroundImageClear,
                                  trailing: '',
                                  onTap: _saving
                                      ? null
                                      : () => setState(
                                          () => _backgroundImage = '',
                                        ),
                                ),
                              ],
                              const Divider(height: 1),
                              SettingsRow(
                                key: const Key('widget_opacity'),
                                icon: Icons.opacity,
                                title: l.widgetOpacity,
                                trailing: '$_opacity%',
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  0,
                                  14,
                                  6,
                                ),
                                child: Slider(
                                  key: const Key('widget_opacity_slider'),
                                  value: _opacity.toDouble(),
                                  min: 0,
                                  max: 100,
                                  divisions: 20,
                                  label: '$_opacity%',
                                  onChanged: _saving
                                      ? null
                                      : (value) => setState(
                                          () => _opacity = value.round(),
                                        ),
                                ),
                              ),
                              const Divider(height: 1),
                              CompactSwitchRow(
                                key: const Key('widget_hide_amounts'),
                                icon: Icons.visibility_off_outlined,
                                title: Text(l.widgetHideAmounts),
                                subtitle: Text(l.widgetHideAmountsDesc),
                                value: _hideAmounts,
                                onChanged: _saving
                                    ? null
                                    : (value) =>
                                          setState(() => _hideAmounts = value),
                              ),
                              if (session.template ==
                                  WidgetTemplate.budget) ...<Widget>[
                                const Divider(height: 1),
                                AnchoredMenuChoice<WidgetBudgetMetric>(
                                  values: WidgetBudgetMetric.values,
                                  selected: _budgetMetric,
                                  idOf: (value) => 'widget_budget_${value.key}',
                                  labelOf: (value) => value.label(l),
                                  onSelected: _saving
                                      ? (_) {}
                                      : (value) => setState(
                                          () => _budgetMetric = value,
                                        ),
                                  semanticLabel: l.widgetBudgetMetric,
                                  builder: (context, openMenu, menuOpen) =>
                                      SettingsRow(
                                        key: const Key('widget_budget_metric'),
                                        icon: Icons.savings_outlined,
                                        title: l.widgetBudgetMetric,
                                        trailing: _budgetMetric.label(l),
                                        trailingIcon: Icons.expand_more,
                                        onTap: _saving ? null : openMenu,
                                      ),
                                ),
                              ],
                              if (session.template ==
                                  WidgetTemplate.trend) ...<Widget>[
                                const Divider(height: 1),
                                AnchoredMenuChoice<WidgetTrendPeriod>(
                                  values: WidgetTrendPeriod.values,
                                  selected: _trendDays,
                                  idOf: (value) => 'widget_trend_${value.days}',
                                  labelOf: (value) => value.label(l),
                                  onSelected: _saving
                                      ? (_) {}
                                      : (value) =>
                                            setState(() => _trendDays = value),
                                  semanticLabel: l.widgetTrendPeriod,
                                  builder: (context, openMenu, menuOpen) =>
                                      SettingsRow(
                                        key: const Key('widget_trend_period'),
                                        icon: Icons.date_range_outlined,
                                        title: l.widgetTrendPeriod,
                                        trailing: _trendDays.label(l),
                                        trailingIcon: Icons.expand_more,
                                        onTap: _saving ? null : openMenu,
                                      ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!_loading &&
                    !_failed &&
                    session != null &&
                    session.books.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const Key('widget_save'),
                            onPressed: _saving || !_canSave(session)
                                ? null
                                : _save,
                            child: _saving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(),
                                  )
                                : Text(l.widgetSaveConfig),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l.widgetConfigCancelHint,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 草稿预览：未选账本时用样例态，选了就显示该账本的真实数据与所选外观。
class _WidgetDraftPreview extends StatelessWidget {
  const _WidgetDraftPreview({
    required this.template,
    required this.widgetId,
    required this.widthDp,
    required this.heightDp,
    required this.bookId,
    required this.appearance,
    required this.surface,
    required this.opacity,
    required this.hideAmounts,
    required this.backgroundImage,
    required this.trendDays,
    required this.budgetMetric,
  });

  final WidgetTemplate template;
  final int widgetId;
  final int widthDp;
  final int heightDp;
  final String bookId;
  final WidgetAppearance appearance;
  final WidgetSurfaceStyle surface;
  final int opacity;
  final bool hideAmounts;
  final String backgroundImage;
  final WidgetTrendPeriod trendDays;
  final WidgetBudgetMetric budgetMetric;

  /// 预览面板四周的留白：卡片不再贴到示例背景的边缘。
  static const double _panelPadding = 16;

  /// 预览里卡片的最大宽度。4×2 是双列宽组件，限制到 320dp，避免一张卡片占满面板；
  /// 2×1 稍宽、2×2 保持桌面观感。面板可用宽度不足时按可用宽度等比缩小。
  double get _maxCardWidth => switch (template) {
    WidgetTemplate.trend => 320,
    WidgetTemplate.quickEntry => 200,
    WidgetTemplate.budget || WidgetTemplate.netWorth => 180,
  };

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 按实例真实落格比例缩放，而不是固定 180×180。2×2 在手机上通常是
        // 130×220dp 的高矩形，预览必须和桌面同比例才不会被误认为“大小不对”。
        final available = math.max(
          100.0,
          constraints.maxWidth - _panelPadding * 2,
        );
        final width = math
            .min(_maxCardWidth, available)
            .round()
            .clamp(100, 560);
        final ratio = heightDp / widthDp;
        final height = (width * ratio).round().clamp(56, 400);
        final preview = NativeWidgetPreview(
          key: const Key('widget_draft_preview'),
          template: template.key,
          widgetId: widgetId,
          width: width,
          height: height,
          bookId: bookId,
          appearance: appearance,
          surface: surface.key,
          opacity: opacity,
          hideAmounts: hideAmounts,
          backgroundImage: backgroundImage,
          trendDays: trendDays.days,
          budgetMetric: budgetMetric.key,
          sample: bookId.isEmpty,
          semanticLabel: AppLocalizations.of(context).widgetPreview,
        );
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            key: const Key('widget_preview_panel'),
            width: constraints.maxWidth,
            height: height + _panelPadding * 2,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                // 内置示例背景：不弹权限、不放按钮，直接展示组件在图片上的透明度。
                Image.asset(
                  'assets/widgets/widget_preview_background.jpg',
                  fit: BoxFit.cover,
                  cacheWidth: 1440,
                  excludeFromSemantics: true,
                ),
                ColoredBox(
                  color: Theme.of(
                    context,
                  ).colorScheme.scrim.withValues(alpha: 0.16),
                ),
                // 四周留白 + 居中：大卡片先被缩到 [_maxCardWidth]，再和边缘保持距离。
                Padding(
                  padding: const EdgeInsets.all(_panelPadding),
                  child: Center(child: preview),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 应用从未推送过账本（全新安装、还没打开过应用）时的兜底：给出去向，
/// 而不是留下一个无法保存的空表单。
class _EmptyLedgerNotice extends StatelessWidget {
  const _EmptyLedgerNotice({required this.onOpenApp, required this.onReload});

  final VoidCallback onOpenApp;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 12),
        Text(l.widgetNoLedgerYet),
        const SizedBox(height: 16),
        OutlinedButton(
          key: const Key('widget_open_app'),
          onPressed: onOpenApp,
          child: Text(l.widgetOpenApp),
        ),
        TextButton(
          key: const Key('widget_reload_books'),
          onPressed: onReload,
          child: Text(l.widgetReloadBooks),
        ),
      ],
    );
  }
}
