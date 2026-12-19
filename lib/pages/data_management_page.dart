// 数据管理页：备份与恢复的入口中枢。具体流程在四个 part 里：
// 共享命令（actions）、本地备份、云备份、备份设置；账单导入与初始化仍在本页。
import 'dart:async';
import 'dart:io';

import 'package:anchored_menu/anchored_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app/app_theme.dart';
import '../app/auto_save.dart';
import '../app/backup/backup_service.dart';
import '../app/backup/backup_settings.dart';
import '../app/backup/payment_import.dart';
import '../app/backup/transaction_import.dart';
import '../app/backup/webdav_client.dart';
import '../app/backup/webdav_config.dart';
import '../app/common_widgets.dart';
import '../app/currency_math.dart';
import '../app/data_file_port.dart';
import '../app/feedback.dart';
import '../app/haptics.dart';
import '../app/ledger_math.dart';
import '../l10n/app_localizations.dart';
import '../app/veri_fin_controller.dart';
import '../app/veri_fin_scope.dart';
import 'import_preview_page.dart';
import 'sheets.dart';

part 'data_management_actions.dart';
part 'data_management_backup_settings_page.dart';
part 'data_management_cloud_page.dart';
part 'data_management_dialogs.dart';
part 'data_management_local_page.dart';

const List<int> _backupIntervalOptions = <int>[1, 3, 6, 12, 24, 48, 72];
const List<int> _backupRetentionOptions = <int>[3, 5, 10, 20, 50];

class DataManagementPage extends StatelessWidget {
  const DataManagementPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: VeriPage(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: <Widget>[
              VeriHeader(
                title: l10n.dataManagement,
                subtitle: l10n.dataMgmtSubtitle,
                showBack: true,
              ),
              const SizedBox(height: 10),
              _sectionLabel(context, l10n.dataSectionBackupRestore),
              VeriCard(
                child: Column(
                  children: <Widget>[
                    SettingsRow(
                      icon: Icons.folder_outlined,
                      title: l10n.dataSectionLocalBackup,
                      trailing: controller.backupSettings.hasDirectory
                          ? l10n.configuredLabel
                          : l10n.notChosen,
                      trailingIcon: Icons.chevron_right,
                      onTap: () => _openPage(context, const LocalBackupPage()),
                    ),
                    const Divider(),
                    SettingsRow(
                      icon: Icons.cloud_outlined,
                      title: l10n.cloudBackupTitle,
                      trailing: controller.webdavConfig.isConfigured
                          ? l10n.configuredLabel
                          : l10n.notConfigured,
                      trailingIcon: Icons.chevron_right,
                      onTap: () => _openPage(context, const CloudBackupPage()),
                    ),
                    const Divider(),
                    SettingsRow(
                      icon: Icons.tune_outlined,
                      title: l10n.backupSettingsTitle,
                      trailing: _backupSettingsSummary(l10n, controller),
                      trailingIcon: Icons.chevron_right,
                      onTap: () =>
                          _openPage(context, const BackupSettingsPage()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _sectionLabel(context, l10n.dataSectionImportExport),
              VeriCard(
                child: Column(
                  children: <Widget>[
                    SettingsRow(
                      icon: Icons.account_balance_wallet_outlined,
                      title: l10n.importBillFile,
                      trailing: l10n.importBillFileHint,
                      trailingIcon: Icons.chevron_right,
                      onTap: () => _importFromPlatform(context, controller),
                    ),
                    const Divider(),
                    SettingsRow(
                      icon: Icons.file_download_outlined,
                      title: l10n.downloadCsvTemplate,
                      trailing: l10n.excelHint,
                      trailingIcon: Icons.chevron_right,
                      onTap: () => _downloadCsvTemplate(context),
                    ),
                    const Divider(),
                    SettingsRow(
                      icon: Icons.table_view_outlined,
                      title: l10n.exportTransactionsCsv,
                      trailing: l10n.excelHint,
                      trailingIcon: Icons.chevron_right,
                      onTap: () => _exportTransactionsCsv(context, controller),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _sectionLabel(context, l10n.dataSectionReset),
              VeriCard(
                child: SettingsRow(
                  icon: Icons.restart_alt,
                  title: l10n.resetData,
                  trailing: l10n.deleteAllLocal,
                  trailingIcon: Icons.chevron_right,
                  contentColor: veriSemantic(context, veriExpense),
                  onTap: () => _confirmReset(context, controller),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _downloadCsvTemplate(BuildContext context) async {
    final logger = VeriFinScope.of(context).logger;
    try {
      final saved = await downloadTextFile(
        filename: 'verifin-import-template.csv',
        content: transactionCsvTemplate(),
        mimeType: 'text/csv',
      );
      if (saved && context.mounted) {
        _notify(
          context,
          message: AppLocalizations.of(context).csvTemplateSaved,
          tone: VeriFeedbackTone.success,
        );
      }
    } catch (error) {
      logger?.error('CSV 模板导出失败', source: 'export', error: error);
      if (context.mounted) {
        _notify(
          context,
          message: AppLocalizations.of(context).csvTemplateSaveFailed,
          tone: VeriFeedbackTone.error,
          duration: VeriFeedbackDuration.long,
          priority: VeriFeedbackPriority.high,
          dedupeKey: 'csv-template-export',
        );
      }
    }
  }

  Future<void> _exportTransactionsCsv(
    BuildContext context,
    VeriFinController controller,
  ) async {
    try {
      final saved = await downloadTextFile(
        filename: 'verifin-transactions.csv',
        content: transactionCsvExport(
          entries: controller.entries,
          accounts: controller.accounts,
          categories: controller.categories,
          tags: controller.tags,
          baseCurrencyCode: controller.activeBook.baseCurrencyCode,
        ),
        mimeType: 'text/csv',
      );
      if (saved && context.mounted) {
        VeriHaptics.commit();
        _notify(
          context,
          message: AppLocalizations.of(context).transactionsCsvExported,
          tone: VeriFeedbackTone.success,
        );
      }
    } catch (error) {
      controller.logger?.error('交易 CSV 导出失败', source: 'export', error: error);
      VeriHaptics.emphasis();
      if (context.mounted) {
        _notify(
          context,
          message: AppLocalizations.of(context).transactionsCsvExportFailed,
          tone: VeriFeedbackTone.error,
          duration: VeriFeedbackDuration.long,
          priority: VeriFeedbackPriority.high,
          dedupeKey: 'transactions-csv-export',
        );
      }
    }
  }

  /// 平台优先导入流程：先选账单来源，再看导出引导，最后选文件解析。
  Future<void> _importFromPlatform(
    BuildContext context,
    VeriFinController controller,
  ) async {
    final platform = await _pickImportPlatform(context);
    if (platform == null || !context.mounted) {
      return;
    }
    final proceed = await _showBillImportGuide(context, platform);
    if (proceed != true || !context.mounted) {
      return;
    }
    await _runPlatformImport(context, controller, platform);
  }

  Future<ImportPlatform?> _pickImportPlatform(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // 第三方记账软件 / 支付平台各有独立入口，成组展示在上；本应用 CSV 模板单独一组在下。
    final softwareItems = <_PlatformOption>[
      _PlatformOption(
        ImportPlatform.alipay,
        Icons.account_balance_wallet_outlined,
        l10n.platformAlipay,
        l10n.platformAlipayHint,
        assetPath: 'assets/import_icons/alipay.png',
      ),
      _PlatformOption(
        ImportPlatform.wechat,
        Icons.chat_bubble_outline,
        l10n.platformWechat,
        l10n.platformWechatHint,
        assetPath: 'assets/import_icons/wechat.png',
      ),
      _PlatformOption(
        ImportPlatform.mint,
        Icons.eco_outlined,
        l10n.platformMint,
        l10n.platformMintHint,
        assetPath: 'assets/import_icons/mint.png',
      ),
      _PlatformOption(
        ImportPlatform.yimuBill,
        Icons.menu_book_outlined,
        l10n.platformYimuBill,
        l10n.platformYimuBillHint,
        assetPath: 'assets/import_icons/yimu.png',
      ),
      _PlatformOption(
        ImportPlatform.yimuTransfer,
        Icons.swap_horiz_outlined,
        l10n.platformYimuTransfer,
        l10n.platformYimuTransferHint,
        assetPath: 'assets/import_icons/yimu.png',
      ),
      _PlatformOption(
        ImportPlatform.qianji,
        Icons.book_outlined,
        l10n.platformQianji,
        l10n.platformQianjiHint,
        assetPath: 'assets/import_icons/qianji.png',
      ),
      _PlatformOption(
        ImportPlatform.suishouji,
        Icons.note_alt_outlined,
        l10n.platformSuishouji,
        l10n.platformSuishoujiHint,
        assetPath: 'assets/import_icons/suishouji.svg',
      ),
      _PlatformOption(
        ImportPlatform.tally,
        Icons.receipt_long_outlined,
        l10n.platformTally,
        l10n.platformTallyHint,
        assetPath: 'assets/import_icons/tally.png',
      ),
    ];
    final csvTemplateItem = _PlatformOption(
      ImportPlatform.csvTemplate,
      Icons.table_chart_outlined,
      l10n.platformCsvTemplate,
      l10n.platformCsvTemplateHint,
    );
    Widget optionTile(_PlatformOption item) => InkWell(
      onTap: () => Navigator.of(context).pop(item.platform),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        // 图标与「标题+副标题」整体垂直居中（Row 默认 center 对齐），
        // 不依赖 ListTile 带副标题时的内部对齐规则。
        child: Row(
          children: <Widget>[
            _platformLeading(item),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.title,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    Widget groupLabel(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
    return showVeriModalSheet<ImportPlatform>(
      context: context,
      showDragHandle: true,
      // 平台较多时弹窗内容可能超过默认高度：开启可滚动并把列表放进滚动区，
      // 表头固定、列表内部滚动，避免溢出且无法滑动。
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
              child: Text(
                l10n.selectBillSource,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                l10n.selectBillSourceHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            // 温和提示：各平台导出字段有限，部分账户信息导入后可能与原软件不完全一致。
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(veriRadiusMd),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.selectBillSourceNotice,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    groupLabel(l10n.importGroupSoftware),
                    for (final item in softwareItems) optionTile(item),
                    const Divider(height: 16),
                    groupLabel(l10n.importGroupCsv),
                    optionTile(csvTemplateItem),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 平台选项前的图标：有品牌图标用圆角 PNG/SVG，否则回退矢量图标；统一占 32×32
  /// 方框，各行文字左边缘对齐。
  Widget _platformLeading(_PlatformOption item) {
    final assetPath = item.assetPath;
    final Widget child = assetPath == null
        ? Icon(item.icon, size: 28)
        : ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: assetPath.endsWith('.svg')
                ? SvgPicture.asset(
                    assetPath,
                    width: 32,
                    height: 32,
                    fit: BoxFit.cover,
                  )
                : Image.asset(
                    assetPath,
                    width: 32,
                    height: 32,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                  ),
          );
    return SizedBox(width: 32, height: 32, child: Center(child: child));
  }

  String _platformLabel(BuildContext context, ImportPlatform platform) {
    final l10n = AppLocalizations.of(context);
    return switch (platform) {
      ImportPlatform.alipay => l10n.platformAlipay,
      ImportPlatform.wechat => l10n.platformWechat,
      ImportPlatform.mint => l10n.platformMint,
      ImportPlatform.yimuBill => l10n.platformYimuBill,
      ImportPlatform.yimuTransfer => l10n.platformYimuTransfer,
      ImportPlatform.qianji => l10n.platformQianji,
      ImportPlatform.suishouji => l10n.platformSuishouji,
      ImportPlatform.tally => l10n.platformTally,
      ImportPlatform.csvTemplate => l10n.platformCsvTemplate,
    };
  }

  String _platformGuide(BuildContext context, ImportPlatform platform) {
    final l10n = AppLocalizations.of(context);
    return switch (platform) {
      ImportPlatform.alipay => l10n.alipayImportGuide,
      ImportPlatform.wechat => l10n.wechatImportGuide,
      ImportPlatform.mint => l10n.mintImportGuide,
      ImportPlatform.yimuBill => l10n.yimuBillImportGuide,
      ImportPlatform.yimuTransfer => l10n.yimuTransferImportGuide,
      ImportPlatform.qianji => l10n.qianjiImportGuide,
      ImportPlatform.suishouji => l10n.suishoujiImportGuide,
      ImportPlatform.tally => l10n.tallyImportGuide,
      ImportPlatform.csvTemplate => l10n.csvTemplateImportGuide,
    };
  }

  Future<bool?> _showBillImportGuide(
    BuildContext context,
    ImportPlatform platform,
  ) {
    final l10n = AppLocalizations.of(context);
    return showSolidDialog<bool>(
      context: context,
      builder: (dialogContext) => SolidDialog(
        title: l10n.billImportGuideTitle(_platformLabel(context, platform)),
        icon: Icons.help_outline_rounded,
        tone: SolidDialogTone.info,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(_platformGuide(context, platform)),
            const SizedBox(height: 12),
            Text(
              l10n.billImportCommonNote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: <SolidDialogAction>[
          SolidDialogAction(
            label: l10n.commonCancel,
            onPressed: (context) => Navigator.of(context).pop(false),
          ),
          SolidDialogAction(
            label: l10n.chooseFile,
            kind: SolidDialogActionKind.primary,
            onPressed: (context) => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
  }

  Future<void> _runPlatformImport(
    BuildContext context,
    VeriFinController controller,
    ImportPlatform platform,
  ) async {
    try {
      final bytes = await pickImportBytes(
        extensions: platform.fileExtensions,
        label: _platformLabel(context, platform),
      );
      if (bytes == null) {
        return;
      }
      if (bytes.isEmpty) {
        if (context.mounted) {
          _notify(
            context,
            message: AppLocalizations.of(context).fileEmptyError,
            tone: VeriFeedbackTone.warning,
          );
        }
        return;
      }
      // 先只解析、不落库，进入导入预览页让用户核对 / 排除 / 编辑后再确认。
      // 文件解码只做一次；缺汇率时补完只重建计划（纯内存），不重新解析整份账单。
      final parsed = await controller.parsePlatformImportRecordsAsync(
        platform,
        bytes,
      );
      if (!context.mounted) {
        return;
      }
      var plan = controller.buildPlatformImportPlanFromParsed(parsed);
      final rateOverrides = await _resolveImportRates(
        context,
        controller,
        plan,
      );
      if (!context.mounted) {
        return;
      }
      if (rateOverrides.isNotEmpty) {
        plan = controller.buildPlatformImportPlanFromParsed(
          parsed,
          rateOverrides: rateOverrides,
        );
      }
      // 既无交易、也无可创建账户（Tally 携带余额的账户）时才算空。
      if (plan.importedCount == 0 && plan.standaloneAccountIds.isEmpty) {
        // 无可导入内容：有错误行则列出，否则提示空。
        if (plan.errorCount > 0) {
          await _showImportResult(context, plan);
        } else {
          _notify(
            context,
            message: AppLocalizations.of(context).importPreviewNothingToImport,
          );
        }
        return;
      }
      final result = await Navigator.of(context).push<ImportPreviewResult>(
        MaterialPageRoute<ImportPreviewResult>(
          builder: (_) => ImportPreviewPage(
            plan: plan,
            sourceLabel: _platformLabel(context, platform),
          ),
        ),
      );
      if (result == null ||
          (result.entries.isEmpty && result.alwaysCreateAccountIds.isEmpty) ||
          !context.mounted) {
        return;
      }
      final applied = await controller.applyImportEntries(
        entries: result.entries,
        candidateAccounts: result.candidateAccounts,
        candidateCategories: result.candidateCategories,
        candidateTags: result.candidateTags,
        alwaysCreateAccountIds: result.alwaysCreateAccountIds,
        candidateExchangeRates: result.candidateExchangeRates,
      );
      if (!context.mounted) {
        return;
      }
      if (!applied) {
        unawaited(
          VeriFeedbackHost.of(context).showMessage(
            message: AppLocalizations.of(context).importValidationFailed,
            tone: VeriFeedbackTone.error,
            duration: VeriFeedbackDuration.long,
          ),
        );
        return;
      }
      final l10n = AppLocalizations.of(context);
      final suffix = plan.errorCount > 0
          ? l10n.skippedRows(plan.errorCount)
          : '';
      // 纯账户导入（无交易）时提示导入的账户数，否则提示交易笔数。
      final summary = result.entries.isEmpty
          ? l10n.importedAccounts(result.alwaysCreateAccountIds.length)
          : l10n.importedEntries(result.entries.length);
      _notify(
        context,
        message: '$summary$suffix',
        tone: VeriFeedbackTone.success,
      );
    } on FormatException catch (error) {
      controller.logger?.error('账单导入格式错误', source: 'import', error: error);
      if (context.mounted) {
        _notify(
          context,
          message: AppLocalizations.of(
            context,
          ).importFailedWithMessage(error.message),
          tone: VeriFeedbackTone.error,
          duration: VeriFeedbackDuration.long,
          priority: VeriFeedbackPriority.high,
          dedupeKey: 'platform-import-${platform.name}',
        );
      }
    } catch (error) {
      controller.logger?.error('账单导入失败', source: 'import', error: error);
      if (context.mounted) {
        _notify(
          context,
          message: AppLocalizations.of(context).importFailedCheckFile,
          tone: VeriFeedbackTone.error,
          duration: VeriFeedbackDuration.long,
          priority: VeriFeedbackPriority.high,
          dedupeKey: 'platform-import-${platform.name}',
        );
      }
    }
  }

  Future<Map<String, double>> _resolveImportRates(
    BuildContext context,
    VeriFinController controller,
    ImportPlan plan,
  ) async {
    final unresolvedCodes = <String>{
      for (final issue in plan.conversionIssues)
        if (issue.record.rateToBase == null &&
            issue.currencyCode != controller.activeBook.baseCurrencyCode)
          issue.currencyCode,
    };
    if (unresolvedCodes.isEmpty) return const <String, double>{};

    final overrides = <String, double>{};
    for (final code in unresolvedCodes) {
      if (!context.mounted) break;
      final l10n = AppLocalizations.of(context);
      final rate = await showNumberPadSheet(
        context,
        title: l10n.exchangeRateInputTitle(
          code,
          controller.activeBook.baseCurrencyCode,
        ),
        maxFractionDigits: 10,
      );
      if (rate != null && isValidExchangeRate(rate)) {
        overrides[code] = rate;
      }
    }
    return overrides;
  }

  Future<void> _showImportResult(BuildContext context, ImportPlan plan) {
    final skipped = <({int line, String message})>[
      for (final error in plan.errors)
        (line: error.line, message: error.message),
      for (final issue in plan.conversionIssues)
        (line: issue.line, message: issue.message),
    ];
    final lines = skipped
        .take(10)
        .map((e) => AppLocalizations.of(context).lineError(e.line, e.message))
        .join('\n');
    final more = plan.errorCount > 10
        ? AppLocalizations.of(context).moreLines(plan.errorCount - 10)
        : '';
    final hasErrors = plan.errorCount > 0;
    return showSolidDialog<void>(
      context: context,
      builder: (dialogContext) => SolidDialog(
        title: plan.importedCount == 0
            ? AppLocalizations.of(context).importNothingTitle
            : AppLocalizations.of(context).importDoneTitle(plan.importedCount),
        icon: hasErrors
            ? Icons.warning_amber_rounded
            : Icons.check_circle_outline_rounded,
        tone: hasErrors ? SolidDialogTone.warning : SolidDialogTone.info,
        content: Text(
          hasErrors
              ? AppLocalizations.of(context).skippedFollowing('$lines$more')
              : AppLocalizations.of(context).allImported,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
        ),
        actions: <SolidDialogAction>[
          SolidDialogAction(
            label: AppLocalizations.of(context).gotIt,
            kind: SolidDialogActionKind.primary,
            onPressed: (context) => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

/// 页面内分区的说明文字（非交互）。
Widget _hintText(BuildContext context, String text) {
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
        height: 1.5,
      ),
    ),
  );
}

Widget _sectionLabel(BuildContext context, String text) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// 打开数据管理下的二级页面。
void _openPage(BuildContext context, Widget page) {
  Navigator.of(
    context,
  ).push<void>(MaterialPageRoute<void>(builder: (_) => page));
}

/// 首层「备份设置」行的状态摘要：手动 / 频率 / 缺目的地。
String _backupSettingsSummary(
  AppLocalizations l10n,
  VeriFinController controller,
) {
  final settings = controller.backupSettings;
  final webdav = controller.webdavConfig;
  final hasDestination =
      settings.hasDirectory || (webdav.isConfigured && webdav.autoUpload);
  if (settings.frequency != BackupFrequency.manual && !hasDestination) {
    return l10n.backupDestinationNeeded;
  }
  return settings.frequency.label(l10n);
}

Future<void> _confirmReset(
  BuildContext context,
  VeriFinController controller,
) async {
  if (!await confirmResetAllData(context) || !context.mounted) {
    return;
  }
  final reset = await controller.resetAllData();
  VeriHaptics.emphasis();
  if (!context.mounted) {
    return;
  }
  if (!reset) {
    _notify(
      context,
      message: AppLocalizations.of(context).saveFailed,
      tone: VeriFeedbackTone.error,
      duration: VeriFeedbackDuration.long,
      priority: VeriFeedbackPriority.high,
      dedupeKey: 'reset-data',
    );
    return;
  }
  Navigator.of(context).pop();
}

class _PlatformOption {
  const _PlatformOption(
    this.platform,
    this.icon,
    this.title,
    this.subtitle, {
    this.assetPath,
  });

  final ImportPlatform platform;

  /// 无品牌图标时的回退矢量图标（如「其他 CSV」）。
  final IconData icon;
  final String title;
  final String subtitle;

  /// 软件品牌图标资源路径（PNG/SVG）；为 null 时回退到 [icon]。
  /// 注意：这是记账/支付软件的品牌图标，与账户图标（`assets/account_icons/`）不同。
  final String? assetPath;
}
