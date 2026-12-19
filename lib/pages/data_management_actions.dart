part of 'data_management_page.dart';

// 备份、恢复与云上传等显式命令的共享实现：数据管理中枢页与三个备份子页共用。
// 这些函数只接收 context 与 controller，不持有页面状态。

String _lastBackupLabel(AppLocalizations l10n, BackupSettings settings) {
  final last = settings.lastBackupAt;
  if (last == null) {
    return l10n.neverBackedUp;
  }
  String two(int v) => v.toString().padLeft(2, '0');
  return l10n.lastBackupAt(
    '${last.year}-${two(last.month)}-${two(last.day)} '
    '${two(last.hour)}:${two(last.minute)}',
  );
}

void _notify(
  BuildContext context, {
  required String message,
  VeriFeedbackTone tone = VeriFeedbackTone.info,
  VeriFeedbackDuration duration = VeriFeedbackDuration.standard,
  VeriFeedbackPriority priority = VeriFeedbackPriority.normal,
  String? dedupeKey,
}) {
  unawaited(
    VeriFeedbackHost.of(context).showMessage(
      message: message,
      tone: tone,
      duration: duration,
      priority: priority,
      dedupeKey: dedupeKey,
    ),
  );
}

Future<void> _chooseBackupDirectory(
  BuildContext context,
  VeriFinController controller,
) async {
  try {
    final picked = await BackupService.chooseDirectory();
    if (picked == null || !context.mounted) {
      return;
    }
    controller.setBackupDirectory(picked.uri, picked.label);
    _notify(
      context,
      message: AppLocalizations.of(context).chosenBackupDir(picked.label),
      tone: VeriFeedbackTone.success,
    );
  } catch (error) {
    controller.logger?.error('选择备份目录失败', source: 'backup', error: error);
    if (context.mounted) {
      _notify(
        context,
        message: _backupErrorText(AppLocalizations.of(context), error),
        tone: VeriFeedbackTone.error,
        duration: VeriFeedbackDuration.long,
        priority: VeriFeedbackPriority.high,
        dedupeKey: 'backup-directory',
      );
    }
  }
}

/// 以阻塞进度对话框执行 [task]：显示阶段进度、百分比与取消按钮。
///
/// 返回任务结果；用户取消或任务抛出 [BackupCancelledException] 时返回 null
/// （调用方据此提示「已取消」）。对话框与进度状态在 finally 中统一收尾。
Future<T?> _runWithProgress<T>(
  BuildContext context,
  VeriFinController controller,
  String title,
  Future<T> Function(bool Function() isCancelled) task,
) async {
  final l10n = AppLocalizations.of(context);
  final cancellation = BackupCancellation();
  final progress = ValueNotifier<SolidDialogProgress?>(
    SolidDialogProgress(label: l10n.commonProcessing),
  );
  void syncProgress() {
    final current = controller.backupProgressListenable.value;
    if (current == null) {
      return;
    }
    progress.value = SolidDialogProgress(
      label: _backupPhaseLabel(l10n, current.phase),
      fraction: current.fraction,
    );
  }

  controller.reportBackupProgress(null);
  controller.backupProgressListenable.addListener(syncProgress);
  try {
    return await runWithVeriProgressDialog<T>(
      context: context,
      title: title,
      progress: progress,
      onCancel: cancellation.cancel,
      task: () => task(() => cancellation.cancelled),
    );
  } on BackupCancelledException {
    return null;
  } finally {
    controller.backupProgressListenable.removeListener(syncProgress);
    controller.reportBackupProgress(null);
    progress.dispose();
  }
}

/// 提示用户操作已取消（调用点需先确认 `context.mounted`）。
void _notifyCancelled(BuildContext context) {
  unawaited(
    VeriFeedbackHost.of(context).showMessage(
      message: AppLocalizations.of(context).backupCancelled,
      tone: VeriFeedbackTone.info,
      dedupeKey: 'backup-cancelled',
    ),
  );
}

Future<void> _backupNow(
  BuildContext context,
  VeriFinController controller,
) async {
  if (!controller.backupSettings.hasDirectory) {
    await _chooseBackupDirectory(context, controller);
    if (!context.mounted || !controller.backupSettings.hasDirectory) {
      return;
    }
  }
  final l10n = AppLocalizations.of(context);
  final feedback = VeriFeedbackHost.of(context);
  try {
    final now = DateTime.now();
    // 备份可能上 GB（打包 / 加密 / 写盘 / 校验），全程显示阶段进度并可取消。
    final result = await _runWithProgress(context, controller, l10n.backingUp, (
      isCancelled,
    ) async {
      final cacheDirectory = await controller.ensureBackupCacheDirectory();
      return BackupService.writeManualBackup(
        settings: controller.backupSettings,
        content: controller.exportDataJson(),
        store: controller.attachmentStore,
        cacheDirectory: cacheDirectory,
        now: now,
        passphrase: controller.backupPassphrase,
        onProgress: controller.reportBackupProgress,
        isCancelled: isCancelled,
      );
    });
    if (result == null) {
      if (context.mounted) {
        _notifyCancelled(context);
      }
      return;
    }
    controller.recordBackupTime(now);
    VeriHaptics.commit();
    unawaited(
      feedback.showMessage(
        message: l10n.backedUpFile(result.filename),
        tone: VeriFeedbackTone.success,
      ),
    );
  } catch (error) {
    controller.logger?.error('手动备份失败', source: 'backup', error: error);
    VeriHaptics.emphasis();
    unawaited(
      feedback.showMessage(
        message: _backupErrorText(l10n, error),
        tone: VeriFeedbackTone.error,
        duration: VeriFeedbackDuration.long,
        priority: VeriFeedbackPriority.high,
        dedupeKey: 'manual-backup',
      ),
    );
  }
}

String _backupErrorText(AppLocalizations l10n, Object error) {
  // 已知的、面向用户可读的领域异常（加密 / WebDAV）展示其自带消息；
  // FormatException（空文件 / 格式无效，其内部 message 是硬编码中文）与其它
  // 技术异常（平台 / 文件系统等）统一给本地化友好文案，不把原始技术信息暴露给用户。
  if (error is BackupCryptoException) {
    return error.message;
  }
  if (error is WebdavException) {
    return error.message;
  }
  if (error is BackupVerificationException) {
    return l10n.backupVerifyFailed;
  }
  if (error is FormatException) {
    return l10n.backupInvalidFile;
  }
  return l10n.backupFailedRetry;
}

Future<void> _exportData(
  BuildContext context,
  VeriFinController controller,
) async {
  try {
    // 未加密→zip（附件不膨胀）、加密→文本信封，都先落到缓存文件再流式写出。
    final saved = await _runWithProgress<bool>(
      context,
      controller,
      AppLocalizations.of(context).backingUp,
      (isCancelled) async {
        final prepared = await BackupService.prepare(
          json: controller.exportDataJson(),
          store: controller.attachmentStore,
          cacheDirectory: await controller.ensureBackupCacheDirectory(),
          passphrase: controller.backupPassphrase,
          now: DateTime.now(),
          auto: false,
          onProgress: controller.reportBackupProgress,
          isCancelled: isCancelled,
        );
        try {
          final mimeType = controller.backupEncryptionEnabled
              ? 'application/json'
              : 'application/zip';
          final receipt = await BackupService.exportToDownloads(
            prepared,
            mimeType: mimeType,
          );
          if (receipt != null) {
            return true;
          }
          // Android 10 以下或桌面：回退到系统「保存到」选择器（需要整份字节）。
          return await downloadBytesFile(
            filename: prepared.filename,
            bytes: await File(prepared.cachePath).readAsBytes(),
            mimeType: mimeType,
          );
        } finally {
          await BackupService.deletePrepared(prepared);
        }
      },
    );
    if (saved == null) {
      if (context.mounted) {
        _notifyCancelled(context);
      }
      return;
    }
    if (saved && context.mounted) {
      VeriHaptics.commit();
      final hint = controller.backupEncryptionEnabled
          ? AppLocalizations.of(context).encryptedSuffix
          : '';
      _notify(
        context,
        message: AppLocalizations.of(context).exportedTo(hint),
        tone: VeriFeedbackTone.success,
      );
    }
  } catch (error) {
    controller.logger?.error('数据导出失败', source: 'export', error: error);
    VeriHaptics.emphasis();
    if (context.mounted) {
      _notify(
        context,
        message: AppLocalizations.of(context).exportFailed,
        tone: VeriFeedbackTone.error,
        duration: VeriFeedbackDuration.long,
        priority: VeriFeedbackPriority.high,
        dedupeKey: 'data-export',
      );
    }
  }
}

/// 从缓存里的备份文件导入：格式判定（zip/加密信封/明文）统一走
/// [BackupService.decodeBackupFile]，加密信封在此弹窗索要口令解密后导入。
/// 返回是否成功导入；用户取消解密返回 false。空/坏文件抛 FormatException
/// 由调用方提示。
Future<bool> _importBackupCacheFile(
  BuildContext context,
  VeriFinController controller,
  String cachePath, {
  bool Function()? isCancelled,
}) async {
  // 附件先解到独立暂存存储，全部解析成功后才并入主存储；任何失败直接丢弃暂存，
  // 现有数据零改动。
  final staging = await controller.attachmentStore.createStagingStore();
  try {
    final decoded = await BackupService.decodeBackupFile(
      cachePath: cachePath,
      sink: staging,
      onProgress: controller.reportBackupProgress,
      isCancelled: isCancelled,
    );
    switch (decoded) {
      case PlainBackupJson(:final json):
        await controller.importDataJson(
          json,
          readStagedAttachment: staging.readBytes,
        );
        return true;
      case EncryptedBackupEnvelope(:final envelope):
        if (!context.mounted) {
          return false;
        }
        final decrypted = await _decryptForImport(
          context,
          controller,
          envelope,
        );
        if (decrypted == null) {
          return false;
        }
        final json = await BackupService.prepareDecryptedLegacyJson(
          decrypted,
          staging,
        );
        await controller.importDataJson(
          json,
          readStagedAttachment: staging.readBytes,
        );
        return true;
      case EncryptedStreamBackup():
        if (!context.mounted) {
          return false;
        }
        return await _importEncryptedStream(
          context,
          controller,
          cachePath,
          isCancelled: isCancelled,
        );
    }
  } finally {
    await controller.attachmentStore.discardStagingStore(staging);
  }
}

/// 新版加密容器：先试设备保存的口令，失败或未设置则弹窗；口令错误可重试。
/// 解密、解包、导入全程流式，GB 级加密备份也不会整包进内存。
Future<bool> _importEncryptedStream(
  BuildContext context,
  VeriFinController controller,
  String encryptedPath, {
  bool Function()? isCancelled,
}) async {
  final cacheDirectory = await controller.ensureBackupCacheDirectory();
  var triedSavedPassphrase = false;
  var errorText = '';
  while (true) {
    if (!context.mounted) {
      return false;
    }
    String? passphrase;
    if (!triedSavedPassphrase) {
      triedSavedPassphrase = true;
      final saved = controller.backupPassphrase;
      if (saved.isNotEmpty) {
        passphrase = saved;
      }
    }
    passphrase ??= await _promptPassphrase(
      context,
      title: AppLocalizations.of(context).enterBackupKeyTitle,
      message: AppLocalizations.of(context).enterBackupKeyMessage,
      errorText: errorText,
    );
    if (passphrase == null) {
      return false;
    }
    final String zipPath;
    try {
      zipPath = await BackupService.decryptStreamToZip(
        encryptedPath: encryptedPath,
        cacheDirectory: cacheDirectory,
        passphrase: passphrase,
        onProgress: controller.reportBackupProgress,
        isCancelled: isCancelled,
      );
    } on BackupCryptoException catch (error) {
      errorText = error.message;
      continue;
    }
    try {
      final staging = await controller.attachmentStore.createStagingStore();
      try {
        final json = await BackupService.unpackCacheZip(
          cachePath: zipPath,
          sink: staging,
          onProgress: controller.reportBackupProgress,
          isCancelled: isCancelled,
        );
        await controller.importDataJson(
          json,
          readStagedAttachment: staging.readBytes,
        );
        return true;
      } finally {
        await controller.attachmentStore.discardStagingStore(staging);
      }
    } finally {
      await BackupService.deleteCachePath(zipPath);
    }
  }
}

/// 把外部备份文件流式落到缓存再导入；无论成败都清理缓存。
///
/// 用流式复制而不是先读整份字节：用户可能选择 GB 级备份，整份读入会直接 OOM
/// （Issue 45）。返回是否成功导入；用户取消或文件不可读返回 false。
Future<bool> _importBackupFileUri(
  BuildContext context,
  VeriFinController controller,
  String fileUri, {
  bool Function()? isCancelled,
}) async {
  final staged = await BackupService.stageBackupFile(fileUri);
  if (staged == null || !context.mounted) {
    return false;
  }
  try {
    return await _importBackupCacheFile(
      context,
      controller,
      staged.path,
      isCancelled: isCancelled,
    );
  } finally {
    // 只删本应用为本次导入新建的临时副本；用户自己的原文件不动。
    if (staged.owned) {
      await BackupService.deleteCachePath(staged.path);
    }
  }
}

/// 处理加密备份的解密：先尝试已保存口令，失败或未设置则弹窗要求输入，
/// 输入错误可重试。返回明文；用户取消返回 null。
Future<String?> _decryptForImport(
  BuildContext context,
  VeriFinController controller,
  String content,
) async {
  final saved = controller.backupPassphrase;
  if (saved.isNotEmpty) {
    try {
      return await BackupService.decryptEnvelope(content, saved);
    } on BackupCryptoException {
      // 已保存口令不匹配（可能来自其他设备/旧口令），改为手动输入。
    }
  }
  var errorText = '';
  while (true) {
    if (!context.mounted) {
      return null;
    }
    final passphrase = await _promptPassphrase(
      context,
      title: AppLocalizations.of(context).enterBackupKeyTitle,
      message: AppLocalizations.of(context).enterBackupKeyMessage,
      errorText: errorText,
    );
    if (passphrase == null) {
      return null;
    }
    try {
      return await BackupService.decryptEnvelope(content, passphrase);
    } on BackupCryptoException catch (error) {
      errorText = error.message;
    }
  }
}

Future<String?> _promptPassphrase(
  BuildContext context, {
  required String title,
  required String message,
  String errorText = '',
}) {
  return showSolidDialog<String>(
    context: context,
    builder: (dialogContext) => _PassphrasePromptDialog(
      title: title,
      message: message,
      errorText: errorText,
    ),
  );
}

Future<void> _editBackupPassphrase(
  BuildContext context,
  VeriFinController controller,
) async {
  final isChange = controller.backupEncryptionEnabled;
  final result = await showSolidDialog<String>(
    context: context,
    builder: (dialogContext) => _SetPassphraseDialog(isChange: isChange),
  );
  if (result != null && result.isNotEmpty) {
    controller.setBackupPassphrase(result);
    if (context.mounted) {
      _notify(
        context,
        message: AppLocalizations.of(context).keySet,
        tone: VeriFeedbackTone.success,
      );
    }
  }
}

Future<void> _confirmClearPassphrase(
  BuildContext context,
  VeriFinController controller,
) async {
  final confirmed = await showVeriConfirmDialog(
    context,
    title: AppLocalizations.of(context).clearKeyTitle,
    message: AppLocalizations.of(context).clearKeyMessage,
    confirmLabel: AppLocalizations.of(context).clearLabel,
    destructive: true,
  );
  if (confirmed) {
    controller.clearBackupPassphrase();
  }
}

/// 编辑并保存 WebDAV 配置；保存成功返回新配置，取消或未填写地址返回 null。
/// http 发往公网主机会明文暴露账号密码，保存前要求二次确认。
Future<WebdavConfig?> _editWebdavConfig(
  BuildContext context,
  VeriFinController controller,
) async {
  final saved = await showSolidDialog<WebdavConfig>(
    context: context,
    builder: (dialogContext) =>
        _WebdavEditDialog(existing: controller.webdavConfig),
  );
  if (saved == null || !saved.isConfigured) {
    return null;
  }
  if (!context.mounted) {
    return null;
  }
  if (!await confirmCleartextIfRisky(context, saved.url)) {
    return null;
  }
  controller.setWebdavConfig(saved);
  if (context.mounted) {
    _notify(
      context,
      message: AppLocalizations.of(context).webdavSaved,
      tone: VeriFeedbackTone.success,
    );
  }
  return saved;
}

Future<void> _clearBackupDirectory(
  BuildContext context,
  VeriFinController controller,
) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showVeriConfirmDialog(
    context,
    title: l10n.clearBackupDir,
    message: l10n.clearBackupDirConfirm,
    destructive: true,
  );
  if (!confirmed || !context.mounted) {
    return;
  }
  // Controller 在清除目录时同时把自动备份频率重置为「手动」（原有语义）。
  controller.clearBackupDirectory();
}

Future<void> _uploadToWebdav(
  BuildContext context,
  VeriFinController controller,
) async {
  final feedback = VeriFeedbackHost.of(context);
  final l10n = AppLocalizations.of(context);
  String? uploadedName;
  try {
    // 上传可能上 GB：打包 + 上传全程显示进度并可取消。
    final uploaded = await _runWithProgress<bool>(
      context,
      controller,
      l10n.uploadingWebdav,
      (isCancelled) async {
        final now = DateTime.now();
        final prepared = await BackupService.prepare(
          json: controller.exportDataJson(),
          store: controller.attachmentStore,
          cacheDirectory: await controller.ensureBackupCacheDirectory(),
          passphrase: controller.backupPassphrase,
          now: now,
          auto: false,
          onProgress: controller.reportBackupProgress,
          isCancelled: isCancelled,
        );
        try {
          await webdavUploadFile(
            controller.webdavConfig,
            prepared.filename,
            prepared.cachePath,
            isCancelled: isCancelled,
          );
          controller.recordBackupTime(now);
          uploadedName = prepared.filename;
          return true;
        } finally {
          await BackupService.deletePrepared(prepared);
        }
      },
    );
    if (uploaded == null) {
      if (context.mounted) {
        _notifyCancelled(context);
      }
      return;
    }
    unawaited(
      feedback.showMessage(
        message: l10n.uploadedFile(uploadedName ?? ''),
        tone: VeriFeedbackTone.success,
        dedupeKey: 'webdav-upload',
      ),
    );
  } catch (error) {
    controller.logger?.error('WebDAV 上传失败', source: 'webdav', error: error);
    unawaited(
      feedback.showMessage(
        message: l10n.uploadFailed('$error'),
        tone: VeriFeedbackTone.error,
        duration: VeriFeedbackDuration.long,
        priority: VeriFeedbackPriority.high,
        dedupeKey: 'webdav-upload',
      ),
    );
  }
}

/// 仅供测试：替换真实远端目录读取，避免 widget 测试访问网络。
@visibleForTesting
Future<List<WebdavRemoteFile>> Function(WebdavConfig config)?
debugWebdavListOverride;

Future<void> _restoreFromWebdav(
  BuildContext context,
  VeriFinController controller,
) async {
  final feedback = VeriFeedbackHost.of(context);
  final l10n = AppLocalizations.of(context);
  List<WebdavRemoteFile> files;
  try {
    // 列远端目录是网络请求：先弹不可关闭的加载框，避免用户以为没响应而重复点。
    files = await runWithVeriLoadingDialog<List<WebdavRemoteFile>>(
      context: context,
      message: l10n.webdavLoadingBackups,
      task: () =>
          (debugWebdavListOverride ?? webdavList)(controller.webdavConfig),
    );
  } catch (error) {
    controller.logger?.error('WebDAV 读取失败', source: 'webdav', error: error);
    unawaited(
      feedback.showMessage(
        message: l10n.readFailed('$error'),
        tone: VeriFeedbackTone.error,
        duration: VeriFeedbackDuration.long,
        priority: VeriFeedbackPriority.high,
        dedupeKey: 'webdav-restore',
      ),
    );
    return;
  }
  if (!context.mounted) {
    return;
  }
  if (files.isEmpty) {
    unawaited(
      feedback.showMessage(
        message: AppLocalizations.of(context).noWebdavBackups,
      ),
    );
    return;
  }
  files.sort((a, b) {
    final at = a.modifiedAt;
    final bt = b.modifiedAt;
    if (at == null || bt == null) {
      return b.name.compareTo(a.name);
    }
    return bt.compareTo(at);
  });
  final chosen = await showVeriModalSheet<WebdavRemoteFile>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              AppLocalizations.of(context).chooseRestoreBackup,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          for (final file in files)
            ListTile(
              leading: const Icon(Icons.insert_drive_file_outlined),
              title: Text(file.name),
              subtitle: file.modifiedAt == null
                  ? null
                  : Text(
                      '${l10n.dateMonthDay(file.modifiedAt!.toLocal())} '
                      '${formatTime(file.modifiedAt!.toLocal())}',
                    ),
              onTap: () => Navigator.of(context).pop(file),
            ),
        ],
      ),
    ),
  );
  if (chosen == null || !context.mounted) {
    return;
  }
  final confirmed = await showVeriConfirmDialog(
    context,
    title: AppLocalizations.of(context).restoreFromThisTitle,
    message: AppLocalizations.of(context).restoreFromThisMessage(chosen.name),
    confirmLabel: AppLocalizations.of(context).restoreLabel,
  );
  if (!confirmed) {
    return;
  }
  if (!context.mounted) {
    return;
  }
  try {
    // 远端备份可能很大：先流式下载到缓存文件，再按统一路径导入；全程可取消。
    final imported = await _runWithProgress<bool>(
      context,
      controller,
      l10n.restoreLabel,
      (isCancelled) async {
        final cachePath = BackupService.restoreCachePath(
          await controller.ensureBackupCacheDirectory(),
        );
        try {
          await webdavDownloadToFile(
            controller.webdavConfig,
            chosen.href,
            cachePath,
            isCancelled: isCancelled,
          );
          if (!context.mounted) {
            return false;
          }
          return await _importBackupCacheFile(
            context,
            controller,
            cachePath,
            isCancelled: isCancelled,
          );
        } finally {
          await BackupService.deleteCachePath(cachePath);
        }
      },
    );
    if (imported == null) {
      if (context.mounted) {
        _notifyCancelled(context);
      }
      return;
    }
    if (imported) {
      VeriHaptics.commit();
    } else {
      VeriHaptics.emphasis();
    }
    if (imported && context.mounted) {
      unawaited(
        feedback.showMessage(
          message: AppLocalizations.of(context).restoredFromWebdav,
          tone: VeriFeedbackTone.success,
          dedupeKey: 'webdav-restore',
        ),
      );
    }
  } on FormatException catch (error) {
    controller.logger?.error('WebDAV 恢复格式错误', source: 'webdav', error: error);
    unawaited(
      feedback.showMessage(
        message: l10n.restoreFailedFormat,
        tone: VeriFeedbackTone.error,
        duration: VeriFeedbackDuration.long,
        priority: VeriFeedbackPriority.high,
        dedupeKey: 'webdav-restore',
      ),
    );
  } catch (error) {
    controller.logger?.error('WebDAV 恢复失败', source: 'webdav', error: error);
    unawaited(
      feedback.showMessage(
        message: l10n.restoreFailedError('$error'),
        tone: VeriFeedbackTone.error,
        duration: VeriFeedbackDuration.long,
        priority: VeriFeedbackPriority.high,
        dedupeKey: 'webdav-restore',
      ),
    );
  }
}

/// 清除 WebDAV 配置；返回是否真的清除了（供云备份页同步开关草稿）。
Future<bool> _confirmClearWebdav(
  BuildContext context,
  VeriFinController controller,
) async {
  final confirmed = await showVeriConfirmDialog(
    context,
    title: AppLocalizations.of(context).clearWebdavTitle,
    message: AppLocalizations.of(context).clearWebdavMessage,
    confirmLabel: AppLocalizations.of(context).clearLabel,
    destructive: true,
  );
  if (!confirmed) {
    return false;
  }
  controller.clearWebdavConfig();
  return true;
}

Future<void> _confirmImport(
  BuildContext context,
  VeriFinController controller,
) async {
  final confirmed = await showVeriConfirmDialog(
    context,
    title: AppLocalizations.of(context).importLocalTitle,
    message: AppLocalizations.of(context).importLocalMessage,
    confirmLabel: AppLocalizations.of(context).chooseFile,
  );
  if (!confirmed || !context.mounted) {
    return;
  }
  try {
    // 只挑文件、不读字节：拿到 SAF URI 后由导入进度流程内流式复制（Issue 45）。
    final picked = await BackupService.chooseBackupFile();
    if (picked == null) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    final imported = await _runWithProgress<bool>(
      context,
      controller,
      AppLocalizations.of(context).restoreLabel,
      (isCancelled) => _importBackupFileUri(
        context,
        controller,
        picked.uri,
        isCancelled: isCancelled,
      ),
    );
    if (imported == null) {
      if (context.mounted) {
        _notifyCancelled(context);
      }
      return;
    }
    if (imported) {
      VeriHaptics.commit();
    } else {
      VeriHaptics.emphasis();
    }
    if (imported && context.mounted) {
      _notify(
        context,
        message: AppLocalizations.of(context).importedLocal,
        tone: VeriFeedbackTone.success,
      );
    }
  } on FormatException catch (error) {
    controller.logger?.error('本地备份格式错误', source: 'import', error: error);
    if (context.mounted) {
      _notify(
        context,
        // 用异常自带的原因（如「不支持的备份版本：3」），比统一的「格式不正确」
        // 更能让用户知道下一步该做什么。
        message: AppLocalizations.of(
          context,
        ).importFailedWithMessage(error.message),
        tone: VeriFeedbackTone.error,
        duration: VeriFeedbackDuration.long,
        priority: VeriFeedbackPriority.high,
        dedupeKey: 'local-backup-import',
      );
    }
  } catch (error) {
    controller.logger?.error('本地备份导入失败', source: 'import', error: error);
    if (context.mounted) {
      _notify(
        context,
        message: AppLocalizations.of(context).importFailedCheckFile,
        tone: VeriFeedbackTone.error,
        duration: VeriFeedbackDuration.long,
        priority: VeriFeedbackPriority.high,
        dedupeKey: 'local-backup-import',
      );
    }
  }
}
