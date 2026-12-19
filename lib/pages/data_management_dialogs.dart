part of 'data_management_page.dart';

String _backupPhaseLabel(AppLocalizations l10n, BackupPhase phase) {
  switch (phase) {
    case BackupPhase.preparing:
      return l10n.backupPhasePreparing;
    case BackupPhase.packing:
      return l10n.backupPhasePacking;
    case BackupPhase.encrypting:
      return l10n.backupPhaseEncrypting;
    case BackupPhase.writing:
      return l10n.backupPhaseWriting;
    case BackupPhase.verifying:
      return l10n.backupPhaseVerifying;
    case BackupPhase.reading:
      return l10n.backupPhaseReading;
    case BackupPhase.decrypting:
      return l10n.backupPhaseDecrypting;
    case BackupPhase.unpacking:
      return l10n.backupPhaseUnpacking;
    case BackupPhase.importing:
      return l10n.backupPhaseImporting;
    case BackupPhase.cleaning:
      return l10n.backupPhaseCleaning;
  }
}

/// 输入解密口令的对话框。用 StatefulWidget 在 [State.dispose]（退出动画结束后）
/// 释放控制器，避免退出动画期间 TextField 用到已释放控制器。
class _PassphrasePromptDialog extends StatefulWidget {
  const _PassphrasePromptDialog({
    required this.title,
    required this.message,
    required this.errorText,
  });

  final String title;
  final String message;
  final String errorText;

  @override
  State<_PassphrasePromptDialog> createState() =>
      _PassphrasePromptDialogState();
}

class _PassphrasePromptDialogState extends State<_PassphrasePromptDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SolidDialog(
      title: widget.title,
      icon: Icons.lock_outline_rounded,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(widget.message),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            decoration: InputDecoration(
              labelText: l10n.backupKeyLabel,
              errorText: widget.errorText.isEmpty ? null : widget.errorText,
            ),
          ),
        ],
      ),
      actions: <SolidDialogAction>[
        SolidDialogAction(
          label: l10n.commonCancel,
          onPressed: (context) => Navigator.of(context).pop(),
        ),
        SolidDialogAction(
          label: l10n.okLabel,
          kind: SolidDialogActionKind.primary,
          onPressed: (context) => Navigator.of(context).pop(_controller.text),
        ),
      ],
    );
  }
}

/// 设置 / 修改加密口令的对话框（两次输入 + 校验）。控制器由 State 管理并释放。
class _SetPassphraseDialog extends StatefulWidget {
  const _SetPassphraseDialog({required this.isChange});

  final bool isChange;

  @override
  State<_SetPassphraseDialog> createState() => _SetPassphraseDialogState();
}

class _SetPassphraseDialogState extends State<_SetPassphraseDialog> {
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _keyController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SolidDialog(
      title: widget.isChange ? l10n.changeKeyTitle : l10n.setKeyTitle,
      icon: Icons.enhanced_encryption_outlined,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l10n.setKeyMessage),
          const SizedBox(height: 12),
          TextField(
            controller: _keyController,
            autofocus: true,
            obscureText: true,
            decoration: InputDecoration(labelText: l10n.keyMinLabel),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _confirmController,
            obscureText: true,
            decoration: InputDecoration(
              labelText: l10n.keyRepeatLabel,
              errorText: _errorText,
            ),
          ),
        ],
      ),
      actions: <SolidDialogAction>[
        SolidDialogAction(
          label: l10n.commonCancel,
          onPressed: (context) => Navigator.of(context).pop(),
        ),
        SolidDialogAction(
          label: l10n.commonSave,
          kind: SolidDialogActionKind.primary,
          onPressed: (context) {
            final key = _keyController.text;
            if (key.length < 4) {
              setState(() => _errorText = l10n.keyTooShort);
              return;
            }
            if (key != _confirmController.text) {
              setState(() => _errorText = l10n.keyMismatch);
              return;
            }
            Navigator.of(context).pop(key);
          },
        ),
      ],
    );
  }
}

/// 仅供测试：替换真实连通性测试，避免 widget 测试访问网络。
@visibleForTesting
Future<void> Function(WebdavConfig config)? debugWebdavTestConnection;

/// 编辑 WebDAV 配置的对话框（含连通性测试）。控制器由 State 管理并释放。
class _WebdavEditDialog extends StatefulWidget {
  const _WebdavEditDialog({required this.existing});

  final WebdavConfig existing;

  @override
  State<_WebdavEditDialog> createState() => _WebdavEditDialogState();
}

class _WebdavEditDialogState extends State<_WebdavEditDialog> {
  late final TextEditingController _urlController = TextEditingController(
    text: widget.existing.url,
  );
  late final TextEditingController _userController = TextEditingController(
    text: widget.existing.username,
  );
  late final TextEditingController _passController = TextEditingController(
    text: widget.existing.password,
  );
  String? _statusText;
  bool _testing = false;
  bool _testPassed = false;

  bool get _hasUrl => _urlController.text.trim().isNotEmpty;

  WebdavConfig _current() => WebdavConfig(
    url: _urlController.text.trim(),
    username: _userController.text.trim(),
    password: _passController.text,
    autoUpload: widget.existing.autoUpload,
  );

  @override
  void initState() {
    super.initState();
    // 输入框内容决定「测试连接 / 保存」是否可用；TextEditingController 的变化
    // 不会触发本页重建，必须显式监听。
    _urlController.addListener(_onFieldChanged);
    _userController.addListener(_onFieldChanged);
    _passController.addListener(_onFieldChanged);
  }

  /// 字段变化时刷新按钮可用态，并清掉上一次的测试结果——改完地址后
  /// 还显示「连接正常」会误导用户以为新地址已经验证过。
  void _onFieldChanged() {
    if (!mounted) {
      return;
    }
    setState(() {
      // 字段一变，上一次的测试结论就不再代表当前配置。
      _testPassed = false;
      if (!_testing) {
        _statusText = null;
      }
    });
  }

  @override
  void dispose() {
    _urlController.removeListener(_onFieldChanged);
    _userController.removeListener(_onFieldChanged);
    _passController.removeListener(_onFieldChanged);
    _urlController.dispose();
    _userController.dispose();
    _passController.dispose();
    super.dispose();
  }

  bool _matches(WebdavConfig other) {
    final current = _current();
    return current.url == other.url &&
        current.username == other.username &&
        current.password == other.password;
  }

  Future<void> _test() async {
    if (!_hasUrl) {
      setState(() => _statusText = AppLocalizations.of(context).fillServerUrl);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final tested = _current();
    setState(() {
      _testing = true;
      _testPassed = false;
      _statusText = l10n.testingConnection;
    });
    try {
      await (debugWebdavTestConnection ?? webdavTestConnection)(tested);
      if (!mounted) {
        return;
      }
      setState(() {
        // 测试期间如果改过字段，这次成功不再代表当前配置。
        if (_matches(tested)) {
          _testPassed = true;
          _statusText = l10n.connectionOk;
        }
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        if (_matches(tested)) {
          _statusText = l10n.connectionFailed('$error');
        }
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SolidDialog(
      title: l10n.webdavServer,
      icon: Icons.cloud_sync_outlined,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _urlController,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: l10n.webdavUrlLabel,
              hintText: 'https://dav.example.com/dav/',
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.webdavAppFolderNote,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.6),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _userController,
            decoration: InputDecoration(labelText: l10n.webdavUserLabel),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _passController,
            obscureText: true,
            decoration: InputDecoration(labelText: l10n.webdavPassLabel),
          ),
          if (_statusText != null ||
              (_hasUrl && !_testPassed && !_testing)) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              _statusText ?? AppLocalizations.of(context).webdavTestBeforeSave,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
      actions: <SolidDialogAction>[
        SolidDialogAction(
          label: l10n.commonCancel,
          onPressed: (context) => Navigator.of(context).pop(),
        ),
        // 地址非空即可先测试连接；测试通过后再保存，避免把错误配置落库。
        SolidDialogAction(
          label: l10n.testConnection,
          onPressed: (_testing || !_hasUrl) ? null : (context) => _test(),
        ),
        // 地址填好还不够：必须测试通过，避免把错误配置落库。
        SolidDialogAction(
          label: l10n.commonSave,
          kind: SolidDialogActionKind.primary,
          onPressed: _testPassed
              ? (context) => Navigator.of(context).pop(_current())
              : null,
        ),
      ],
    );
  }
}
