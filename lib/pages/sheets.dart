import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:month_picker_dialog/month_picker_dialog.dart' as month_picker;

import '../app/app_theme.dart';
import '../app/ai/ai_model_catalog.dart';
import '../app/common_widgets.dart';
import '../app/currency_catalog.dart';
import '../app/currency_math.dart';
import '../app/icon_catalog.dart';
import '../app/entry_sheets.dart';
import '../app/feedback.dart';
import '../app/haptics.dart';
import '../app/ledger_math.dart';
import '../app/models.dart';
import '../app/money.dart';
import '../app/net_security.dart';
import '../app/veri_fin_controller.dart';
import '../app/veri_fin_scope.dart';
import '../l10n/app_localizations.dart';
import 'account_icon_picker.dart';
import 'ai_model_picker.dart';
import 'ai_provider_picker.dart';

/// 统一的底部弹层外壳：实色表面 + 顶部圆角 + 内置拖拽把手。
Future<T?> showVeriModalSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool? showDragHandle,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  Color? backgroundColor,
  ShapeBorder? shape,
}) => showModalBottomSheet<T>(
  context: context,
  // 拖拽把手在内容内部渲染（见下方 Column），与弹层表面成一体。
  showDragHandle: false,
  isScrollControlled: isScrollControlled,
  useSafeArea: useSafeArea,
  backgroundColor: backgroundColor,
  shape: shape,
  builder: (context) => Material(
    // 底部弹窗只圆顶部两个角，左下/右下保持直角，避免方块机上观感怪异。
    borderRadius: BorderRadius.vertical(top: Radius.circular(veriRadiusXl)),
    clipBehavior: Clip.antiAlias,
    color: backgroundColor,
    child: Stack(
      alignment: Alignment.topCenter,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(
            top: showDragHandle == true ? _VeriSheetDragHandle.height : 0,
          ),
          child: builder(context),
        ),
        if (showDragHandle == true)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _VeriSheetDragHandle(),
          ),
      ],
    ),
  ),
);

/// 底部弹窗内嵌的拖拽把手：与内容连成一体。
class _VeriSheetDragHandle extends StatelessWidget {
  const _VeriSheetDragHandle();

  /// 把手占用的垂直高度（含上下留白），内容区据此在顶部让位。
  static const double height = 24;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return SizedBox(
      height: height,
      child: Center(
        child: Container(
          width: 32,
          height: 4,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

/// 主题色编辑器：使用 HSV 三轴和 HEX 输入，不引入第三方颜色选择器依赖。
Future<Color?> showThemeColorPickerSheet({
  required BuildContext context,
  required Color initialColor,
}) => showVeriModalSheet<Color>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => _ThemeColorPickerSheet(initialColor: initialColor),
);

class _ThemeColorPickerSheet extends StatefulWidget {
  const _ThemeColorPickerSheet({required this.initialColor});

  final Color initialColor;

  @override
  State<_ThemeColorPickerSheet> createState() => _ThemeColorPickerSheetState();
}

class _ThemeColorPickerSheetState extends State<_ThemeColorPickerSheet> {
  late HSVColor _hsv;
  late final TextEditingController _hexController;
  bool _hexHasError = false;

  Color get _color => _hsv.toColor();

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor.withAlpha(255));
    _hexController = TextEditingController(text: _hexFor(_color));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  void _setHsv(HSVColor value) {
    setState(() {
      _hsv = value;
      _hexHasError = false;
      _hexController.text = _hexFor(_color);
      _hexController.selection = TextSelection.collapsed(
        offset: _hexController.text.length,
      );
    });
  }

  void _onHexChanged(String value) {
    final parsed = _parseHex(value);
    setState(() => _hexHasError = parsed == null);
    if (parsed == null) return;
    setState(() => _hsv = HSVColor.fromColor(parsed));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selectedColor = _color;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.themeColorPickerTitle,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            Container(
              height: 72,
              decoration: BoxDecoration(
                color: selectedColor,
                borderRadius: BorderRadius.circular(veriRadiusLg),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    l10n.themeColorEffectivePrimary,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: selectedColor.computeLuminance() > 0.48
                          ? Colors.black
                          : Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _hexFor(selectedColor),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: selectedColor.computeLuminance() > 0.48
                          ? Colors.black
                          : Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _hexController,
              textCapitalization: TextCapitalization.characters,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(
                labelText: l10n.themeColorHex,
                errorText: _hexHasError ? '#RRGGBB' : null,
                prefixText: _hexController.text.startsWith('#') ? null : '#',
              ),
              onChanged: _onHexChanged,
            ),
            const SizedBox(height: 8),
            _ColorSliderRow(
              label: l10n.themeColorHue,
              value: _hsv.hue,
              max: 360,
              activeColor: selectedColor,
              onChanged: (value) => _setHsv(_hsv.withHue(value)),
            ),
            _ColorSliderRow(
              label: l10n.themeColorSaturation,
              value: _hsv.saturation,
              max: 1,
              activeColor: selectedColor,
              onChanged: (value) => _setHsv(_hsv.withSaturation(value)),
            ),
            _ColorSliderRow(
              label: l10n.themeColorBrightness,
              value: _hsv.value,
              max: 1,
              activeColor: selectedColor,
              onChanged: (value) => _setHsv(_hsv.withValue(value)),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.commonCancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _hexHasError
                      ? null
                      : () {
                          VeriHaptics.tick();
                          Navigator.of(context).pop(_color);
                        },
                  child: Text(l10n.commonConfirm),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorSliderRow extends StatelessWidget {
  const _ColorSliderRow({
    required this.label,
    required this.value,
    required this.max,
    required this.activeColor,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final Color activeColor;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 72,
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        Expanded(
          child: Slider(
            value: value,
            max: max,
            activeColor: activeColor,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

String _hexFor(Color color) =>
    '#${_colorByte(color.r).toRadixString(16).padLeft(2, '0')}'
            '${_colorByte(color.g).toRadixString(16).padLeft(2, '0')}'
            '${_colorByte(color.b).toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();

int _colorByte(double channel) => (channel * 255).round().clamp(0, 255);

Color? _parseHex(String value) {
  final normalized = value.trim().replaceFirst('#', '');
  if (normalized.length != 6 && normalized.length != 8) return null;
  final raw = int.tryParse(normalized, radix: 16);
  if (raw == null) return null;
  final argb = normalized.length == 6 ? 0xFF000000 | raw : raw;
  if ((argb >>> 24) != 0xFF) return null;
  return Color(argb);
}

/// 若 [url] 会以明文 http 把凭证发往公网主机，弹确认对话框让用户知情后再继续；
/// 非风险地址（https / 本机 / 内网）直接返回 true。用户取消返回 false。
Future<bool> confirmCleartextIfRisky(BuildContext context, String url) async {
  if (!isCleartextCredentialRisk(url)) return true;
  final l10n = AppLocalizations.of(context);
  return showVeriConfirmDialog(
    context,
    title: l10n.cleartextWarnTitle,
    message: l10n.cleartextWarnBody,
    confirmLabel: l10n.cleartextWarnContinue,
  );
}

/// 通用单选底部弹窗。[sectionOf] 非空时按其返回的分区标题给选项加小标题分组
/// （相邻同分区归为一组、分区变化处插入小标题），供筛选场景把「快捷项」与
/// 「具体项」分区展示（如标签筛选的「快捷筛选 / 标签」两组）。
Future<T?> showOptionSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> values,
  required T selected,
  required String Function(T value) labelOf,
  bool showSelectedMarker = true,
  String Function(T value)? sectionOf,
}) {
  return showVeriModalSheet<T>(
    context: context,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(veriRadiusLg)),
    ),
    builder: (context) {
      final maxHeight = MediaQuery.sizeOf(context).height * 0.72;
      final headerColor = Theme.of(context).colorScheme.onSurfaceVariant;
      final children = <Widget>[];
      String? currentSection;
      for (final value in values) {
        if (sectionOf != null) {
          final section = sectionOf(value);
          if (section != currentSection) {
            currentSection = section;
            children.add(
              Padding(
                padding: EdgeInsets.only(
                  left: 10,
                  right: 10,
                  top: children.isEmpty ? 2 : 12,
                  bottom: 4,
                ),
                child: Text(
                  section,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: headerColor,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            );
          }
        }
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: showSelectedMarker && value == selected
                  ? Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(veriRadiusSm),
              child: ListTile(
                minTileHeight: 44,
                dense: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(veriRadiusSm),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                title: Text(
                  labelOf(value),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: showSelectedMarker && value == selected
                        ? FontWeight.w800
                        : FontWeight.w600,
                  ),
                ),
                trailing: showSelectedMarker && value == selected
                    ? Icon(
                        Icons.check,
                        color: Theme.of(context).colorScheme.primary,
                        size: 18,
                      )
                    : null,
                onTap: () {
                  VeriHaptics.tick();
                  Navigator.of(context).pop(value);
                },
              ),
            ),
          ),
        );
      }
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(child: ListView(shrinkWrap: true, children: children)),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// 可搜索的离线 ISO 4217 法定货币选择器。列表按常用币种、调用方提供的
/// [preferredCodes] 与代码顺序排列；取消返回 null。
Future<CurrencyDefinition?> showCurrencyPickerSheet({
  required BuildContext context,
  required String title,
  String? selectedCode,
  Iterable<String> preferredCodes = const <String>[],
  Iterable<String> excludedCodes = const <String>[],
}) {
  return showVeriModalSheet<CurrencyDefinition>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(veriRadiusLg)),
    ),
    builder: (context) => _CurrencyPickerSheet(
      title: title,
      selectedCode: selectedCode?.toUpperCase(),
      preferredCodes: preferredCodes.map((code) => code.toUpperCase()).toList(),
      excludedCodes: excludedCodes.map((code) => code.toUpperCase()).toSet(),
    ),
  );
}

class _CurrencyPickerSheet extends StatefulWidget {
  const _CurrencyPickerSheet({
    required this.title,
    required this.selectedCode,
    required this.preferredCodes,
    required this.excludedCodes,
  });

  final String title;
  final String? selectedCode;
  final List<String> preferredCodes;
  final Set<String> excludedCodes;

  @override
  State<_CurrencyPickerSheet> createState() => _CurrencyPickerSheetState();
}

class _CurrencyPickerSheetState extends State<_CurrencyPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<CurrencyDefinition> get _currencies {
    final result = CurrencyCatalog.search(
      _query,
    ).where((item) => !widget.excludedCodes.contains(item.code)).toList();
    if (_query.trim().isNotEmpty || widget.preferredCodes.isEmpty) {
      return result;
    }
    final preferredRank = <String, int>{
      for (final item in widget.preferredCodes.indexed) item.$2: item.$1,
    };
    result.sort((a, b) {
      final aRank = preferredRank[a.code];
      final bRank = preferredRank[b.code];
      if (aRank != null || bRank != null) {
        return (aRank ?? preferredRank.length).compareTo(
          bRank ?? preferredRank.length,
        );
      }
      final aCommon = CurrencyCatalog.commonCodes.indexOf(a.code);
      final bCommon = CurrencyCatalog.commonCodes.indexOf(b.code);
      if (aCommon != -1 || bCommon != -1) {
        return (aCommon == -1 ? CurrencyCatalog.commonCodes.length : aCommon)
            .compareTo(
              bCommon == -1 ? CurrencyCatalog.commonCodes.length : bCommon,
            );
      }
      return a.code.compareTo(b.code);
    });
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final localeName = Localizations.localeOf(context).toLanguageTag();
    final currencies = _currencies;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          14,
          14,
          14,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.76,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                widget.title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('currency_search_field'),
                controller: _searchController,
                autofocus: false,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l10n.currencySearchHint,
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: l10n.commonClear,
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: currencies.isEmpty
                    ? EmptyState(
                        icon: Icons.search_off,
                        title: l10n.currencySearchEmpty,
                        description: l10n.currencySearchEmptyDesc,
                      )
                    : ListView.separated(
                        itemCount: currencies.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final currency = currencies[index];
                          final selected = currency.code == widget.selectedCode;
                          return ListTile(
                            key: Key('currency_option_${currency.code}'),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            leading: SizedBox(
                              width: 48,
                              child: Text(
                                currency.code,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            title: Text(currency.nameForLocale(localeName)),
                            subtitle: Text(
                              l10n.currencyPickerMeta(
                                currency.symbol,
                                currency.minorUnit,
                              ),
                            ),
                            trailing: selected
                                ? Icon(
                                    Icons.check_circle,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  )
                                : null,
                            onTap: () {
                              VeriHaptics.tick();
                              Navigator.of(context).pop(currency);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 新建账本表单，同时收集名称与本位币。
Future<({String name, String currencyCode})?> showLedgerBookEditorSheet({
  required BuildContext context,
  required String initialCurrencyCode,
}) {
  return showVeriModalSheet<({String name, String currencyCode})>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) =>
        _LedgerBookEditorSheet(initialCurrencyCode: initialCurrencyCode),
  );
}

class _LedgerBookEditorSheet extends StatefulWidget {
  const _LedgerBookEditorSheet({required this.initialCurrencyCode});

  final String initialCurrencyCode;

  @override
  State<_LedgerBookEditorSheet> createState() => _LedgerBookEditorSheetState();
}

class _LedgerBookEditorSheetState extends State<_LedgerBookEditorSheet> {
  final TextEditingController _nameController = TextEditingController();
  late String _currencyCode = widget.initialCurrencyCode;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_handleChanged);
  }

  @override
  void dispose() {
    _nameController
      ..removeListener(_handleChanged)
      ..dispose();
    super.dispose();
  }

  void _handleChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final currency = CurrencyCatalog.require(_currencyCode);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          14,
          14,
          14,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              l10n.bookAdd,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('ledger_book_name_field'),
              controller: _nameController,
              autofocus: true,
              decoration: InputDecoration(labelText: l10n.bookNameLabel),
            ),
            const SizedBox(height: 10),
            SelectField(
              label: l10n.ledgerBaseCurrency,
              value:
                  '${currency.code} · ${currency.nameForLocale(Localizations.localeOf(context).toLanguageTag())}',
              icon: Icons.currency_exchange,
              onTap: _pickCurrency,
            ),
            const SizedBox(height: 6),
            Text(
              l10n.ledgerBaseCurrencyDesc,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('ledger_book_save_button'),
                onPressed: _nameController.text.trim().isEmpty
                    ? null
                    : () => Navigator.of(context).pop((
                        name: _nameController.text.trim(),
                        currencyCode: _currencyCode,
                      )),
                child: Text(l10n.commonConfirm),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCurrency() async {
    final selected = await showCurrencyPickerSheet(
      context: context,
      title: AppLocalizations.of(context).selectBaseCurrency,
      selectedCode: _currencyCode,
    );
    if (selected != null && mounted) {
      setState(() => _currencyCode = selected.code);
    }
  }
}

enum _LegacyCurrencyAction { confirmCurrent, chooseAnother }

/// 旧单币种账本的一次性确认流程。返回 true 表示账本已完成确认；取消或失败返回 false。
Future<bool> confirmLegacyLedgerCurrency({
  required BuildContext context,
  required LedgerBook book,
}) async {
  if (book.currencySetupStatus == CurrencySetupStatus.confirmed) return true;
  final l10n = AppLocalizations.of(context);
  final action = await showOptionSheet<_LegacyCurrencyAction>(
    context: context,
    title: l10n.legacyCurrencySetupTitle,
    values: _LegacyCurrencyAction.values,
    selected: _LegacyCurrencyAction.confirmCurrent,
    showSelectedMarker: false,
    labelOf: (value) => switch (value) {
      _LegacyCurrencyAction.confirmCurrent => l10n.legacyCurrencyConfirmCurrent(
        book.baseCurrencyCode,
      ),
      _LegacyCurrencyAction.chooseAnother => l10n.legacyCurrencyChooseAnother,
    },
  );
  if (!context.mounted || action == null) return false;

  var code = book.baseCurrencyCode;
  if (action == _LegacyCurrencyAction.chooseAnother) {
    final selected = await showCurrencyPickerSheet(
      context: context,
      title: l10n.selectBaseCurrency,
      selectedCode: code,
    );
    if (!context.mounted || selected == null) return false;
    code = selected.code;
  }

  final controller = VeriFinScope.of(context);
  final impact = controller.currencyReinterpretImpact(book.id);
  final confirmed = await showVeriConfirmDialog(
    context,
    title: l10n.legacyCurrencyConfirmTitle(code),
    message: l10n.legacyCurrencyConfirmMessage(
      impact.accounts,
      impact.entries,
      impact.recurringRules,
      impact.budgetSettings,
      code,
    ),
    confirmLabel: l10n.legacyCurrencyApply,
  );
  if (!context.mounted || !confirmed) return false;
  final saved = await controller.reinterpretLegacyLedgerBookCurrency(
    book.id,
    code,
  );
  if (!context.mounted) return saved;
  unawaited(
    VeriFeedbackHost.of(context).showMessage(
      message: saved ? l10n.legacyCurrencySaved(code) : l10n.saveFailed,
      tone: saved ? VeriFeedbackTone.success : VeriFeedbackTone.error,
      duration: saved
          ? VeriFeedbackDuration.standard
          : VeriFeedbackDuration.long,
      priority: saved ? VeriFeedbackPriority.normal : VeriFeedbackPriority.high,
      dedupeKey: saved ? null : 'legacy-currency-save',
    ),
  );
  return saved;
}

enum _BudgetOverrideAction { edit, clear }

/// 总预算的单期覆盖入口。默认值在预算设置页管理；此处只修改或清除所选键月的
/// 覆盖值。自然月显示「本月」，自定义预算周期显示「本期」。
Future<void> showMonthlyBudgetOverrideSheet({
  required BuildContext context,
  required DateTime month,
}) async {
  final controller = VeriFinScope.of(context);
  await _showBudgetOverrideSheet(
    context: context,
    month: month,
    subject: AppLocalizations.of(context).budgetTitle,
    isOverride: controller.monthlyBudgetIsOverride(month),
    defaultBudget: controller.defaultMonthlyBudget,
    currentBudget: controller.monthlyBudget(month),
    setOverride: (amount) => controller.setMonthlyBudget(month, amount),
    clearOverride: () => controller.clearMonthlyBudgetOverride(month),
  );
}

/// 总预算与分类预算共用的单期覆盖流程，统一动作菜单、周期文案和数字键盘。
Future<void> _showBudgetOverrideSheet({
  required BuildContext context,
  required DateTime month,
  required String subject,
  required bool isOverride,
  required int defaultBudget,
  required int currentBudget,
  required ValueChanged<int> setOverride,
  required VoidCallback clearOverride,
}) async {
  final controller = VeriFinScope.of(context);
  final l10n = AppLocalizations.of(context);
  final customPeriod = controller.budgetCycleIsCustom;
  final scope = customPeriod
      ? l10n.budgetOverrideScopePeriod
      : l10n.budgetOverrideScopeMonth;
  final window = controller.budgetWindow(month);
  final periodLabel = customPeriod
      ? l10n.budgetCycleRange(window.start, window.end)
      : l10n.yearMonth(month);
  final actions = <_BudgetOverrideAction>[
    _BudgetOverrideAction.edit,
    if (isOverride) _BudgetOverrideAction.clear,
  ];

  final action = await showOptionSheet<_BudgetOverrideAction>(
    context: context,
    title: l10n.budgetOverrideSheetTitle(subject, periodLabel),
    values: actions,
    selected: _BudgetOverrideAction.edit,
    showSelectedMarker: false,
    labelOf: (value) => switch (value) {
      _BudgetOverrideAction.edit =>
        isOverride
            ? l10n.budgetOverrideAdjustAmount(scope)
            : l10n.budgetOverrideSetAmount(scope),
      _BudgetOverrideAction.clear =>
        defaultBudget > 0
            ? l10n.budgetOverrideRestore(formatAmount(defaultBudget))
            : l10n.budgetOverrideClear(scope),
    },
  );
  if (!context.mounted || action == null) {
    return;
  }
  if (action == _BudgetOverrideAction.clear) {
    clearOverride();
    return;
  }

  final amount = await showAmountPadSheet(
    context,
    title: l10n.budgetOverrideAmountTitle(scope),
    initialAmount: currentBudget > 0 ? currentBudget : null,
    allowZero: true,
    currencyCode: VeriFinScope.of(context).activeBook.baseCurrencyCode,
  );
  if (amount != null && context.mounted) {
    setOverride(amount);
  }
}

/// 数字键盘弹窗:统一的金额输入入口(四则算式 + 结果预览)。触感由组件内部经
/// `VeriHaptics` 统一发送,调用方不用手传。返回所输金额;取消返回 null。
/// [allowNegative] 允许负数,[allowZero] 允许 0(如清除预算 / 手续费)。
Future<double?> showNumberPadSheet(
  BuildContext context, {
  required String title,
  double? initialAmount,
  bool allowNegative = false,
  bool allowZero = false,
  double? maxAmount,
  int? maxFractionDigits,
  String? currencyCode,
  bool showTitle = true,
}) {
  final resolvedFractionDigits =
      maxFractionDigits ??
      (currencyCode == null
          ? 2
          : CurrencyCatalog.require(currencyCode).minorUnit);
  return showVeriModalSheet<double>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => NumberPadSheet(
      title: title,
      initialAmount: initialAmount,
      allowNegative: allowNegative,
      allowZero: allowZero,
      maxAmount: maxAmount,
      maxFractionDigits: resolvedFractionDigits,
      currencyCode: currencyCode,
      layout: VeriFinScope.of(context).numberPadLayout,
      showTitle: showTitle,
    ),
  );
}

/// 金额输入弹窗：数字键盘的统一金额入口。入参与返回值都是 **minor unit 整数**；
/// 键盘内部仍用主单位文本展示与编辑，只在边界换算一次。
Future<int?> showAmountPadSheet(
  BuildContext context, {
  required String title,
  required String currencyCode,
  int? initialAmount,
  int? maxAmount,
  bool allowNegative = false,
  bool allowZero = false,
  bool showTitle = true,
}) async {
  final major = await showNumberPadSheet(
    context,
    title: title,
    initialAmount: initialAmount == null
        ? null
        : majorUnitsFromMinor(initialAmount, currencyCode),
    maxAmount: maxAmount == null
        ? null
        : majorUnitsFromMinor(maxAmount, currencyCode),
    allowNegative: allowNegative,
    allowZero: allowZero,
    currencyCode: currencyCode,
    showTitle: showTitle,
  );
  if (major == null) {
    return null;
  }
  return minorUnitsFromMajor(major, currencyCode);
}

/// 多级分类选择弹窗:统一的分类选择入口(带图标、可折叠父子层级)。返回所选分类
/// id;取消返回 null。[allLabel] 非空时顶部加「全部」项(筛选用)→ 返回
/// [categoryPickerAll];[topLevelLabel] 非空时加「移到顶级」→ 返回
/// [categoryPickerTopLevel]。[categories] 由调用方按类型过滤后传入(筛选场景可传全部)。
Future<String?> showCategoryPickerSheet(
  BuildContext context, {
  required List<Category> categories,
  required String selectedId,
  String? title,
  String? topLevelLabel,
  String? allLabel,
}) {
  return showVeriModalSheet<String>(
    context: context,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(veriRadiusLg)),
    ),
    builder: (_) => CategoryPickerSheet(
      categories: categories,
      selectedId: selectedId,
      title: title,
      topLevelLabel: topLevelLabel,
      allLabel: allLabel,
    ),
  );
}

/// 选「全部账户」（筛选场景）时返回的哨兵 [Account]，其 id 为 [accountPickerAllId]。
const String accountPickerAllId = '__account_picker_all__';
const Account _accountPickerAllSentinel = Account(
  id: accountPickerAllId,
  bookId: '',
  name: '',
  type: AccountType.cash,
  groupId: null,
  initialBalance: 0,
  iconCode: 'wallet',
  note: '',
  includeInAssets: false,
  hidden: false,
);

/// 账户选择弹窗:与资产页账户列表一致,展示账户图标、名称(含卡号后四位)和余额,并
/// **按当前资产视图模式分区**（类型视图→按账户类型；分组视图→按用户分组+未分组），
/// 分区顺序与区内账户顺序都与资产页一致。返回所选账户；用户取消返回 null。
/// 传入 [noneLabel] 时，列表顶部额外提供「无账户」选项，选它返回 id 为空串的
/// 哨兵 [Account]（调用方用 `selected.id.isEmpty` 判别「只记金额、不计入账户」）。
/// 传入 [allLabel] 时（筛选场景），列首额外提供「全部」项，选它返回 id 为
/// [accountPickerAllId] 的哨兵 [Account]（调用方用 `selected.id == accountPickerAllId` 判别）。
Future<Account?> showAccountPickerSheet({
  required BuildContext context,
  required String title,
  required List<Account> accounts,
  required String? selectedId,
  required int Function(Account account) balanceOf,
  String? noneLabel,
  String? noneHint,
  String? allLabel,
}) {
  return showVeriModalSheet<Account>(
    context: context,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(veriRadiusLg)),
    ),
    builder: (context) {
      final controller = VeriFinScope.of(context);
      final l10n = AppLocalizations.of(context);
      final sections = _accountPickerSections(controller, l10n, accounts);
      final headerColor = Theme.of(context).colorScheme.onSurfaceVariant;
      final maxHeight = MediaQuery.sizeOf(context).height * 0.72;

      final children = <Widget>[];
      if (noneLabel != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _NoneAccountRow(
              label: noneLabel,
              hint: noneHint,
              selected: (selectedId ?? '').isEmpty,
            ),
          ),
        );
      }
      if (allLabel != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _AllAccountsRow(
              label: allLabel,
              selected: selectedId == accountPickerAllId,
            ),
          ),
        );
      }
      for (var s = 0; s < sections.length; s++) {
        final section = sections[s];
        children.add(
          Padding(
            padding: EdgeInsets.only(
              left: 10,
              right: 10,
              top: s == 0 && children.isEmpty ? 2 : 12,
              bottom: 4,
            ),
            child: Text(
              section.title,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: headerColor,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
        );
        for (final account in section.accounts) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _AccountPickerRow(
                account: account,
                balance: balanceOf(account),
                selected: account.id == selectedId,
              ),
            ),
          );
        }
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(child: ListView(shrinkWrap: true, children: children)),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// 账户选择器分区：按当前资产视图模式（类型/分组）把 [accounts] 分区并排序，顺序与
/// 资产页完全一致——复用 controller 的 `sortedAssetSections` / `sortedAccountsForAssetSection`
/// （这两处排序偏好随备份还原，见导出的 `assetAccountOrders`/`assetSectionOrders`）。空区剔除。
List<({String title, List<Account> accounts})> _accountPickerSections(
  VeriFinController controller,
  AppLocalizations l10n,
  List<Account> accounts,
) {
  final mode = controller.assetAccountViewMode;
  final result = <({String title, List<Account> accounts})>[];
  if (mode == AssetAccountViewMode.group) {
    final ordered = controller.sortedAssetSections<AccountGroup>(
      mode: mode,
      sections: <AccountGroup>[
        ...controller.accountGroups,
        AccountGroup(
          id: ungroupedAccountGroupId,
          bookId: controller.activeBook.id,
          name: l10n.assetsUngrouped,
          sortOrder: 999,
        ),
      ],
      idOf: (group) => group.id,
    );
    for (final group in ordered) {
      final inGroup = controller.sortedAccountsForAssetSection(
        mode: mode,
        sectionId: group.id,
        accounts: accounts.where(
          (account) => (account.groupId ?? ungroupedAccountGroupId) == group.id,
        ),
      );
      if (inGroup.isNotEmpty) {
        result.add((title: group.name, accounts: inGroup));
      }
    }
  } else {
    final ordered = controller.sortedAssetSections<AccountType>(
      mode: mode,
      sections: AccountType.values,
      idOf: (type) => type.name,
    );
    for (final type in ordered) {
      final inType = controller.sortedAccountsForAssetSection(
        mode: mode,
        sectionId: type.name,
        accounts: accounts.where((account) => account.type == type),
      );
      if (inType.isNotEmpty) {
        result.add((title: type.label(l10n), accounts: inType));
      }
    }
  }
  return result;
}

class _AccountPickerRow extends StatelessWidget {
  const _AccountPickerRow({
    required this.account,
    required this.balance,
    required this.selected,
  });

  final Account account;
  final int balance;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(veriRadiusSm),
      child: ListTile(
        minTileHeight: 48,
        dense: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(veriRadiusSm),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        leading: AccountIconBox(iconCode: account.iconCode, size: 32),
        title: Text.rich(
          TextSpan(
            text: account.name,
            children: <TextSpan>[
              if (account.cardLast4.isNotEmpty &&
                  account.type.supportsCardLast4)
                TextSpan(
                  text: ' (${account.cardLast4})',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.42),
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              formatUserMoney(balance, account.currencyCode),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: accountBalanceColor(context, account, balance),
                fontWeight: FontWeight.w800,
              ),
            ),
            if (selected) ...<Widget>[
              const SizedBox(width: 6),
              Icon(
                Icons.check,
                color: Theme.of(context).colorScheme.primary,
                size: 18,
              ),
            ],
          ],
        ),
        onTap: () {
          VeriHaptics.tick();
          Navigator.of(context).pop(account);
        },
      ),
    );
  }
}

/// 「无账户」选项：选它记一笔纯金额、不计入任何账户余额。返回 id 为空的哨兵账户。
class _NoneAccountRow extends StatelessWidget {
  const _NoneAccountRow({
    required this.label,
    required this.hint,
    required this.selected,
  });

  final String label;
  final String? hint;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(veriRadiusSm),
      child: ListTile(
        minTileHeight: 48,
        dense: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(veriRadiusSm),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        leading: VeriIconBox(
          icon: Icons.money_off_csred_outlined,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
          size: 32,
        ),
        title: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        subtitle: hint == null
            ? null
            : Text(
                hint!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
        trailing: selected
            ? Icon(
                Icons.check,
                color: Theme.of(context).colorScheme.primary,
                size: 18,
              )
            : null,
        onTap: () {
          VeriHaptics.tick();
          Navigator.of(context).pop(
            const Account(
              id: '',
              bookId: '',
              name: '',
              type: AccountType.cash,
              groupId: null,
              initialBalance: 0,
              iconCode: 'wallet',
              note: '',
              includeInAssets: false,
              hidden: false,
            ),
          );
        },
      ),
    );
  }
}

/// 「全部账户」选项（筛选场景）：中性图标、选中返回 [_accountPickerAllSentinel]。
class _AllAccountsRow extends StatelessWidget {
  const _AllAccountsRow({required this.label, required this.selected});

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(veriRadiusSm),
      child: ListTile(
        minTileHeight: 48,
        dense: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(veriRadiusSm),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        leading: VeriIconBox(
          icon: Icons.select_all,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          size: 32,
        ),
        title: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        trailing: selected
            ? Icon(
                Icons.check,
                color: Theme.of(context).colorScheme.primary,
                size: 18,
              )
            : null,
        onTap: () {
          VeriHaptics.tick();
          Navigator.of(context).pop(_accountPickerAllSentinel);
        },
      ),
    );
  }
}

/// 账户图标选择器稳定入口；具体分组、搜索与网格实现在
/// `account_icon_picker.dart`，页面仍只从 `sheets.dart` 调用。
Future<String?> showAccountIconSheet({
  required BuildContext context,
  required String selected,
}) {
  return showAccountIconPickerSheet(context: context, selected: selected);
}

/// AI 渠道选择器稳定入口；具体宫格与搜索实现在 `ai_provider_picker.dart`。
Future<String?> showAiProviderSelectionSheet({
  required BuildContext context,
  required String selected,
}) {
  return showAiProviderPickerSheet(
    context: context,
    selectedProviderId: selected,
  );
}

/// AI 模型选择器稳定入口；具体搜索与分组实现在 `ai_model_picker.dart`。
Future<String?> showAiModelSelectionSheet({
  required BuildContext context,
  required List<AiModelInfo> models,
  required String selectedModel,
}) {
  return showAiModelPickerSheet(
    context: context,
    models: models,
    selectedModel: selectedModel,
  );
}

/// 分类图标常用 emoji 快选（覆盖餐饮/出行/居家/娱乐/人情/理财等常见分类）。
const List<String> categoryEmojiChoices = <String>[
  '🍜',
  '🍔',
  '🍚',
  '🥗',
  '🍎',
  '☕',
  '🍺',
  '🍷',
  '🧋',
  '🍰',
  '🍦',
  '🛒',
  '🛍️',
  '👕',
  '👗',
  '👟',
  '💄',
  '✂️',
  '🚌',
  '🚗',
  '🚕',
  '⛽',
  '🚉',
  '✈️',
  '🅿️',
  '🚲',
  '🏠',
  '🔑',
  '💡',
  '💧',
  '📱',
  '📶',
  '🔧',
  '🛋️',
  '🧺',
  '🎮',
  '🎬',
  '🎵',
  '⚽',
  '🏋️',
  '📚',
  '🎓',
  '🐱',
  '🐶',
  '🍼',
  '🎁',
  '🧧',
  '❤️',
  '💊',
  '🏥',
  '💰',
  '💵',
  '💳',
  '🧾',
  '📈',
  '💼',
  '🎉',
  '⭐',
  '🔥',
  '🏦',
];

/// 分类图标选择器：内置图标网格 + 常用 emoji 快选 + 自由输入 emoji。
/// 返回选中的 iconCode（内置 code 或 `emoji:` 前缀的自定义 emoji）；取消返回 null。
Future<String?> showCategoryIconPickerSheet({
  required BuildContext context,
  required String selected,
}) {
  return showVeriModalSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(veriRadiusLg)),
    ),
    builder: (context) => _CategoryIconPickerBody(selected: selected),
  );
}

class _CategoryIconPickerBody extends StatefulWidget {
  const _CategoryIconPickerBody({required this.selected});

  final String selected;

  @override
  State<_CategoryIconPickerBody> createState() =>
      _CategoryIconPickerBodyState();
}

class _CategoryIconPickerBodyState extends State<_CategoryIconPickerBody> {
  final TextEditingController _emojiController = TextEditingController();

  @override
  void dispose() {
    _emojiController.dispose();
    super.dispose();
  }

  void _submitEmoji() {
    final text = _emojiController.text.trim();
    if (text.isEmpty) {
      return;
    }
    VeriHaptics.tick();
    // 取首个字形簇，兼容多码位 emoji（如带肤色/ZWJ 的组合）。
    Navigator.of(context).pop(emojiIconCode(text.characters.first));
  }

  /// 自适应列数的图标网格：按可用宽度均匀铺满，避免右侧留白不均。
  Widget _iconGrid(List<Widget> cells) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 56,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1,
      ),
      itemCount: cells.length,
      itemBuilder: (context, index) => cells[index],
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: 0.55),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.pickIconTitle,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _sectionTitle(l10n.iconSectionBuiltin),
                      _iconGrid(<Widget>[
                        for (final code in categoryIconCodes)
                          _IconChoiceCell(
                            selected: widget.selected == code,
                            onTap: () {
                              VeriHaptics.tick();
                              Navigator.of(context).pop(code);
                            },
                            child: CategoryIconBox(iconCode: code, size: 36),
                          ),
                      ]),
                      _sectionTitle(l10n.iconSectionEmoji),
                      _iconGrid(<Widget>[
                        for (final emoji in categoryEmojiChoices)
                          _IconChoiceCell(
                            selected: widget.selected == emojiIconCode(emoji),
                            onTap: () {
                              VeriHaptics.tick();
                              Navigator.of(context).pop(emojiIconCode(emoji));
                            },
                            child: CategoryIconBox(
                              iconCode: emojiIconCode(emoji),
                              size: 36,
                            ),
                          ),
                      ]),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: TextField(
                              controller: _emojiController,
                              decoration: InputDecoration(
                                hintText: l10n.iconEmojiHint,
                                isDense: true,
                              ),
                              onSubmitted: (_) => _submitEmoji(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _submitEmoji,
                            child: Text(l10n.iconEmojiUse),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 图标选择格子：统一尺寸 + 选中态描边。
class _IconChoiceCell extends StatelessWidget {
  const _IconChoiceCell({
    required this.child,
    required this.selected,
    required this.onTap,
  });

  final Widget child;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(veriRadiusMd),
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(veriRadiusMd),
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.10),
            width: selected ? 2 : 1,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// 单行文本输入的自绘弹窗内容：由弹窗自己持有并释放控制器。
class _VeriTextInputDialog extends StatefulWidget {
  const _VeriTextInputDialog({
    required this.title,
    required this.label,
    required this.initialValue,
    this.keyboardType,
    this.maxLength,
  });

  final String title;
  final String label;
  final String initialValue;
  final TextInputType? keyboardType;
  final int? maxLength;

  @override
  State<_VeriTextInputDialog> createState() => _VeriTextInputDialogState();
}

class _VeriTextInputDialogState extends State<_VeriTextInputDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return VeriDialog(
      title: widget.title,
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboardType,
        inputFormatters: widget.maxLength == null
            ? null
            : <TextInputFormatter>[
                LengthLimitingTextInputFormatter(widget.maxLength),
              ],
        decoration: InputDecoration(labelText: widget.label),
      ),
      actions: <VeriDialogAction>[
        VeriDialogAction(
          label: l10n.commonCancel,
          onPressed: (context) => Navigator.of(context).pop(),
        ),
        VeriDialogAction(
          label: l10n.commonConfirm,
          kind: VeriDialogActionKind.primary,
          onPressed: (context) => Navigator.of(context).pop(_controller.text),
        ),
      ],
    );
  }
}

/// 卡号 + 后四位表单的自绘弹窗内容。
class _VeriCardNumberDialog extends StatefulWidget {
  const _VeriCardNumberDialog({
    required this.initialNumber,
    required this.initialLast4,
    required this.initialFollows,
  });

  final String initialNumber;
  final String initialLast4;
  final bool initialFollows;

  @override
  State<_VeriCardNumberDialog> createState() => _VeriCardNumberDialogState();
}

class _VeriCardNumberDialogState extends State<_VeriCardNumberDialog> {
  late final TextEditingController _numberController = TextEditingController(
    text: widget.initialNumber,
  );
  late final TextEditingController _last4Controller = TextEditingController(
    text: widget.initialLast4,
  );
  late bool _follows = widget.initialFollows;

  @override
  void dispose() {
    _numberController.dispose();
    _last4Controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return VeriDialog(
      title: l10n.cardNumberTitle,
      content: CardNumberFields(
        numberController: _numberController,
        last4Controller: _last4Controller,
        follows: _follows,
        onFollowsChanged: (value) => setState(() => _follows = value),
      ),
      actions: <VeriDialogAction>[
        VeriDialogAction(
          label: l10n.commonCancel,
          onPressed: (context) => Navigator.of(context).pop(),
        ),
        VeriDialogAction(
          label: l10n.commonConfirm,
          kind: VeriDialogActionKind.primary,
          onPressed: (context) => Navigator.of(context).pop((
            number: _numberController.text.trim(),
            last4: cardLast4Of(_last4Controller.text),
            follows: _follows,
          )),
        ),
      ],
    );
  }
}

Future<String?> showVeriTextInputDialog({
  required BuildContext context,
  required String title,
  required String label,
  String initialValue = '',
  bool allowEmpty = false,
  TextInputType? keyboardType,
  int? maxLength,
}) async {
  final result = await showVeriDialog<String>(
    context: context,
    builder: (dialogContext) => _VeriTextInputDialog(
      title: title,
      label: label,
      initialValue: initialValue,
      keyboardType: keyboardType,
      maxLength: maxLength,
    ),
  );
  final trimmed = result?.trim();
  if (trimmed == null || (!allowEmpty && trimmed.isEmpty)) {
    return null;
  }
  return trimmed;
}

/// 编辑完整卡号 + 后四位（含「后四位跟随卡号」开关）。确认返回归一化后的两值与开关态，
/// 取消返回 null。开关态由调用方持久化（`Account.cardLast4Follows`），不再靠反推。
Future<({String number, String last4, bool follows})?>
showVeriCardNumberDialog({
  required BuildContext context,
  required String initialNumber,
  required String initialLast4,
  required bool initialFollows,
}) async {
  return showVeriDialog<({String number, String last4, bool follows})>(
    context: context,
    builder: (dialogContext) => _VeriCardNumberDialog(
      initialNumber: initialNumber,
      initialLast4: initialLast4,
      initialFollows: initialFollows,
    ),
  );
}

/// 「初始化所有数据」的两步破坏性确认：两步都确认才返回 true，任一步取消返回 false。
/// 只负责确认；清空数据与收尾由调用方处理（设置页与锁屏页的后续动作不同）。
Future<bool> confirmResetAllData(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final firstConfirmed = await showVeriConfirmDialog(
    context,
    title: l10n.resetAllTitle,
    message: l10n.resetAllMessage,
    confirmLabel: l10n.continueLabel,
    destructive: true,
  );
  if (!firstConfirmed || !context.mounted) {
    return false;
  }
  final secondConfirmed = await showVeriConfirmDialog(
    context,
    title: l10n.resetConfirmTitle,
    message: l10n.resetConfirmMessage,
    confirmLabel: l10n.resetConfirmAction,
    destructive: true,
  );
  return secondConfirmed;
}

/// Executes the explicit hide/delete command and returns whether the account
/// detail editor should exit. The caller owns page navigation so an unsaved
/// changes guard cannot reinterpret this completed command as a back action.
Future<bool> confirmDeleteAccount(
  BuildContext context,
  Account account,
  List<LedgerEntry> entries,
) async {
  final controller = VeriFinScope.of(context);
  final l10n = AppLocalizations.of(context);
  // 弹层随后会 pop，提前抓住根级反馈控制器，确保路由退出后仍能提示被停用的规则。
  // 用于删账户后提示被停用的周期规则。
  final feedback = VeriFeedbackHost.of(context);
  void notifyDisabledRules(int affected) {
    if (affected > 0) {
      unawaited(
        feedback.showMessage(
          message: l10n.accountRecurringRulesDisabled(affected),
          tone: VeriFeedbackTone.warning,
          duration: VeriFeedbackDuration.long,
        ),
      );
    }
  }

  if (entries.isNotEmpty) {
    final action = await showVeriDialog<AccountDeleteAction>(
      context: context,
      builder: (dialogContext) => VeriDialog(
        title: l10n.accountHandleTitle,
        message: l10n.accountHandleMessage(account.name, entries.length),
        icon: Icons.delete_outline_rounded,
        tone: VeriDialogTone.danger,
        actions: <VeriDialogAction>[
          VeriDialogAction(
            label: l10n.commonCancel,
            onPressed: (context) => Navigator.of(context).pop(),
          ),
          VeriDialogAction(
            label: l10n.accountHide,
            onPressed: (context) =>
                Navigator.of(context).pop(AccountDeleteAction.hide),
          ),
          VeriDialogAction(
            label: l10n.accountDeleteWithEntries,
            kind: VeriDialogActionKind.destructive,
            onPressed: (context) =>
                Navigator.of(context).pop(AccountDeleteAction.delete),
          ),
        ],
      ),
    );
    if (!context.mounted || action == null) {
      return false;
    }
    if (action == AccountDeleteAction.hide) {
      final hidden = await controller.saveAccountDraft(
        account.copyWith(hidden: true),
      );
      if (hidden) {
        VeriHaptics.commit();
      } else {
        VeriHaptics.emphasis();
      }
      return hidden;
    }
    final affected = await controller.deleteAccountAndRelatedEntries(
      account.id,
    );
    if (!context.mounted || affected == null) {
      VeriHaptics.emphasis();
      return false;
    }
    notifyDisabledRules(affected);
    VeriHaptics.emphasis();
    return true;
  }

  final confirmed = await showVeriConfirmDialog(
    context,
    title: l10n.accountDeleteTitle,
    message: l10n.accountDeleteMessage(account.name),
    confirmLabel: l10n.commonDelete,
    destructive: true,
  );
  if (!context.mounted || !confirmed) {
    return false;
  }
  final affected = await controller.deleteAccount(account.id);
  if (!context.mounted || affected == null) {
    VeriHaptics.emphasis();
    return false;
  }
  notifyDisabledRules(affected);
  VeriHaptics.emphasis();
  return true;
}

enum AccountDeleteAction { hide, delete }

/// 打开标签多选弹窗，返回用户选定的标签 id 列表（取消返回 null）。
/// 新建标签直接写入 controller（写入当前账本，即时生效）。
Future<List<String>?> pickEntryTags({
  required BuildContext context,
  required List<String> selectedIds,
  List<Tag> extraTags = const <Tag>[],
}) {
  final controller = VeriFinScope.of(context);
  // 合并 controller 已落库标签与临时标签（导入草稿待新建、尚未落库），临时标签
  // 排在后面、去重按 id，保证草稿里既能看到又能勾选它们。
  final existingIds = controller.tags.map((tag) => tag.id).toSet();
  final tags = <Tag>[
    ...controller.tags,
    ...extraTags.where((tag) => !existingIds.contains(tag.id)),
  ];
  return showVeriModalSheet<List<String>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(veriRadiusLg)),
    ),
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.6,
        ),
        child: TagSelectorSheet(
          tags: tags,
          selectedIds: selectedIds,
          onCreateTag: () async {
            final l10n = AppLocalizations.of(sheetContext);
            final label = await showVeriTextInputDialog(
              context: sheetContext,
              title: l10n.tagCreateTitle,
              label: l10n.tagNameLabel,
            );
            if (label == null) {
              return null;
            }
            final id = controller.addTag(label);
            if (id == null) {
              VeriHaptics.emphasis();
              return null;
            }
            VeriHaptics.commit();
            return controller.tagById(id);
          },
        ),
      ),
    ),
  );
}

/// 看板期间栏的「选择月份」入口（自绘弹层与系统日期选择器都试过，[问题反馈] 里
/// 用户要求用现成组件库）：走 `month_picker_dialog` 的月份对话框，**只选年月、不再
/// 让用户选日**，点月份即关闭。
///
/// [firstDate] 是可选范围下界（账本最早的记账日）、[today] 是上界（默认现在）：
/// 范围外的月份由组件自己禁用。取消返回 `null`。
Future<DateTime?> showMonthPickerSheet({
  required BuildContext context,
  required DateTime selected,
  required DateTime firstDate,
  DateTime? today,
}) async {
  final min = dateOnly(firstDate);
  final max = dateOnly(today ?? DateTime.now());
  final picked = await month_picker.showMonthPicker(
    context: context,
    initialDate: _clampDay(dateOnly(selected), min, max),
    firstDate: min,
    lastDate: max,
    headerTitle: Text(AppLocalizations.of(context).periodPickMonthTitle),
  );
  if (picked != null) {
    VeriHaptics.tick();
  }
  return picked;
}

/// 看板期间栏的「选择年份」入口：同一个组件库的年份对话框，**只选年、点一年即关闭**。
/// 取消返回 `null`。
Future<int?> showYearPickerSheet({
  required BuildContext context,
  required int selected,
  required DateTime firstDate,
  DateTime? today,
}) async {
  final min = dateOnly(firstDate);
  final max = dateOnly(today ?? DateTime.now());
  final picked = await month_picker.showYearPicker(
    context: context,
    initialDate: _clampDay(DateTime(selected, 1, 1), min, max),
    firstDate: min,
    lastDate: max,
    headerTitle: Text(AppLocalizations.of(context).periodPickYearTitle),
  );
  if (picked != null) {
    VeriHaptics.tick();
  }
  return picked;
}

/// 把 [value] 夹在 `[min, max]` 之间。日期选择器要求 `initialDate` 落在可选范围内，
/// 而期间栏的焦点可能是范围内某个月的第一天，早于账本的第一笔记账日。
DateTime _clampDay(DateTime value, DateTime min, DateTime max) {
  if (value.isBefore(min)) {
    return min;
  }
  if (value.isAfter(max)) {
    return max;
  }
  return value;
}
