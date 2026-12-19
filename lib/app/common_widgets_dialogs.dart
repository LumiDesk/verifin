part of 'common_widgets.dart';

// 弹窗域：通用的实色弹窗外壳、路由、按钮与通用 helper 都由共享包
// `package:solid_dialog` 提供（见 common_widgets.dart 的导入与 re-export）。
//
// 这里只保留应用专用的薄封装：
// - 默认按钮文案取应用本地化（`确认` / `知道了` / `正在处理…` 等，与
//   MaterialLocalizations 的默认文案可能不同）；
// - `showVeriUnsavedChangesDialog` 返回应用的 `EditorExitDecision`。
// 页面需要自定义内容时直接用共享包的 `showSolidDialog` + `SolidDialog`。

/// 统一确认框：取消 + 确认两个等宽按钮，返回用户是否确认。
/// 遮罩点击 / 系统返回视为取消。破坏性操作用红色实心按钮与警示图标。
Future<bool> showVeriConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
  String? cancelLabel,
  bool destructive = false,
}) {
  final l10n = AppLocalizations.of(context);
  return showSolidConfirmDialog(
    context: context,
    title: title,
    message: message,
    confirmLabel: confirmLabel ?? l10n.commonConfirm,
    cancelLabel: cancelLabel ?? l10n.commonCancel,
    destructive: destructive,
  );
}

/// 统一只读说明框：正文 + 单个「知道了」按钮。
Future<void> showVeriInfoDialog({
  required BuildContext context,
  required String title,
  required String message,
  String? closeLabel,
}) {
  final l10n = AppLocalizations.of(context);
  return showSolidInfoDialog(
    context: context,
    title: title,
    message: message,
    closeLabel: closeLabel ?? l10n.gotIt,
  );
}

/// 未保存修改的「保存 / 不保存 / 取消」三操作对话框。
/// 点遮罩或系统返回视为取消，不会隐式丢弃草稿。
Future<EditorExitDecision> showVeriUnsavedChangesDialog({
  required BuildContext context,
}) async {
  final l10n = AppLocalizations.of(context);
  final decision = await showSolidDialog<EditorExitDecision>(
    context: context,
    builder: (dialogContext) => SolidDialog(
      title: l10n.unsavedChangesTitle,
      message: l10n.unsavedChangesMessage,
      icon: Icons.edit_note_rounded,
      tone: SolidDialogTone.warning,
      actions: <SolidDialogAction>[
        SolidDialogAction(
          label: l10n.commonCancel,
          onPressed: (context) =>
              Navigator.of(context).pop(EditorExitDecision.cancel),
        ),
        SolidDialogAction(
          label: l10n.discardChanges,
          kind: SolidDialogActionKind.destructiveText,
          onPressed: (context) =>
              Navigator.of(context).pop(EditorExitDecision.discard),
        ),
        SolidDialogAction(
          label: l10n.commonSave,
          kind: SolidDialogActionKind.primary,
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
/// 默认文案「正在处理…」来自应用本地化；通用实现见共享包的
/// `runWithSolidLoadingDialog`，取消/关闭语义以该实现为准。
Future<T> runWithVeriLoadingDialog<T>({
  required BuildContext context,
  required Future<T> Function() task,
  String? message,
  ValueListenable<String>? progressMessage,
}) {
  final resolvedMessage =
      message ?? AppLocalizations.of(context).commonProcessing;
  return runWithSolidLoadingDialog<T>(
    context: context,
    message: resolvedMessage,
    progressMessage: progressMessage,
    task: task,
  );
}

/// 可确定/不确定进度的阻塞弹窗；取消只置位回调，任务结束后按路由身份关闭。
///
/// 通用实现见共享包的 `runWithSolidProgressDialog`；这里补上应用本地化的
/// 取消文案，并保留 `ValueListenable<SolidDialogProgress?>` 的调用形态。
Future<T> runWithVeriProgressDialog<T>({
  required BuildContext context,
  required String title,
  required ValueListenable<SolidDialogProgress?> progress,
  required Future<T> Function() task,
  VoidCallback? onCancel,
}) {
  return runWithSolidProgressDialog<T>(
    context: context,
    title: title,
    progress: progress,
    task: task,
    onCancel: onCancel,
    cancelLabel: AppLocalizations.of(context).commonCancel,
  );
}
