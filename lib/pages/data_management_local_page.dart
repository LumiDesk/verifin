part of 'data_management_page.dart';

/// 本地备份子页：备份目录、立即备份、导出为文件与从文件恢复。
///
/// 所有操作都是显式命令（选择目录、备份、导出、恢复、清除授权），
/// 不涉及页面级自动保存。
class LocalBackupPage extends StatelessWidget {
  const LocalBackupPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    final l10n = AppLocalizations.of(context);
    final settings = controller.backupSettings;
    return Scaffold(
      body: SafeArea(
        child: VeriPage(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: <Widget>[
              VeriHeader(
                title: l10n.dataSectionLocalBackup,
                subtitle: l10n.localBackupPageSubtitle,
                showBack: true,
              ),
              const SizedBox(height: 10),
              VeriCard(
                child: Column(
                  children: <Widget>[
                    SettingsRow(
                      icon: Icons.folder_outlined,
                      title: l10n.backupDirLabel,
                      trailing: settings.hasDirectory
                          ? settings.directoryLabel
                          : l10n.notChosen,
                      trailingIcon: Icons.chevron_right,
                      onTap: () => _chooseBackupDirectory(context, controller),
                    ),
                    const Divider(),
                    SettingsRow(
                      icon: Icons.backup_outlined,
                      title: l10n.backupNow,
                      trailing: _lastBackupLabel(l10n, settings),
                      trailingIcon: Icons.chevron_right,
                      onTap: () => _backupNow(context, controller),
                    ),
                    const Divider(),
                    SettingsRow(
                      icon: Icons.download_outlined,
                      title: l10n.exportData,
                      trailing: l10n.jsonBackup,
                      trailingIcon: Icons.chevron_right,
                      onTap: () => _exportData(context, controller),
                    ),
                    const Divider(),
                    SettingsRow(
                      icon: Icons.upload_file_outlined,
                      title: l10n.importData,
                      trailing: l10n.restoreFromFile,
                      trailingIcon: Icons.chevron_right,
                      onTap: () => _confirmImport(context, controller),
                    ),
                    if (settings.hasDirectory) ...<Widget>[
                      const Divider(),
                      SettingsRow(
                        icon: Icons.link_off,
                        title: l10n.clearBackupDir,
                        trailing: l10n.stopLocalBackup,
                        trailingIcon: Icons.chevron_right,
                        contentColor: veriSemantic(context, veriExpense),
                        onTap: () => _clearBackupDirectory(context, controller),
                      ),
                    ],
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
