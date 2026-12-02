import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/app_theme.dart';
import '../app/common_widgets.dart';
import '../app/credit_card.dart';
import '../app/currency_math.dart';
import '../app/entry_currency_draft.dart';
import '../app/entry_save_feedback.dart';
import '../app/feedback.dart';
import '../app/haptics.dart';
import '../app/id_generator.dart';
import '../app/models.dart';
import '../app/veri_fin_controller.dart';
import '../app/veri_fin_scope.dart';
import '../l10n/app_localizations.dart';
import 'currency_rates_page.dart';
import 'sheets.dart';

/// 信用类账户（信用卡 / 信用账户）还款弹窗：本质是一笔「扣款账户 → 本账户」的
/// 转账，使欠款减少。扣款账户可选「无账户」以适配他人代还场景；转账不计入收支。
///
/// 金额、扣款账户、日期和备注都在同一个弹窗里完成；底部「确认」是唯一的落库
/// 入口，「取消」或下滑关闭视为放弃，不再需要独立页面的未保存退出询问。
/// 返回 `true` 表示已成功生成还款转账，取消/关闭返回 `null`。
Future<bool?> showCreditRepaymentSheet({
  required BuildContext context,
  required Account account,
}) {
  return showVeriModalSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(veriRadiusLg)),
    ),
    builder: (_) => _CreditRepaymentSheet(account: account),
  );
}

class _CreditRepaymentSheet extends StatefulWidget {
  const _CreditRepaymentSheet({required this.account});

  final Account account;

  @override
  State<_CreditRepaymentSheet> createState() => _CreditRepaymentSheetState();
}

class _CreditRepaymentSheetState extends State<_CreditRepaymentSheet> {
  int _amount = 0;
  int? _fromAmount;
  bool _fromAmountTouched = false;
  // 扣款账户 id；空串表示「无账户（代还）」。null 表示尚未初始化，build 时按默认解析。
  String? _fromAccountId;
  bool _noAccount = false;
  DateTime _occurredAt = DateTime.now();
  final TextEditingController _noteController = TextEditingController();
  bool _saving = false;
  late final String _entryId = newEntityId('entry');
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }
    _initialized = true;
    final controller = VeriFinScope.of(context);
    // 还款金额默认预填当前欠款。
    _amount = usedCredit(controller.accountBalance(widget.account));
    _noteController.text = AppLocalizations.of(context).creditRepayDefaultNote;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  /// 可作扣款账户的候选：非隐藏且不是本账户（不能从自己还给自己）。
  List<Account> _payableAccounts(VeriFinController controller) {
    return controller.accounts
        .where((account) => !account.hidden && account.id != widget.account.id)
        .toList();
  }

  /// 默认扣款账户：优先记账默认账户（若可用且非本账户），否则第一个候选账户，
  /// 都没有则回落「无账户」。仅在用户尚未手动选择时生效。
  void _ensureDefaultFrom(VeriFinController controller) {
    if (_fromAccountId != null || _noAccount) {
      return;
    }
    final payable = _payableAccounts(controller);
    final defaultId = controller.defaultAccountId;
    if (defaultId != null &&
        defaultId != widget.account.id &&
        payable.any((account) => account.id == defaultId)) {
      _fromAccountId = defaultId;
    } else if (payable.isNotEmpty) {
      _fromAccountId = payable.first.id;
    } else {
      _noAccount = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    final l10n = AppLocalizations.of(context);
    _ensureDefaultFrom(controller);
    _resolveFromAmount(controller);
    final sourceAccount = _fromAccount(controller);
    final canConfirm =
        !_saving && _amount > 0 && (_noAccount || (_fromAmount ?? 0) > 0);
    final crossCurrency =
        !_noAccount &&
        sourceAccount != null &&
        sourceAccount.currencyCode != widget.account.currencyCode;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        // 小屏 + 键盘弹起时内容可能超过一屏，允许滚动但按钮始终在滚动内容末尾。
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.creditRepayTitle,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                widget.account.name,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.55),
                ),
              ),
              const SizedBox(height: 14),
              SelectField(
                key: const Key('repay_amount'),
                label: l10n.creditRepayAmountLabel,
                value: formatUserMoney(_amount, widget.account.currencyCode),
                icon: Icons.payments_outlined,
                // 金额行点击进入数字键盘，不是下拉选择，不显示右侧箭头。
                suffixIcon: const SizedBox.shrink(),
                onTap: _saving ? null : _pickAmount,
              ),
              if (crossCurrency) ...<Widget>[
                const SizedBox(height: 10),
                SelectField(
                  key: const Key('repay_from_amount'),
                  label: l10n.entryTransferOutAmount,
                  value: _fromAmount == null
                      ? l10n.exchangeRateNotSet
                      : formatUserMoney(
                          _fromAmount!,
                          sourceAccount.currencyCode,
                        ),
                  icon: Icons.currency_exchange,
                  suffixIcon: const SizedBox.shrink(),
                  onTap: _saving
                      ? null
                      : () => _pickFromAmount(sourceAccount.currencyCode),
                ),
                // 缺汇率时不能让用户以为走不下去：手填实际扣款金额和先维护汇率
                // 都是出路，这里把两条都写出来。
                if (_fromAmount == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            l10n.creditRepayMissingRateHint,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                                ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => const CurrencyRatesPage(),
                            ),
                          ),
                          child: Text(l10n.currencyRatesTitle),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              SelectField(
                key: const Key('repay_from_account'),
                label: l10n.creditRepayFromAccount,
                value: _noAccount
                    ? l10n.creditRepayNoAccountLabel
                    : _fromAccountLabel(controller),
                // 扣款账户字段直接展示所选账户的图标；「无账户」用语义图标兜底。
                icon: sourceAccount == null
                    ? Icons.money_off_csred_outlined
                    : null,
                leading: sourceAccount == null
                    ? null
                    : AccountIconBox(
                        iconCode: sourceAccount.iconCode,
                        size: 26,
                      ),
                onTap: _saving ? null : () => _pickFromAccount(controller),
              ),
              const SizedBox(height: 10),
              SelectField(
                key: const Key('repay_date'),
                label: l10n.dateLabel,
                value: recordDateLabel(l10n, _occurredAt),
                icon: Icons.event_outlined,
                onTap: _saving ? null : _pickDate,
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('repay_note'),
                controller: _noteController,
                maxLines: 1,
                inputFormatters: <TextInputFormatter>[
                  LengthLimitingTextInputFormatter(kMaxNoteLength),
                ],
                decoration: InputDecoration(labelText: l10n.commonNote),
              ),
              const SizedBox(height: 16),
              // 取消 / 确认沿用统一对话框动作规范：TextButton + FilledButton，
              // 右对齐、按内容取宽，不另造 outlined 变体。
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    key: const Key('repay_cancel'),
                    onPressed: _saving ? null : _cancel,
                    child: Text(l10n.commonCancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('repay_confirm'),
                    onPressed: canConfirm ? _confirm : null,
                    child: Text(l10n.commonConfirm),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _fromAccountLabel(VeriFinController controller) {
    final account = _fromAccount(controller);
    if (account == null) {
      return AppLocalizations.of(context).creditRepayNoAccountLabel;
    }
    return '${account.name} '
        '(${formatUserMoney(controller.accountBalance(account), account.currencyCode)})';
  }

  Account? _fromAccount(VeriFinController controller) => controller.accounts
      .where((account) => account.id == _fromAccountId)
      .firstOrNull;

  void _resolveFromAmount(VeriFinController controller) {
    if (_noAccount) {
      _fromAmount = null;
      return;
    }
    final source = _fromAccount(controller);
    if (source == null) return;
    if (source.currencyCode == widget.account.currencyCode) {
      _fromAmount = _amount;
      _fromAmountTouched = false;
      return;
    }
    if (_fromAmountTouched) return;
    final result = controller.convertAmount(
      amount: _amount,
      sourceCurrencyCode: widget.account.currencyCode,
      targetCurrencyCode: source.currencyCode,
      date: _occurredAt,
    );
    _fromAmount = result is ConvertedCurrencyAmount ? result.amount : null;
  }

  Future<void> _pickAmount() async {
    final amount = await showAmountPadSheet(
      context,
      title: AppLocalizations.of(context).creditRepayAmountLabel,
      currencyCode: widget.account.currencyCode,
      initialAmount: _amount,
    );
    if (amount != null && mounted) {
      setState(() {
        final previousAmount = _amount;
        _amount = amount;
        if (_fromAmountTouched) {
          final source = _fromAccount(VeriFinScope.of(context));
          if (source != null) {
            _fromAmount = scaleDependentCurrencyAmount(
              dependentAmount: _fromAmount,
              previousOriginalAmount: previousAmount,
              nextOriginalAmount: _amount,
            );
          }
        } else {
          _resolveFromAmount(VeriFinScope.of(context));
        }
      });
    }
  }

  Future<void> _pickFromAmount(String currencyCode) async {
    final value = await showAmountPadSheet(
      context,
      title: AppLocalizations.of(context).entryAmountInputTitle(
        AppLocalizations.of(context).entryTransferOutAmount,
        currencyCode,
      ),
      currencyCode: currencyCode,
      initialAmount: _fromAmount,
    );
    if (value == null || value <= 0 || !mounted) return;
    setState(() {
      _fromAmount = value;
      _fromAmountTouched = true;
    });
  }

  Future<void> _pickFromAccount(VeriFinController controller) async {
    final l10n = AppLocalizations.of(context);
    final selected = await showAccountPickerSheet(
      context: context,
      title: l10n.creditRepayFromAccount,
      accounts: _payableAccounts(controller),
      selectedId: _noAccount ? '' : _fromAccountId,
      balanceOf: controller.accountBalance,
      noneLabel: l10n.creditRepayNoAccountLabel,
      noneHint: l10n.creditRepayNoAccountHint,
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() {
      if (selected.id.isEmpty) {
        _noAccount = true;
        _fromAccountId = null;
        _fromAmount = null;
      } else {
        _noAccount = false;
        _fromAccountId = selected.id;
        _fromAmountTouched = false;
        _resolveFromAmount(controller);
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _occurredAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _occurredAt.hour,
        _occurredAt.minute,
      );
      _resolveFromAmount(VeriFinScope.of(context));
    });
  }

  void _cancel() {
    Navigator.of(context).pop(false);
  }

  Future<void> _confirm() async {
    if (await _save() && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<bool> _save() async {
    if (_amount <= 0 || _saving) {
      return false;
    }
    final controller = VeriFinScope.of(context);
    final fromId = _noAccount ? '' : (_fromAccountId ?? '');
    final source = _fromAccount(controller);
    final sourceCode = source?.currencyCode ?? widget.account.currencyCode;
    final sourceAmount = _noAccount ? _amount : _fromAmount;
    if (sourceAmount == null || sourceAmount <= 0) {
      VeriHaptics.emphasis();
      return false;
    }
    // 用转账分类（「转出」），与普通转账一致，避免列表按空分类回退成「已删除分类」。
    final transferCategories = controller.categoriesForType(EntryType.transfer);
    final categoryId = transferCategories.isEmpty
        ? ''
        : transferCategories.first.id;
    setState(() => _saving = true);
    final result = await controller.saveEntryAggregateDraftResult(
      entry: LedgerEntry(
        id: _entryId,
        bookId: controller.activeBook.id,
        type: EntryType.transfer,
        amount: sourceAmount,
        currencyCode: sourceCode,
        accountAmount: _noAccount ? null : sourceAmount,
        toAccountAmount: _amount,
        baseAmount: 0,
        conversionSource:
            sourceCode == widget.account.currencyCode && !_fromAmountTouched
            ? ConversionSource.identity
            : _fromAmountTouched
            ? ConversionSource.manual
            : ConversionSource.rateTable,
        categoryId: categoryId,
        accountId: fromId,
        toAccountId: widget.account.id,
        note: _noteController.text.trim(),
        occurredAt: _occurredAt,
      ),
      isNew: true,
    );
    if (!mounted) {
      return false;
    }
    if (!result.isSuccess) {
      setState(() => _saving = false);
      VeriHaptics.emphasis();
      if (result is EntrySaveValidationFailure) {
        unawaited(
          VeriFeedbackHost.of(context).showMessage(
            message: entrySaveValidationMessage(
              AppLocalizations.of(context),
              result.code,
            ),
            tone: VeriFeedbackTone.warning,
            duration: VeriFeedbackDuration.long,
          ),
        );
      }
      return false;
    }
    VeriHaptics.commit();
    unawaited(
      VeriFeedbackHost.of(context).showMessage(
        message: AppLocalizations.of(context).creditRepaySuccess,
        tone: VeriFeedbackTone.success,
      ),
    );
    return true;
  }
}
