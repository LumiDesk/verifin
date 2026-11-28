// 账户详情相关页面：从 assets_pages 拆出。账户详情/编辑、账户报表、
// 信用卡还款日横幅与迷你分段切换控件。
import 'dart:async';

import 'package:anchored_menu/anchored_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/account_icon_assets.dart';
import '../app/app_theme.dart';
import '../app/auto_save.dart';
import '../app/chart_painters.dart';
import '../app/common_widgets.dart';
import '../app/credit_card.dart';
import '../app/currency_catalog.dart';
import '../app/currency_math.dart';
import '../app/feedback.dart';
import '../app/haptics.dart';
import '../app/icon_catalog.dart';
import '../app/ledger_math.dart';
import '../app/models.dart';
import '../app/money.dart';
import '../app/series_math.dart';
import '../app/veri_fin_scope.dart';
import '../l10n/app_localizations.dart';
import 'credit_repayment_page.dart';
import 'entry_detail_page.dart';
import 'sheets.dart';
import 'transactions_pages.dart';

const double assetCoverAspectRatio = 1200 / 760;

const int assetCoverTargetWidth = 1200;

const int assetCoverTargetHeight = 760;

class AccountDetailPage extends StatefulWidget {
  const AccountDetailPage({super.key, required this.account});

  final Account account;

  @override
  State<AccountDetailPage> createState() => _AccountDetailPageState();
}

class _AccountDetailPageState extends State<AccountDetailPage> {
  late final AutoSave _autoSave;
  bool _monthlyTrend = false;
  late Account _draftAccount;
  late bool _draftDefault;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }
    _initialized = true;
    final controller = VeriFinScope.of(context);
    final account = controller.accounts.firstWhere(
      (item) => item.id == widget.account.id,
      orElse: () => widget.account,
    );
    _autoSave = AutoSave(save: _save, logger: controller.logger);
    _draftAccount = account;
    _draftDefault = controller.defaultAccountId == account.id;
  }

  @override
  void dispose() {
    _autoSave.dispose();
    super.dispose();
  }

  void _apply(VoidCallback update) {
    setState(update);
    _autoSave.schedule(immediate: true);
  }

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    final persistedAccount = controller.accounts.firstWhere(
      (item) => item.id == widget.account.id,
      orElse: () => widget.account,
    );
    final currentAccount = _draftAccount;
    final balance = controller.accountBalance(currentAccount);
    final entries = controller.entries
        .where((entry) => entryTouchesAccount(entry, currentAccount.id))
        .toList();
    final balanceTrendValues = _monthlyTrend
        ? accountMonthlyBalanceSeries(currentAccount, entries)
        : accountBalanceSeries(currentAccount, entries);
    final matchingGroups = controller.accountGroups.where(
      (group) => group.id == currentAccount.groupId,
    );
    final groupName = matchingGroups.isEmpty
        ? AppLocalizations.of(context).assetsUngrouped
        : matchingGroups.first.name;

    return AutoSavePopScope(
      autoSave: _autoSave,
      child: Scaffold(
        body: SafeArea(
          child: VeriPage(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
              children: <Widget>[
                VeriHeader(
                  title: currentAccount.name,
                  subtitle: currencyUnitSubtitle(
                    AppLocalizations.of(context),
                    currentAccount.type.label(AppLocalizations.of(context)),
                    currentAccount.currencyCode,
                  ),
                  showBack: true,
                  actions: <Widget>[
                    HeaderAction(
                      icon: Icons.edit_outlined,
                      tooltip: AppLocalizations.of(
                        context,
                      ).balanceAdjustTooltip,
                      onPressed: () => _editBalance(persistedAccount, balance),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AutoSaveFailureBanner(autoSave: _autoSave),
                if (currentAccount.type.supportsCredit &&
                    currentAccount.dueDay != null) ...<Widget>[
                  _CreditCardDueBanner(dueDay: currentAccount.dueDay!),
                  const SizedBox(height: 10),
                ],
                VeriCard(
                  onTap: () => _editBalance(persistedAccount, balance),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(AppLocalizations.of(context).currentBalance),
                            const SizedBox(height: 6),
                            Text(
                              formatUserMoney(
                                balance,
                                currentAccount.currencyCode,
                              ),
                              style: Theme.of(context).textTheme.displaySmall
                                  ?.copyWith(
                                    color: veriSemantic(context, veriBlue),
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      VeriIconBox(icon: Icons.edit_outlined, size: 36),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (currentAccount.type.supportsCredit &&
                    (currentAccount.creditLimit != null ||
                        currentAccount.statementDay != null)) ...<Widget>[
                  _CreditSummaryCard(
                    account: currentAccount,
                    balance: balance,
                    entries: entries,
                  ),
                  const SizedBox(height: 10),
                ],
                if (currentAccount.type.supportsCredit) ...<Widget>[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _startRepayment(persistedAccount),
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(
                        AppLocalizations.of(context).creditRepayAction,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                VeriCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              AppLocalizations.of(context).balanceTrend,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          _MiniSegmentedToggle(
                            value: _monthlyTrend,
                            leftLabel: AppLocalizations.of(context).dayShort,
                            rightLabel: AppLocalizations.of(context).monthShort,
                            onChanged: (value) =>
                                setState(() => _monthlyTrend = value),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 148,
                        child: InteractiveTrendChart(
                          color: veriSemantic(context, veriBlue),
                          values: balanceTrendValues
                              .map((value) => value.toDouble())
                              .toList(growable: false),
                          xLabels: _monthlyTrend
                              ? yearMonthAxisLabels()
                              : monthAxisLabels(DateTime.now()),
                          yLabels: balanceAxisLabels(
                            balanceTrendValues,
                            AppLocalizations.of(context),
                            currencyCode: currentAccount.currencyCode,
                          ),
                          labelColor: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.50),
                          tooltipOf: (index) => ChartTooltip(
                            title: _monthlyTrend
                                ? AppLocalizations.of(
                                    context,
                                  ).monthNumber(index + 1)
                                : AppLocalizations.of(context).dateMonthDay(
                                    DateTime(
                                      DateTime.now().year,
                                      DateTime.now().month,
                                      index + 1,
                                    ),
                                  ),
                            lines: <ChartTooltipLine>[
                              ChartTooltipLine(
                                text: AppLocalizations.of(context)
                                    .balanceAmount(
                                      formatUserMoney(
                                        balanceTrendValues[index],
                                        currentAccount.currencyCode,
                                      ),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (context) =>
                                  AccountReportPage(account: persistedAccount),
                            ),
                          );
                        },
                        child: Text(AppLocalizations.of(context).viewReport),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                VeriCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              AppLocalizations.of(context).panelRecentLabel,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          VeriSectionAction(
                            icon: Icons.add,
                            tooltip: AppLocalizations.of(
                              context,
                            ).addEntryTooltip,
                            onPressed: () => _startEntryForAccount(
                              context,
                              persistedAccount,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (entries.isEmpty)
                        EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: AppLocalizations.of(context).noEntriesTitle,
                          description: AppLocalizations.of(
                            context,
                          ).accountNoEntriesDesc,
                        )
                      else
                        ...entries
                            .where((e) => e.type != EntryType.refund)
                            .take(3)
                            .map(
                              (entry) => TransactionTile(
                                entry,
                                accounts: controller.accounts,
                                categories: controller.categories,
                                tags: controller.tags,
                                showDate: true,
                                baseCurrencyCode:
                                    controller.activeBook.baseCurrencyCode,
                                onTap: () => openEntryDetail(context, entry),
                              ),
                            ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (context) => TransactionsPage(
                                accountId: currentAccount.id,
                                title: AppLocalizations.of(
                                  context,
                                ).accountEntriesTitle(currentAccount.name),
                              ),
                            ),
                          );
                        },
                        child: Text(AppLocalizations.of(context).allEntries),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SectionLabel(AppLocalizations.of(context).accountSectionBasic),
                VeriCard(
                  child: Column(
                    children: <Widget>[
                      AnchoredMenuChoice<AccountType>(
                        key: const Key('account_detail_type_choice'),
                        values: AccountType.values,
                        selected: currentAccount.type,
                        idOf: (value) => 'account_detail_type_${value.name}',
                        labelOf: (value) =>
                            value.label(AppLocalizations.of(context)),
                        subtitleOf: (value) =>
                            value.capabilityHint(AppLocalizations.of(context)),
                        onSelected: (value) =>
                            _selectAccountType(currentAccount, value),
                        semanticLabel: AppLocalizations.of(
                          context,
                        ).accountTypePickerTitle,
                        builder: (context, openMenu, menuOpen) => SettingsRow(
                          icon: Icons.category_outlined,
                          title: AppLocalizations.of(context).commonType,
                          trailing: currentAccount.type.label(
                            AppLocalizations.of(context),
                          ),
                          trailingIcon: Icons.chevron_right,
                          onTap: openMenu,
                        ),
                      ),
                      const Divider(height: 1),
                      SettingsRow(
                        icon: Icons.badge_outlined,
                        title: AppLocalizations.of(context).commonName,
                        trailing: currentAccount.name,
                        trailingIcon: Icons.chevron_right,
                        onTap: () => _editAccountName(currentAccount),
                      ),
                      const Divider(height: 1),
                      SettingsRow(
                        leading: AccountIconBox(
                          iconCode: currentAccount.iconCode,
                          size: 28,
                        ),
                        title: AppLocalizations.of(context).commonIcon,
                        trailing: iconLabelForCode(
                          AppLocalizations.of(context),
                          currentAccount.iconCode,
                        ),
                        trailingIcon: Icons.chevron_right,
                        onTap: () => _pickAccountIcon(currentAccount),
                      ),
                      const Divider(height: 1),
                      SettingsRow(
                        icon: Icons.currency_exchange,
                        title: AppLocalizations.of(context).commonCurrency,
                        trailing:
                            '${currentAccount.currencyCode} · ${CurrencyCatalog.require(currentAccount.currencyCode).nameForLocale(Localizations.localeOf(context).toLanguageTag())}',
                        trailingIcon:
                            controller.accountCurrencyLocked(persistedAccount)
                            ? Icons.lock_outline
                            : Icons.chevron_right,
                        onTap: () => _pickAccountCurrency(
                          persistedAccount,
                          currentAccount,
                        ),
                      ),
                      const Divider(height: 1),
                      SettingsRow(
                        icon: Icons.notes,
                        title: AppLocalizations.of(context).commonNote,
                        trailing: currentAccount.note.isEmpty
                            ? AppLocalizations.of(context).commonNoneShort
                            : currentAccount.note,
                        trailingIcon: Icons.chevron_right,
                        onTap: () => _editAccountNote(currentAccount),
                      ),
                      const Divider(height: 1),
                      SettingsRow(
                        icon: Icons.folder_outlined,
                        title: AppLocalizations.of(context).commonGroup,
                        trailing: groupName,
                        trailingIcon: Icons.chevron_right,
                        onTap: () => _pickAccountGroup(currentAccount),
                      ),
                    ],
                  ),
                ),
                if (currentAccount.type.supportsCardLast4) ...<Widget>[
                  const SizedBox(height: 12),
                  SectionLabel(AppLocalizations.of(context).accountSectionCard),
                  VeriCard(
                    child: Column(
                      children: <Widget>[
                        SettingsRow(
                          icon: Icons.credit_card,
                          title: AppLocalizations.of(context).cardLabel,
                          trailing: currentAccount.cardLast4.isEmpty
                              ? AppLocalizations.of(context).notSet
                              : currentAccount.cardLast4,
                          trailingIcon: Icons.chevron_right,
                          onTap: () => _editCard(currentAccount),
                        ),
                        if (currentAccount.cardNumber.isNotEmpty) ...<Widget>[
                          const Divider(height: 1),
                          SettingsRow(
                            icon: Icons.numbers_outlined,
                            title: AppLocalizations.of(context).cardNumberTitle,
                            trailing: currentAccount.cardNumber,
                            trailingIcon: Icons.copy_outlined,
                            onTap: () =>
                                _copyCardNumber(currentAccount.cardNumber),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (currentAccount.type.supportsCredit) ...<Widget>[
                  const SizedBox(height: 12),
                  SectionLabel(
                    AppLocalizations.of(context).accountSectionCredit,
                  ),
                  VeriCard(
                    child: Column(
                      children: <Widget>[
                        SettingsRow(
                          icon: Icons.speed_outlined,
                          title: AppLocalizations.of(context).creditLimitLabel,
                          trailing: currentAccount.creditLimit == null
                              ? AppLocalizations.of(context).notSet
                              : formatUserMoney(
                                  currentAccount.creditLimit!,
                                  currentAccount.currencyCode,
                                ),
                          trailingIcon: Icons.chevron_right,
                          onTap: () => _editCreditLimit(currentAccount),
                        ),
                        const Divider(height: 1),
                        SettingsRow(
                          icon: Icons.event_note_outlined,
                          title: AppLocalizations.of(context).statementDay,
                          trailing: currentAccount.statementDay == null
                              ? AppLocalizations.of(context).notSet
                              : AppLocalizations.of(
                                  context,
                                ).monthlyDayLabel(currentAccount.statementDay!),
                          trailingIcon: Icons.chevron_right,
                          onTap: () => _pickBillingDay(currentAccount, false),
                        ),
                        const Divider(height: 1),
                        SettingsRow(
                          icon: Icons.event_available_outlined,
                          title: AppLocalizations.of(context).dueDay,
                          trailing: currentAccount.dueDay == null
                              ? AppLocalizations.of(context).notSet
                              : AppLocalizations.of(
                                  context,
                                ).monthlyDayLabel(currentAccount.dueDay!),
                          trailingIcon: Icons.chevron_right,
                          onTap: () => _pickBillingDay(currentAccount, true),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SectionLabel(
                  AppLocalizations.of(context).accountSectionDisplay,
                ),
                VeriCard(
                  child: Column(
                    children: <Widget>[
                      CompactSwitchRow(
                        icon: Icons.account_balance_wallet_outlined,
                        title: Text(
                          AppLocalizations.of(context).includeInAssets,
                        ),
                        value: currentAccount.includeInAssets,
                        onChanged: (value) => _apply(
                          () => _draftAccount = currentAccount.copyWith(
                            includeInAssets: value,
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      CompactSwitchRow(
                        icon: Icons.visibility_off_outlined,
                        title: Text(AppLocalizations.of(context).accountHide),
                        value: currentAccount.hidden,
                        onChanged: (value) => _apply(() {
                          _draftAccount = currentAccount.copyWith(
                            hidden: value,
                          );
                          if (value) {
                            _draftDefault = false;
                          }
                        }),
                      ),
                      // 设为该账本记账时的默认付款账户（关闭即清除默认）。隐藏账户不提供。
                      if (!currentAccount.hidden) ...<Widget>[
                        const Divider(height: 1),
                        CompactSwitchRow(
                          icon: Icons.push_pin_outlined,
                          title: Text(
                            AppLocalizations.of(context).setAsDefaultAccount,
                          ),
                          subtitle: Text(
                            AppLocalizations.of(
                              context,
                            ).setAsDefaultAccountHint,
                          ),
                          value: _draftDefault,
                          onChanged: (value) =>
                              _apply(() => _draftDefault = value),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SectionLabel(AppLocalizations.of(context).accountSectionDanger),
                VeriCard(
                  child: SettingsRow(
                    icon: Icons.delete_outline,
                    title: AppLocalizations.of(context).accountDelete,
                    contentColor: veriSemantic(context, veriExpense),
                    trailing: entries.isEmpty
                        ? AppLocalizations.of(context).deletableLabel
                        : AppLocalizations.of(context).hasEntriesLabel,
                    trailingIcon: Icons.chevron_right,
                    onTap: () async {
                      final completed = await confirmDeleteAccount(
                        context,
                        persistedAccount,
                        entries,
                      );
                      if (completed) {
                        _autoSave.discardPending();
                        if (!context.mounted) {
                          return;
                        }
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editBalance(Account account, int balance) async {
    final amount = await showAmountPadSheet(
      context,
      title: AppLocalizations.of(context).balanceAdjustTooltip,
      initialAmount: balance,
      allowNegative: true,
      allowZero: true,
      currencyCode: account.currencyCode,
    );
    if (amount == null || !mounted) {
      return;
    }
    var recordEntry = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(AppLocalizations.of(context).balanceEditConfirmTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                AppLocalizations.of(context).balanceEditConfirmMessage(
                  account.name,
                  formatUserMoney(amount, account.currencyCode),
                ),
              ),
              if (amount < 0) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  AppLocalizations.of(context).balanceEditNegativeHint,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.62),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              CheckboxListTile(
                value: recordEntry,
                onChanged: (value) =>
                    setDialogState(() => recordEntry = value ?? true),
                title: Text(AppLocalizations.of(context).balanceEditRecord),
                subtitle: Text(
                  AppLocalizations.of(context).balanceEditRecordDesc,
                ),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppLocalizations.of(context).commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(AppLocalizations.of(context).commonConfirm),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final controller = VeriFinScope.of(context);
    if (recordEntry) {
      final saved = controller.adjustAccountBalance(
        account,
        amount,
        note: AppLocalizations.of(context).balanceAdjustNote,
      );
      if (saved) {
        VeriHaptics.commit();
      } else {
        VeriHaptics.emphasis();
      }
      if (!saved && mounted) {
        unawaited(
          VeriFeedbackHost.of(context).showMessage(
            message: AppLocalizations.of(
              context,
            ).balanceAdjustMissingRate(account.currencyCode),
            tone: VeriFeedbackTone.warning,
            duration: VeriFeedbackDuration.long,
          ),
        );
      }
    } else {
      controller.rebaseAccountBalance(account, amount);
      // 余额命令改的是 Controller 的 initialBalance；草稿必须同步，
      // 否则后续任意自动保存（图标/开关/备注）会带着旧余额把校正覆盖掉。
      final updated = controller.accounts.firstWhere(
        (item) => item.id == account.id,
        orElse: () => account,
      );
      if (mounted) {
        setState(() {
          _draftAccount = _draftAccount.copyWith(
            initialBalance: updated.initialBalance,
          );
        });
      }
      VeriHaptics.commit();
    }
  }

  Future<void> _startEntryForAccount(
    BuildContext context,
    Account account,
  ) async {
    final amount = await showAmountPadSheet(
      context,
      title: AppLocalizations.of(context).quickEntry,
      currencyCode: account.currencyCode,
    );
    if (!context.mounted || amount == null || amount <= 0) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => EntryDetailPage(
          initialAmount: amount,
          initialAccountId: account.id,
        ),
      ),
    );
  }

  void _selectAccountType(Account account, AccountType selected) {
    if (account.type == selected) return;
    // 切换期间保留暂时隐藏的卡片/信用草稿，用户切回原类型时不会丢输入；
    // 只有最终保存为不支持该能力的类型时才清空对应字段。
    _apply(() => _draftAccount = account.copyWith(type: selected));
  }

  Future<void> _pickAccountCurrency(
    Account persistedAccount,
    Account currentAccount,
  ) async {
    var controller = VeriFinScope.of(context);
    var accountDraft = currentAccount;
    if (controller.accountCurrencyLocked(persistedAccount)) {
      unawaited(
        VeriFeedbackHost.of(context).showMessage(
          message: AppLocalizations.of(context).accountCurrencyLocked,
          tone: VeriFeedbackTone.warning,
        ),
      );
      return;
    }
    if (controller.activeBook.currencySetupStatus ==
        CurrencySetupStatus.legacyUnconfirmed) {
      final confirmed = await confirmLegacyLedgerCurrency(
        context: context,
        book: controller.activeBook,
      );
      if (!mounted || !confirmed) return;
      controller = VeriFinScope.of(context);
      final latest = controller.accounts.firstWhere(
        (account) => account.id == persistedAccount.id,
        orElse: () => currentAccount,
      );
      setState(() {
        _draftAccount = latest;
      });
      accountDraft = latest;
    }
    final selected = await showCurrencyPickerSheet(
      context: context,
      title: AppLocalizations.of(context).selectAccountCurrency,
      selectedCode: accountDraft.currencyCode,
      preferredCodes: controller.accounts.map(
        (account) => account.currencyCode,
      ),
    );
    if (selected != null && mounted) {
      _apply(
        () => _draftAccount = _reinterpretAccountCurrency(
          accountDraft,
          selected.code,
        ),
      );
    }
  }

  /// 账户币种切换时保持主单位数值不变（CNY 100.00 → JPY 100）：把草稿里的
  /// 初始余额 / 信用额度按新币种 minor unit 精度重算。
  ///
  /// 有非零余额或额度的已落库账户会被 controller 锁定、走不到这里；实际受影响的是
  /// 「刚在草稿里填了信用额度、还没自动保存」就切换币种的场景。
  Account _reinterpretAccountCurrency(Account account, String toCode) {
    final fromCode = account.currencyCode;
    if (fromCode == toCode) {
      return account;
    }
    int reinterpret(int amount) => proratedMinorUnits(
      amount,
      currencyMinorFactor(toCode),
      currencyMinorFactor(fromCode),
    );
    final limit = account.creditLimit;
    return account.copyWith(
      currencyCode: toCode,
      initialBalance: reinterpret(account.initialBalance),
      creditLimit: limit == null ? null : reinterpret(limit),
    );
  }

  Future<void> _editAccountName(Account account) async {
    final name = await showTextInputDialog(
      context: context,
      title: AppLocalizations.of(context).accountNameEditTitle,
      label: AppLocalizations.of(context).accountNameLabel,
      initialValue: account.name,
    );
    if (name != null && mounted) {
      final suggested = suggestedAccountIconCode(name);
      _apply(() {
        _draftAccount = account.copyWith(
          name: name,
          iconCode: suggested ?? account.iconCode,
        );
      });
    }
  }

  Future<void> _editCard(Account account) async {
    final result = await showCardNumberDialog(
      context: context,
      initialNumber: account.cardNumber,
      initialLast4: account.cardLast4,
      initialFollows: account.cardLast4Follows,
    );
    if (result == null || !mounted) {
      return;
    }
    _apply(() {
      _draftAccount = account.copyWith(
        cardNumber: result.number,
        cardLast4: result.last4,
        cardLast4Follows: result.follows,
      );
    });
  }

  Future<void> _copyCardNumber(String cardNumber) async {
    await Clipboard.setData(ClipboardData(text: cardNumber));
    if (!mounted) {
      return;
    }
    unawaited(
      VeriFeedbackHost.of(context).showMessage(
        message: AppLocalizations.of(context).copiedToClipboard,
        tone: VeriFeedbackTone.success,
        duration: VeriFeedbackDuration.short,
      ),
    );
  }

  void _startRepayment(Account account) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => CreditRepaymentPage(account: account),
      ),
    );
  }

  /// 设置信用额度；输入 0 视为清除额度（不再展示可用额度）。
  Future<void> _editCreditLimit(Account account) async {
    final amount = await showAmountPadSheet(
      context,
      title: AppLocalizations.of(context).creditLimitEditTitle,
      initialAmount: account.creditLimit,
      allowZero: true,
      currencyCode: account.currencyCode,
    );
    if (amount == null || !mounted) {
      return;
    }
    _apply(() {
      _draftAccount = account.copyWith(
        creditLimit: amount <= 0 ? null : amount,
        clearCreditLimit: amount <= 0,
      );
    });
  }

  Future<void> _pickAccountIcon(Account account) async {
    final selected = await showAccountIconSheet(
      context: context,
      selected: account.iconCode,
    );
    if (selected != null && mounted) {
      _apply(() => _draftAccount = account.copyWith(iconCode: selected));
    }
  }

  /// 选择信用卡账单日 / 还款日（1–28 或不设置）。
  Future<void> _pickBillingDay(Account account, bool isDue) async {
    const clearValue = 0;
    final current =
        (isDue ? account.dueDay : account.statementDay) ?? clearValue;
    final selected = await showOptionSheet<int>(
      context: context,
      title: isDue
          ? AppLocalizations.of(context).pickDueDay
          : AppLocalizations.of(context).pickStatementDay,
      values: <int>[clearValue, for (var d = 1; d <= 28; d++) d],
      selected: current,
      labelOf: (value) => value == clearValue
          ? AppLocalizations.of(context).clearOption
          : AppLocalizations.of(context).monthlyDayLabel(value),
    );
    if (selected == null || !mounted) {
      return;
    }
    if (isDue) {
      _apply(() {
        _draftAccount = account.copyWith(
          dueDay: selected == clearValue ? null : selected,
          clearDueDay: selected == clearValue,
        );
      });
    } else {
      _apply(() {
        _draftAccount = account.copyWith(
          statementDay: selected == clearValue ? null : selected,
          clearStatementDay: selected == clearValue,
        );
      });
    }
  }

  Future<void> _editAccountNote(Account account) async {
    final note = await showTextInputDialog(
      context: context,
      title: AppLocalizations.of(context).accountNoteEditTitle,
      label: AppLocalizations.of(context).commonNote,
      initialValue: account.note,
      allowEmpty: true,
    );
    if (note != null && mounted) {
      _apply(() => _draftAccount = account.copyWith(note: note));
    }
  }

  Future<void> _pickAccountGroup(Account account) async {
    final controller = VeriFinScope.of(context);
    final groups = controller.accountGroups;
    final values = <String>[
      ungroupedAccountGroupId,
      ...groups.map((group) => group.id),
    ];
    final selected = await showOptionSheet<String>(
      context: context,
      title: AppLocalizations.of(context).accountGroupPickerTitle,
      values: values,
      selected: account.groupId ?? ungroupedAccountGroupId,
      labelOf: (value) {
        if (value == ungroupedAccountGroupId) {
          return AppLocalizations.of(context).assetsUngrouped;
        }
        return groups.firstWhere((group) => group.id == value).name;
      },
    );
    if (selected != null && mounted) {
      _apply(() => _draftAccount = account.copyWith(groupId: selected));
    }
  }

  Future<bool> _save() async {
    final controller = VeriFinScope.of(context);
    final account = _draftAccount;
    // initialBalance 只由「调整余额」命令维护；普通字段自动保存若携带草稿里的
    // 旧值，会把刚完成的校正覆盖回去。这里始终以已落库账户为准。
    final persisted = controller.accounts.firstWhere(
      (item) => item.id == account.id,
      orElse: () => account,
    );
    final normalized = account.copyWith(
      initialBalance: persisted.initialBalance,
      cardLast4: account.type.supportsCardLast4 ? account.cardLast4 : '',
      cardNumber: account.type.supportsCardLast4 ? account.cardNumber : '',
      clearCreditLimit: !account.type.supportsCredit,
      clearStatementDay: !account.type.supportsCredit,
      clearDueDay: !account.type.supportsCredit,
    );
    if (!await controller.saveAccountDraft(normalized)) {
      return false;
    }
    final isDefault = controller.defaultAccountId == _draftAccount.id;
    if (_draftDefault != isDefault &&
        !await controller.saveDefaultAccountDraft(
          _draftDefault ? _draftAccount.id : null,
        )) {
      return false;
    }
    return true;
  }
}

class _MiniSegmentedToggle extends StatelessWidget {
  const _MiniSegmentedToggle({
    required this.value,
    required this.leftLabel,
    required this.rightLabel,
    required this.onChanged,
  });

  final bool value;
  final String leftLabel;
  final String rightLabel;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    // 卡片标题行内的小切换：走统一分段控件的紧凑档（false=左项，true=右项）。
    return VeriSegmentedControl<bool>(
      values: const <bool>[false, true],
      selected: value,
      compact: true,
      labelOf: (selected) => selected ? rightLabel : leftLabel,
      onChanged: onChanged,
    );
  }
}

class AccountReportPage extends StatelessWidget {
  const AccountReportPage({super.key, required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    final currentAccount = controller.accounts.firstWhere(
      (item) => item.id == account.id,
      orElse: () => account,
    );
    final entries = controller.entries
        .where((entry) => entryTouchesAccount(entry, currentAccount.id))
        .toList();
    final expense = sumByType(entries, EntryType.expense);
    final income = sumByType(entries, EntryType.income);
    final balance = controller.accountBalance(currentAccount);
    final reportBalanceValues = accountBalanceSeries(currentAccount, entries);

    return Scaffold(
      body: SafeArea(
        child: VeriPage(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: <Widget>[
              VeriHeader(
                title: AppLocalizations.of(context).accountReportTitle,
                subtitle: currentAccount.name,
                showBack: true,
              ),
              const SizedBox(height: 10),
              VeriCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 16,
                ),
                child: Row(
                  children: <Widget>[
                    SummaryMetric(
                      label: AppLocalizations.of(context).currentBalance,
                      value: formatUserMoney(
                        balance,
                        currentAccount.currencyCode,
                      ),
                      color: balance < 0
                          ? veriSemantic(context, veriExpense)
                          : Theme.of(context).colorScheme.primary,
                    ),
                    SummaryMetric(
                      label: AppLocalizations.of(context).entryTypeIncome,
                      value: formatUserMoney(
                        income,
                        controller.activeBook.baseCurrencyCode,
                      ),
                      color: veriSemantic(context, veriIncome),
                    ),
                    SummaryMetric(
                      label: AppLocalizations.of(context).entryTypeExpense,
                      value: formatSignedUserMoney(
                        -expense,
                        controller.activeBook.baseCurrencyCode,
                      ),
                      color: isZeroAmount(expense)
                          ? Theme.of(
                              context,
                            ).colorScheme.onSurface.withValues(alpha: 0.48)
                          : veriSemantic(context, veriExpense),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              VeriCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SectionTitle(
                      title: AppLocalizations.of(context).balanceTrend,
                      trailing: AppLocalizations.of(context).thisMonth,
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 156,
                      child: InteractiveTrendChart(
                        color: Theme.of(context).colorScheme.primary,
                        values: reportBalanceValues
                            .map((value) => value.toDouble())
                            .toList(growable: false),
                        xLabels: monthAxisLabels(DateTime.now()),
                        yLabels: balanceAxisLabels(
                          reportBalanceValues,
                          AppLocalizations.of(context),
                          currencyCode: currentAccount.currencyCode,
                        ),
                        labelColor: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.50),
                        tooltipOf: (index) => ChartTooltip(
                          title: AppLocalizations.of(context).dateMonthDay(
                            DateTime(
                              DateTime.now().year,
                              DateTime.now().month,
                              index + 1,
                            ),
                          ),
                          lines: <ChartTooltipLine>[
                            ChartTooltipLine(
                              text: AppLocalizations.of(context).balanceAmount(
                                formatUserMoney(
                                  reportBalanceValues[index],
                                  currentAccount.currencyCode,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              VeriCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SectionTitle(
                      title: AppLocalizations.of(context).panelRecentLabel,
                      trailing: null,
                    ),
                    const SizedBox(height: 6),
                    if (entries.isEmpty)
                      EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: AppLocalizations.of(context).noEntriesTitle,
                        description: AppLocalizations.of(
                          context,
                        ).accountNoEntriesDesc,
                      )
                    else
                      ...entries
                          .where((e) => e.type != EntryType.refund)
                          .take(6)
                          .map(
                            (entry) => TransactionTile(
                              entry,
                              accounts: controller.accounts,
                              categories: controller.categories,
                              tags: controller.tags,
                              showDate: true,
                              baseCurrencyCode:
                                  controller.activeBook.baseCurrencyCode,
                              onTap: () => openEntryDetail(context, entry),
                            ),
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 信用卡还款提醒条：展示下一个还款日与剩余天数。
class _CreditCardDueBanner extends StatelessWidget {
  const _CreditCardDueBanner({required this.dueDay});

  final int dueDay;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final due = nextDueDate(dueDay, now);
    final days = daysUntilDue(dueDay, now);
    final urgent = days <= 3;
    final color = urgent
        ? veriSemantic(context, veriExpense)
        : Theme.of(context).colorScheme.primary;
    final l10n = AppLocalizations.of(context);
    final daysText = days == 0 ? l10n.dueToday : l10n.dueInDays(days);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(veriRadiusMd),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.event_available_outlined, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${l10n.dueDay} ${l10n.dateMonthDay(due)} · $daysText',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.monthlyRepayLine(dueDay),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 信用类账户（信用卡 / 信用账户）额度与本期账单卡片。
/// 设了额度展示已用 / 可用 + 使用进度条；设了账单日展示本期账单（当前账单周期净消费）。
class _CreditSummaryCard extends StatelessWidget {
  const _CreditSummaryCard({
    required this.account,
    required this.balance,
    required this.entries,
  });

  final Account account;
  final int balance;
  final List<LedgerEntry> entries;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final limit = account.creditLimit;
    final statementDay = account.statementDay;
    final used = usedCredit(balance);

    return VeriCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (limit != null) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.creditLimitLabel,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  formatUserMoney(limit, account.currencyCode),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(veriRadiusSm),
              child: LinearProgressIndicator(
                value: limit > 0 ? (used / limit).clamp(0.0, 1.0) : 0.0,
                minHeight: 8,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                color: veriSemantic(context, veriBlue),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: _CreditStat(
                    label: l10n.creditUsedLabel,
                    value: formatUserMoney(used, account.currencyCode),
                  ),
                ),
                Expanded(
                  child: _CreditStat(
                    label: l10n.creditAvailableLabel,
                    value: formatUserMoney(
                      availableCredit(limit, balance) ?? 0,
                      account.currencyCode,
                    ),
                    highlight: true,
                  ),
                ),
              ],
            ),
          ],
          if (limit != null && statementDay != null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1),
            ),
          if (statementDay != null)
            _CreditStat(
              label: l10n.currentBillLabel,
              value: formatUserMoney(
                billingCycleExpenseInAccountCurrency(
                  entries,
                  account.id,
                  currentBillingCycle(statementDay, DateTime.now()),
                  account.currencyCode,
                ),
                account.currencyCode,
              ),
              hint: _billingHint(l10n, statementDay, account.dueDay),
            ),
        ],
      ),
    );
  }

  String _billingHint(AppLocalizations l10n, int statementDay, int? dueDay) {
    final parts = <String>[
      '${l10n.statementDay} ${l10n.monthlyDayLabel(statementDay)}',
      if (dueDay != null) '${l10n.dueDay} ${l10n.monthlyDayLabel(dueDay)}',
    ];
    return parts.join(' · ');
  }
}

class _CreditStat extends StatelessWidget {
  const _CreditStat({
    required this.label,
    required this.value,
    this.hint,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String? hint;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            color: highlight ? veriSemantic(context, veriBlue) : null,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (hint != null) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            hint!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ],
    );
  }
}
