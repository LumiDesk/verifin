part of 'data_management_page.dart';

/// 云备份子页：目前提供 WebDAV，后续同类渠道（如 S3）按同样的「渠道卡片」
/// 追加在本页，不再动数据管理首层。
class CloudBackupPage extends StatefulWidget {
  const CloudBackupPage({super.key});

  @override
  State<CloudBackupPage> createState() => _CloudBackupPageState();
}

class _CloudBackupPageState extends State<CloudBackupPage> {
  late final AutoSave _autoSave;
  late bool _draftAutoUpload;
  bool _initialized = false;

  @override
  void dispose() {
    _autoSave.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }
    _initialized = true;
    _draftAutoUpload = VeriFinScope.of(context).webdavConfig.autoUpload;
    _autoSave = AutoSave(
      save: () =>
          VeriFinScope.of(context).saveWebdavAutoUpload(_draftAutoUpload),
      logger: VeriFinScope.of(context).logger,
    );
  }

  void _apply(VoidCallback update) {
    setState(update);
    _autoSave.schedule(immediate: true);
  }

  Future<void> _editServer(VeriFinController controller) async {
    // 先落库可能还在进行的开关保存，避免它稍后用旧配置覆盖刚保存的服务器信息。
    await _autoSave.flush();
    if (!mounted) {
      return;
    }
    final saved = await _editWebdavConfig(context, controller);
    if (!mounted || saved == null) {
      return;
    }
    setState(() => _draftAutoUpload = saved.autoUpload);
  }

  Future<void> _disconnect(VeriFinController controller) async {
    // 同上：清除配置前必须确保没有在途的开关写入，否则它会把旧配置写回 KV。
    await _autoSave.flush();
    if (!mounted) {
      return;
    }
    final cleared = await _confirmClearWebdav(context, controller);
    if (!mounted || !cleared) {
      return;
    }
    // 配置已清除：丢弃待写的开关草稿，避免把旧值写回空配置。
    _autoSave.discardPending();
    setState(() => _draftAutoUpload = false);
  }

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    final l10n = AppLocalizations.of(context);
    final configured = controller.webdavConfig.isConfigured;
    return AutoSavePopScope(
      autoSave: _autoSave,
      child: Scaffold(
        body: SafeArea(
          child: VeriPage(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
              children: <Widget>[
                VeriHeader(
                  title: l10n.cloudBackupTitle,
                  subtitle: l10n.cloudBackupSubtitle,
                  showBack: true,
                ),
                const SizedBox(height: 10),
                AutoSaveFailureBanner(autoSave: _autoSave),
                _sectionLabel(context, l10n.cloudBackupWebdavSection),
                VeriCard(
                  child: Column(
                    children: <Widget>[
                      SettingsRow(
                        icon: Icons.cloud_outlined,
                        title: l10n.webdavServer,
                        trailing: configured
                            ? l10n.configuredLabel
                            : l10n.notConfigured,
                        trailingIcon: Icons.chevron_right,
                        onTap: () => _editServer(controller),
                      ),
                      if (configured) ...<Widget>[
                        const Divider(),
                        SettingsRow(
                          icon: Icons.cloud_upload_outlined,
                          title: l10n.uploadToWebdav,
                          trailing: l10n.uploadNow,
                          trailingIcon: Icons.chevron_right,
                          onTap: () => _uploadToWebdav(context, controller),
                        ),
                        const Divider(),
                        SettingsRow(
                          icon: Icons.cloud_download_outlined,
                          title: l10n.restoreFromWebdav,
                          trailing: l10n.chooseBackup,
                          trailingIcon: Icons.chevron_right,
                          onTap: () => _restoreFromWebdav(context, controller),
                        ),
                        const Divider(),
                        CompactSwitchRow(
                          icon: Icons.sync_outlined,
                          title: Text(l10n.autoUploadWebdav),
                          subtitle: Text(l10n.autoUploadWebdavHint),
                          value: _draftAutoUpload,
                          onChanged: (value) =>
                              _apply(() => _draftAutoUpload = value),
                        ),
                        const Divider(),
                        SettingsRow(
                          icon: Icons.cloud_off_outlined,
                          title: l10n.clearWebdav,
                          trailing: l10n.disconnectLabel,
                          trailingIcon: Icons.chevron_right,
                          contentColor: veriSemantic(context, veriExpense),
                          onTap: () => _disconnect(controller),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!configured) ...<Widget>[
                  const SizedBox(height: 10),
                  _hintText(context, l10n.cloudBackupWebdavHint),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
