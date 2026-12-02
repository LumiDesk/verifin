part of 'data_management_page.dart';

/// 备份设置子页：自动备份频率/间隔/保留份数与备份加密。
///
/// 频率、间隔和保留份数是偏好类自动保存；加密密钥的录入与清除是显式命令。
class BackupSettingsPage extends StatefulWidget {
  const BackupSettingsPage({super.key});

  @override
  State<BackupSettingsPage> createState() => _BackupSettingsPageState();
}

class _BackupSettingsPageState extends State<BackupSettingsPage> {
  late final AutoSave _autoSave;
  late BackupFrequency _draftFrequency;
  late int _draftIntervalHours;
  late int _draftRetention;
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
    final controller = VeriFinScope.of(context);
    final settings = controller.backupSettings;
    _draftFrequency = settings.frequency;
    _draftIntervalHours = settings.intervalHours;
    _draftRetention = settings.retention;
    _autoSave = AutoSave(save: _save, logger: controller.logger);
  }

  void _apply(VoidCallback update) {
    setState(update);
    _autoSave.schedule(immediate: true);
  }

  Future<bool> _save() => VeriFinScope.of(context).saveBackupSettingsDraft(
    frequency: _draftFrequency,
    intervalHours: _draftIntervalHours,
    retention: _draftRetention,
  );

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    final l10n = AppLocalizations.of(context);
    final settings = controller.backupSettings;
    final webdav = controller.webdavConfig;
    // 自动备份只有在至少一个目的地可用时才会真正执行：本地目录已授权，
    // 或云备份开启了自动上传。
    final hasDestination =
        settings.hasDirectory || (webdav.isConfigured && webdav.autoUpload);
    return AutoSavePopScope(
      autoSave: _autoSave,
      child: Scaffold(
        body: SafeArea(
          child: VeriPage(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
              children: <Widget>[
                VeriHeader(
                  title: l10n.backupSettingsTitle,
                  subtitle: l10n.backupSettingsSubtitle,
                  showBack: true,
                ),
                const SizedBox(height: 10),
                AutoSaveFailureBanner(autoSave: _autoSave),
                _sectionLabel(context, l10n.autoBackup),
                VeriCard(
                  child: Column(
                    children: <Widget>[
                      AnchoredMenuChoice<BackupFrequency>(
                        values: BackupFrequency.values,
                        selected: _draftFrequency,
                        idOf: (value) => 'backup_frequency_${value.name}',
                        labelOf: (value) => value.label(l10n),
                        iconOf: (value) => switch (value) {
                          BackupFrequency.manual => Icons.touch_app_outlined,
                          BackupFrequency.onOpen => Icons.launch_outlined,
                          BackupFrequency.onEntry => Icons.post_add_outlined,
                          BackupFrequency.everyNHours =>
                            Icons.schedule_outlined,
                        },
                        onSelected: (value) =>
                            _apply(() => _draftFrequency = value),
                        semanticLabel: l10n.pickBackupFrequency,
                        builder: (context, openMenu, menuOpen) => SettingsRow(
                          icon: Icons.schedule_outlined,
                          title: l10n.backupFrequencyLabel,
                          trailing: _draftFrequency.label(l10n),
                          trailingIcon: Icons.chevron_right,
                          onTap: openMenu,
                        ),
                      ),
                      if (_draftFrequency ==
                          BackupFrequency.everyNHours) ...<Widget>[
                        const Divider(),
                        AnchoredMenuChoice<int>(
                          values: _backupIntervalOptions,
                          selected:
                              _backupIntervalOptions.contains(
                                _draftIntervalHours,
                              )
                              ? _draftIntervalHours
                              : 24,
                          idOf: (value) => 'backup_interval_$value',
                          labelOf: (value) => l10n.everyNHoursLabel(value),
                          onSelected: (value) =>
                              _apply(() => _draftIntervalHours = value),
                          semanticLabel: l10n.backupIntervalTitle,
                          builder: (context, openMenu, menuOpen) => SettingsRow(
                            icon: Icons.hourglass_bottom_outlined,
                            title: l10n.backupIntervalLabel,
                            trailing: l10n.everyNHoursLabel(
                              _draftIntervalHours,
                            ),
                            trailingIcon: Icons.chevron_right,
                            onTap: openMenu,
                          ),
                        ),
                      ],
                      const Divider(),
                      AnchoredMenuChoice<int>(
                        values: _backupRetentionOptions,
                        selected:
                            _backupRetentionOptions.contains(_draftRetention)
                            ? _draftRetention
                            : 10,
                        idOf: (value) => 'backup_retention_$value',
                        labelOf: (value) => l10n.latestNCopies(value),
                        onSelected: (value) =>
                            _apply(() => _draftRetention = value),
                        semanticLabel: l10n.retentionTitle,
                        builder: (context, openMenu, menuOpen) => SettingsRow(
                          icon: Icons.inventory_2_outlined,
                          title: l10n.retentionLabel,
                          trailing: l10n.latestNCopies(_draftRetention),
                          trailingIcon: Icons.chevron_right,
                          onTap: openMenu,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!hasDestination &&
                    _draftFrequency != BackupFrequency.manual) ...<Widget>[
                  const SizedBox(height: 10),
                  _hintText(context, l10n.backupDestinationMissingHint),
                ],
                const SizedBox(height: 10),
                _sectionLabel(context, l10n.backupEncryption),
                VeriCard(
                  child: Column(
                    children: <Widget>[
                      SettingsRow(
                        icon: Icons.enhanced_encryption_outlined,
                        title: l10n.encryptionKey,
                        trailing: controller.backupEncryptionEnabled
                            ? l10n.enabledLabel
                            : l10n.notSet,
                        trailingIcon: Icons.chevron_right,
                        onTap: () => _editBackupPassphrase(context, controller),
                      ),
                      if (controller.backupEncryptionEnabled) ...<Widget>[
                        const Divider(),
                        SettingsRow(
                          icon: Icons.no_encryption_outlined,
                          title: l10n.clearEncryptionKey,
                          trailing: l10n.noEncryptHint,
                          trailingIcon: Icons.chevron_right,
                          contentColor: veriSemantic(context, veriExpense),
                          onTap: () =>
                              _confirmClearPassphrase(context, controller),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
