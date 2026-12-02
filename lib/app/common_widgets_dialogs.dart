part of 'common_widgets.dart';

// 弹窗域：应用统一的自绘弹窗外壳与 helper。
//
// 不再使用 Material `AlertDialog`：它的默认圆角、内边距和按钮布局与应用设计
// 语言不一致。这里只保留 Material 的按钮组件（`FilledButton` / `TextButton`），
// 卡片、标题、间距、遮罩和转场全部由本项目控制。

/// 弹窗语义色调，决定顶部状态图标的颜色与浅色底。
enum VeriDialogTone { neutral, info, warning, danger }

/// 弹窗底部按钮的主次与危险程度。
enum VeriDialogActionKind {
  /// 次要操作：浅底文字按钮（取消、关闭、稍后）。
  secondary,

  /// 主操作：实心主色按钮。
  primary,

  /// 破坏性主操作：实心红色按钮（删除、清空、重置）。
  destructive,

  /// 破坏性但不应抢主操作：浅底红字（不保存并退出）。
  destructiveText,
}

/// 一个弹窗按钮。回调收到弹窗自己的 context，调用方自行 `pop` 并回传结果。
class VeriDialogAction {
  const VeriDialogAction({
    required this.label,
    this.onPressed,
    this.kind = VeriDialogActionKind.secondary,
  });

  final String label;
  final void Function(BuildContext dialogContext)? onPressed;
  final VeriDialogActionKind kind;
}

/// 应用统一弹窗外壳：实色卡片、24dp 圆角、可选状态图标、等宽并排按钮。
///
/// 由 [showVeriDialog] 推入路由；内容较长时自动滚动并限制高度，键盘弹出时整体
/// 上移。不需要弹窗时不要直接嵌入页面。
class VeriDialog extends StatelessWidget {
  const VeriDialog({
    super.key,
    this.title,
    this.message,
    this.content,
    this.icon,
    this.tone = VeriDialogTone.neutral,
    this.actions = const <VeriDialogAction>[],
    this.maxWidth = 360,
  });

  final String? title;
  final String? message;
  final Widget? content;
  final IconData? icon;
  final VeriDialogTone tone;
  final List<VeriDialogAction> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final toneColor = switch (tone) {
      VeriDialogTone.neutral => theme.colorScheme.primary,
      VeriDialogTone.info => theme.colorScheme.primary,
      VeriDialogTone.warning => veriSemantic(context, veriWarning),
      VeriDialogTone.danger => veriSemantic(context, veriExpense),
    };
    // 全局输入框是「填充 + 无边框」，填充色与弹窗卡片同为纯白（深色下也同为
    // 卡片色），未聚焦时输入框会整块消失。弹窗内改用浅一档的填充色加细描边，
    // 让账号/密码这类未聚焦字段保持可见；页面表单不受影响。
    final dialogFieldTheme = theme.inputDecorationTheme.copyWith(
      fillColor: isDark ? veriSurfaceDark : veriSurfaceAltLight,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(veriRadiusMd),
        borderSide: BorderSide(
          color: isDark ? Colors.white.withValues(alpha: 0.12) : veriLine,
        ),
      ),
    );
    return SafeArea(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth,
                maxHeight: media.size.height * 0.82,
              ),
              // 用 Material 而不是带背景色的 Container：ListTile / InkWell 的
              // 水波必须画在 Material 上，否则会触发「背景被 DecoratedBox 遮住」。
              child: SizedBox(
                width: double.infinity,
                child: Material(
                  color: veriContentSurfaceColor(theme.brightness),
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(veriRadiusXl),
                    side: BorderSide(
                      color: (isDark ? Colors.white : veriInk).withValues(
                        alpha: 0.06,
                      ),
                    ),
                  ),
                  child: Theme(
                    key: const ValueKey('veri_dialog_theme'),
                    data: theme.copyWith(
                      inputDecorationTheme: dialogFieldTheme,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (icon != null || title != null) ...<Widget>[
                            Row(
                              children: <Widget>[
                                if (icon != null) ...<Widget>[
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: toneColor.withValues(
                                        alpha: isDark ? 0.2 : 0.1,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      icon,
                                      size: 21,
                                      color: toneColor,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                ],
                                if (title != null)
                                  Expanded(
                                    child: Text(
                                      title!,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                            if (message != null || content != null)
                              const SizedBox(height: 12),
                          ],
                          if (message != null)
                            Text(
                              message!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.5,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.66,
                                ),
                              ),
                            ),
                          if (content != null) ...<Widget>[
                            if (message != null) const SizedBox(height: 14),
                            Flexible(
                              child: SingleChildScrollView(child: content),
                            ),
                          ],
                          if (actions.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 18),
                            _VeriDialogActions(actions: actions),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VeriDialogActions extends StatelessWidget {
  const _VeriDialogActions({required this.actions});

  final List<VeriDialogAction> actions;

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[
      for (final action in actions) _VeriDialogButton(action: action),
    ];
    if (buttons.length == 1) {
      return SizedBox(width: double.infinity, child: buttons.single);
    }
    if (buttons.length == 2) {
      return Row(
        children: <Widget>[
          Expanded(child: buttons[0]),
          const SizedBox(width: 10),
          Expanded(child: buttons[1]),
        ],
      );
    }
    return Column(
      children: <Widget>[
        for (var i = 0; i < buttons.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: buttons[i]),
        ],
      ],
    );
  }
}

class _VeriDialogButton extends StatelessWidget {
  const _VeriDialogButton({required this.action});

  final VeriDialogAction action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onPressed = action.onPressed;
    final enabled = onPressed != null;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(veriRadiusMd),
    );
    final textStyle = theme.textTheme.labelLarge?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w700,
    );
    switch (action.kind) {
      case VeriDialogActionKind.secondary:
      case VeriDialogActionKind.destructiveText:
        return TextButton(
          onPressed: enabled ? () => onPressed(context) : null,
          style: TextButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            foregroundColor: action.kind == VeriDialogActionKind.destructiveText
                ? veriSemantic(context, veriExpense)
                : theme.colorScheme.onSurface.withValues(alpha: 0.78),
            shape: shape,
            textStyle: textStyle,
          ),
          child: Text(action.label),
        );
      case VeriDialogActionKind.primary:
        return FilledButton(
          onPressed: enabled ? () => onPressed(context) : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            shape: shape,
            textStyle: textStyle,
          ),
          child: Text(action.label),
        );
      case VeriDialogActionKind.destructive:
        return FilledButton(
          onPressed: enabled ? () => onPressed(context) : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            backgroundColor: veriSemantic(context, veriExpense),
            shape: shape,
            textStyle: textStyle,
          ),
          child: Text(action.label),
        );
    }
  }
}

/// 弹窗路由：自绘遮罩、淡入与 0.96→1 缩放，不经过 Material `DialogRoute`。
class _VeriDialogRoute<T> extends PopupRoute<T> {
  _VeriDialogRoute({
    required this.builder,
    required this.dismissible,
    this.barrierMessage,
  });

  final WidgetBuilder builder;
  final bool dismissible;
  final String? barrierMessage;

  @override
  bool get barrierDismissible => dismissible;

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.46);

  @override
  String? get barrierLabel => barrierMessage;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 170);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return PopScope(canPop: dismissible, child: builder(context));
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
        child: child,
      ),
    );
  }
}

/// 打开一个自绘弹窗；[builder] 返回 [VeriDialog]（或需要自定义壳的内容）。
Future<T?> showVeriDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool rootNavigator = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: rootNavigator);
  final route = _VeriDialogRoute<T>(
    builder: builder,
    dismissible: barrierDismissible,
    barrierMessage: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  );
  return navigator.push<T>(route);
}

/// 统一确认框：取消 + 确认两个等宽按钮，返回用户是否确认。
/// 遮罩点击 / 系统返回视为取消。破坏性操作用红色实心按钮与警示图标。
Future<bool> showVeriConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
  String? cancelLabel,
  bool destructive = false,
}) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showVeriDialog<bool>(
    context: context,
    builder: (dialogContext) => VeriDialog(
      title: title,
      message: message,
      icon: destructive ? Icons.warning_amber_rounded : null,
      tone: destructive ? VeriDialogTone.danger : VeriDialogTone.neutral,
      actions: <VeriDialogAction>[
        VeriDialogAction(
          label: cancelLabel ?? l10n.commonCancel,
          onPressed: (context) => Navigator.of(context).pop(false),
        ),
        VeriDialogAction(
          label: confirmLabel ?? l10n.commonConfirm,
          kind: destructive
              ? VeriDialogActionKind.destructive
              : VeriDialogActionKind.primary,
          onPressed: (context) => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// 统一只读说明框：正文 + 单个「知道了」按钮。
Future<void> showVeriInfoDialog({
  required BuildContext context,
  required String title,
  required String message,
  String? closeLabel,
}) {
  final l10n = AppLocalizations.of(context);
  return showVeriDialog<void>(
    context: context,
    builder: (dialogContext) => VeriDialog(
      title: title,
      message: message,
      icon: Icons.info_outline_rounded,
      tone: VeriDialogTone.info,
      actions: <VeriDialogAction>[
        VeriDialogAction(
          label: closeLabel ?? l10n.gotIt,
          kind: VeriDialogActionKind.primary,
          onPressed: (context) => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

/// 未保存修改的「保存 / 不保存 / 取消」三操作对话框。
/// 点遮罩或系统返回视为取消，不会隐式丢弃草稿。
Future<EditorExitDecision> showVeriUnsavedChangesDialog({
  required BuildContext context,
}) async {
  final l10n = AppLocalizations.of(context);
  final decision = await showVeriDialog<EditorExitDecision>(
    context: context,
    builder: (dialogContext) => VeriDialog(
      title: l10n.unsavedChangesTitle,
      message: l10n.unsavedChangesMessage,
      icon: Icons.edit_note_rounded,
      tone: VeriDialogTone.warning,
      actions: <VeriDialogAction>[
        VeriDialogAction(
          label: l10n.commonCancel,
          onPressed: (context) =>
              Navigator.of(context).pop(EditorExitDecision.cancel),
        ),
        VeriDialogAction(
          label: l10n.discardChanges,
          kind: VeriDialogActionKind.destructiveText,
          onPressed: (context) =>
              Navigator.of(context).pop(EditorExitDecision.discard),
        ),
        VeriDialogAction(
          label: l10n.commonSave,
          kind: VeriDialogActionKind.primary,
          onPressed: (context) =>
              Navigator.of(context).pop(EditorExitDecision.save),
        ),
      ],
    ),
  );
  return decision ?? EditorExitDecision.cancel;
}

/// 不可关闭的加载态；任务完成后按路由身份关闭，返回任务结果。
///
/// 期间若有其它入口推入了页面，不能用 `navigator.pop()` 关顶层路由——必须按
/// 本次路由身份移除，否则会误关别人的页面。
Future<T> runWithVeriLoadingDialog<T>({
  required BuildContext context,
  required Future<T> Function() task,
  String? message,
  ValueListenable<String>? progressMessage,
}) {
  final resolvedMessage =
      message ?? AppLocalizations.of(context).commonProcessing;
  return _runWithBlockingDialog<T>(
    context: context,
    builder: (context) => VeriDialog(
      content: Row(
        children: <Widget>[
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.6),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: progressMessage == null
                ? Text(resolvedMessage)
                : ValueListenableBuilder<String>(
                    valueListenable: progressMessage,
                    builder: (context, value, _) => Text(value),
                  ),
          ),
        ],
      ),
    ),
    task: task,
  );
}

/// 不可关闭的阻塞弹窗：按路由身份关闭，避免误关期间推入的其它页面。
Future<T> _runWithBlockingDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required Future<T> Function() task,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = _VeriDialogRoute<void>(dismissible: false, builder: builder);
  final pushed = navigator.push<void>(route);
  try {
    return await task();
  } finally {
    if (route.isActive) {
      navigator.removeRoute(route);
    } else {
      unawaited(
        pushed.whenComplete(() {
          if (route.isActive) {
            navigator.removeRoute(route);
          }
        }),
      );
    }
  }
}

/// 可确定/不确定进度的阻塞弹窗；取消只置位回调，任务结束后按路由身份关闭。
class VeriProgress {
  const VeriProgress({required this.label, this.fraction});

  final String label;
  final double? fraction;
}

Future<T> runWithVeriProgressDialog<T>({
  required BuildContext context,
  required String title,
  required ValueListenable<VeriProgress?> progress,
  required Future<T> Function() task,
  VoidCallback? onCancel,
}) {
  final l10n = AppLocalizations.of(context);
  return _runWithBlockingDialog<T>(
    context: context,
    builder: (context) => VeriDialog(
      title: title,
      content: _VeriProgressBody(progress: progress),
      actions: onCancel == null
          ? const <VeriDialogAction>[]
          : <VeriDialogAction>[
              VeriDialogAction(
                label: l10n.commonCancel,
                onPressed: (_) => onCancel(),
              ),
            ],
    ),
    task: task,
  );
}

class _VeriProgressBody extends StatelessWidget {
  const _VeriProgressBody({required this.progress});

  final ValueListenable<VeriProgress?> progress;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VeriProgress?>(
      valueListenable: progress,
      builder: (context, value, _) {
        final fraction = value?.fraction;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              value?.label ?? '',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(height: 1.45),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest,
              ),
            ),
            if (fraction != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                '${(fraction * 100).round()}%',
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.58),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
