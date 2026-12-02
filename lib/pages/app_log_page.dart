import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/app_theme.dart';
import '../app/common_widgets.dart';
import '../app/feedback.dart';
import '../app/logging/app_logger.dart';
import '../app/veri_fin_scope.dart';
import '../l10n/app_localizations.dart';

/// 软件日志页：倒序展示最近的错误与关键事件，支持一键复制全部（方便用户反馈时
/// 发给开发者）与清空。日志为设备本地、不进备份。
class AppLogPage extends StatelessWidget {
  const AppLogPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    final l10n = AppLocalizations.of(context);
    final logger = controller.logger;

    return Scaffold(
      body: SafeArea(
        child: VeriPage(
          child: logger == null
              ? _buildEmpty(context, l10n)
              : AnimatedBuilder(
                  animation: logger,
                  builder: (context, _) => _buildContent(context, l10n, logger),
                ),
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
      children: <Widget>[
        VeriHeader(
          title: l10n.appLog,
          subtitle: l10n.appLogSubtitle,
          showBack: true,
        ),
        const SizedBox(height: 40),
        Center(
          child: Text(
            l10n.appLogEmpty,
            style: TextStyle(color: Theme.of(context).hintColor),
          ),
        ),
      ],
    );
  }

  Widget _buildContent(
    BuildContext context,
    AppLocalizations l10n,
    AppLogger logger,
  ) {
    final records = logger.records;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
      children: <Widget>[
        VeriHeader(
          title: l10n.appLog,
          subtitle: l10n.appLogSubtitle,
          showBack: true,
          actions: <Widget>[
            IconButton(
              tooltip: l10n.appLogCopyAll,
              onPressed: records.isEmpty
                  ? null
                  : () => _copyAll(context, l10n, logger),
              icon: const Icon(Icons.copy_all_outlined),
            ),
            IconButton(
              tooltip: l10n.appLogClear,
              onPressed: records.isEmpty
                  ? null
                  : () => _confirmClear(context, l10n, logger),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (records.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(
              child: Text(
                l10n.appLogEmpty,
                style: TextStyle(color: Theme.of(context).hintColor),
              ),
            ),
          )
        else ...<Widget>[
          VeriCard(
            // 垂直内边距压到 8：行本身还有 10 的上下留白，首尾行再收窄，
            // 避免「卡片内边距 + 行内边距」叠加出过大的空白。
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: <Widget>[
                for (var i = 0; i < records.length; i++) ...<Widget>[
                  if (i > 0) const Divider(height: 1),
                  _LogTile(
                    record: records[i],
                    isFirst: i == 0,
                    isLast: i == records.length - 1,
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _copyAll(
    BuildContext context,
    AppLocalizations l10n,
    AppLogger logger,
  ) async {
    final feedback = VeriFeedbackHost.of(context);
    await Clipboard.setData(ClipboardData(text: logger.exportText()));
    unawaited(
      feedback.showMessage(
        message: l10n.appLogCopied,
        tone: VeriFeedbackTone.success,
        duration: VeriFeedbackDuration.short,
      ),
    );
  }

  Future<void> _confirmClear(
    BuildContext context,
    AppLocalizations l10n,
    AppLogger logger,
  ) async {
    final confirmed = await showVeriConfirmDialog(
      context,
      title: l10n.appLogClear,
      message: l10n.appLogClearConfirm,
      confirmLabel: l10n.clearLabel,
      destructive: true,
    );
    if (confirmed) {
      logger.clear();
    }
  }
}

class _LogTile extends StatefulWidget {
  const _LogTile({
    required this.record,
    this.isFirst = false,
    this.isLast = false,
  });

  final AppLogRecord record;
  final bool isFirst;
  final bool isLast;

  @override
  State<_LogTile> createState() => _LogTileState();
}

class _LogTileState extends State<_LogTile> {
  bool _expanded = false;

  AppLogRecord get record => widget.record;

  bool get _hasStack {
    final stack = record.stack;
    return stack != null && stack.isNotEmpty;
  }

  Future<void> _copy() async {
    final l10n = AppLocalizations.of(context);
    await Clipboard.setData(
      ClipboardData(text: AppLogger.exportRecord(record)),
    );
    if (!mounted) {
      return;
    }
    unawaited(
      VeriFeedbackHost.of(context).showMessage(
        message: l10n.appLogCopied,
        tone: VeriFeedbackTone.success,
        duration: VeriFeedbackDuration.short,
        dedupeKey: 'app-log-copy',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = switch (record.level) {
      AppLogLevel.error => veriSemantic(context, veriExpense),
      AppLogLevel.warning => veriLogWarning,
      AppLogLevel.info => Theme.of(context).hintColor,
    };
    final time = record.time;
    final stamp =
        '${time.year}-${_two(time.month)}-${_two(time.day)} '
        '${_two(time.hour)}:${_two(time.minute)}:${_two(time.second)}';
    final muted = Theme.of(context).hintColor;
    return InkWell(
      onTap: _hasStack ? () => setState(() => _expanded = !_expanded) : null,
      borderRadius: BorderRadius.circular(veriRadiusSm),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          4,
          widget.isFirst ? 2 : 10,
          4,
          widget.isLast ? 2 : 10,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // 圆点必须和级别文字同处一行：放进外层 Row 时按钮的 26dp 高度会
            // 把文字压到行中间，圆点看起来悬在标题上方。
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  record.level.name.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                if (record.source != null &&
                    record.source!.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 6),
                  // 必须用 Expanded（而非 Flexible）：Flexible 与 Spacer 同为
                  // flex 子项会平分剩余空间，来源文字用不完的那一半会留在行尾，
                  // 时间和复制按钮就贴不到右边。
                  Expanded(
                    child: Text(
                      record.source!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  ),
                ] else
                  const Spacer(),
                // 时间戳上限：窄屏或系统字号放大时截断秒数，不能把右侧按钮挤出卡片。
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: _logStampMaxWidth,
                  ),
                  child: Text(
                    stamp,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                ),
                const SizedBox(width: 6),
                _TileAction(
                  tooltip: l10n.appLogCopyRecord,
                  icon: Icons.copy_all_outlined,
                  onPressed: _copy,
                ),
                if (_hasStack)
                  _TileAction(
                    tooltip: l10n.appLogDetails,
                    icon: _expanded ? Icons.expand_less : Icons.expand_more,
                    onPressed: () => setState(() => _expanded = !_expanded),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            // 与级别文字左对齐（圆点 8 + 间距 8）。
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Text(record.message, style: const TextStyle(fontSize: 13)),
            ),
            if (_expanded && _hasStack) ...<Widget>[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 240),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(veriRadiusSm),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      record.stack!,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _two(int value) => value.toString().padLeft(2, '0');
}

/// 时间戳的最大宽度（`yyyy-MM-dd HH:mm:ss` 在 11px 下约 114dp）。
const double _logStampMaxWidth = 140;

/// 日志行右侧的小动作钮：固定紧凑尺寸，不把标题行撑高。
class _TileAction extends StatelessWidget {
  const _TileAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 17),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: const Size(28, 28),
        maximumSize: const Size(28, 28),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
