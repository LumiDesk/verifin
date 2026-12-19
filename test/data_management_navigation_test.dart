import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/backup/backup_settings.dart';
import 'package:verifin/app/common_widgets.dart';
import 'package:verifin/app/backup/webdav_config.dart';
import 'package:verifin/app/veri_fin_controller.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/pages/app_log_page.dart';
import 'package:verifin/pages/data_management_page.dart';
import 'package:verifin/pages/settings_page.dart';

import 'support/test_harness.dart';

void main() {
  useTestDatabases();

  Future<VeriFinController> pumpPage(
    WidgetTester tester,
    Widget page, {
    VeriFinController? controller,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 900);
    addTearDown(tester.view.reset);
    final appController = controller ?? await makeController();
    addTearDown(appController.dispose);
    await tester.pumpWidget(
      VeriFinScope(
        controller: appController,
        child: zhMaterialApp(home: page),
      ),
    );
    await tester.pumpAndSettle();
    return appController;
  }

  testWidgets('数据管理首层只保留备份入口、账单导入与初始化数据', (tester) async {
    await pumpPage(tester, const DataManagementPage());

    expect(find.text('备份与恢复'), findsOneWidget);
    expect(find.text('本地备份'), findsOneWidget);
    expect(find.text('云备份'), findsOneWidget);
    expect(find.text('备份设置'), findsOneWidget);
    expect(find.text('导入与导出'), findsOneWidget);
    expect(find.text('初始化数据'), findsOneWidget);
    // 旧长页里的设置行和日志入口不应再出现在首层。
    expect(find.text('备份频率'), findsNothing);
    expect(find.text('WebDAV 服务器'), findsNothing);
    expect(find.text('软件日志'), findsNothing);
  });

  testWidgets('本地备份子页显示备份目录、备份与导入导出', (tester) async {
    await pumpPage(tester, const DataManagementPage());

    await tester.tap(find.text('本地备份'));
    await tester.pumpAndSettle();

    expect(find.byType(LocalBackupPage), findsOneWidget);
    expect(tester.widget<VeriHeader>(find.byType(VeriHeader)).subtitle, isNull);
    expect(find.text('备份目录'), findsOneWidget);
    expect(find.text('立即备份'), findsOneWidget);
    expect(find.text('导出为文件'), findsOneWidget);
    expect(find.text('从文件恢复'), findsOneWidget);
  });

  testWidgets('云备份子页按配置状态展示 WebDAV 操作', (tester) async {
    final controller = await pumpPage(tester, const DataManagementPage());

    await tester.tap(find.text('云备份'));
    await tester.pumpAndSettle();

    expect(find.byType(CloudBackupPage), findsOneWidget);
    expect(tester.widget<VeriHeader>(find.byType(VeriHeader)).subtitle, isNull);
    expect(find.text('WebDAV 服务器'), findsOneWidget);
    expect(find.text('上传到 WebDAV'), findsNothing);

    controller.setWebdavConfig(
      const WebdavConfig(
        url: 'https://dav.example.com/verifin/',
        username: 'u',
        password: 'p',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('上传到 WebDAV'), findsOneWidget);
    expect(find.text('从 WebDAV 恢复'), findsOneWidget);
    expect(find.text('自动上传到 WebDAV'), findsOneWidget);
    expect(find.text('清除 WebDAV 配置'), findsOneWidget);
  });

  testWidgets('自动上传开关变更即保存', (tester) async {
    final controller = await makeController();
    controller.setWebdavConfig(
      const WebdavConfig(
        url: 'https://dav.example.com/verifin/',
        username: 'u',
        password: 'p',
      ),
    );
    await pumpPage(tester, const DataManagementPage(), controller: controller);

    await tester.tap(find.text('云备份'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动上传到 WebDAV'));
    await tester.pumpAndSettle();

    expect(controller.webdavConfig.autoUpload, isTrue);
  });

  testWidgets('备份设置子页自动保存频率，缺目的地时给出提示', (tester) async {
    final controller = await pumpPage(tester, const DataManagementPage());

    await tester.tap(find.text('备份设置'));
    await tester.pumpAndSettle();

    expect(find.byType(BackupSettingsPage), findsOneWidget);
    expect(find.text('备份频率'), findsOneWidget);
    expect(find.text('保留份数'), findsOneWidget);
    expect(find.text('加密密钥'), findsOneWidget);
    // 默认手动备份不提示缺目的地。
    expect(find.textContaining('自动备份还没有目的地'), findsNothing);

    await tester.tap(find.text('备份频率'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('每次打开应用'));
    await tester.pumpAndSettle();

    expect(controller.backupSettings.frequency, BackupFrequency.onOpen);
    expect(find.textContaining('自动备份还没有目的地'), findsOneWidget);

    controller.setBackupDirectory('content://tree/backups', '备份目录');
    await tester.pumpAndSettle();
    expect(find.textContaining('自动备份还没有目的地'), findsNothing);
  });

  testWidgets('设置页「更多」可以打开软件日志', (tester) async {
    await pumpPage(tester, const SettingsPage());

    await tester.scrollUntilVisible(find.text('软件日志'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('软件日志'));
    await tester.pumpAndSettle();

    expect(find.byType(AppLogPage), findsOneWidget);
  });

  testWidgets('WebDAV 弹窗填写地址前禁用测试与保存', (tester) async {
    await pumpPage(tester, const DataManagementPage());

    await tester.tap(find.text('云备份'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WebDAV 服务器'));
    await tester.pumpAndSettle();

    TextButton testButton() =>
        tester.widget<TextButton>(find.widgetWithText(TextButton, '测试连接'));
    FilledButton saveButton() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, '保存'));

    // 打开时地址为空：测试与保存都不可用，不能只亮保存。
    expect(testButton().onPressed, isNull);
    expect(saveButton().onPressed, isNull);

    await tester.enterText(
      find.byType(TextField).first,
      'https://dav.example.com/verifin/',
    );
    await tester.pump();

    // 填好地址后只能先测试；未测试不允许保存。
    expect(testButton().onPressed, isNotNull);
    expect(saveButton().onPressed, isNull);
    expect(find.text('保存前请先测试连接'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '   ');
    await tester.pump();
    expect(testButton().onPressed, isNull);
    expect(saveButton().onPressed, isNull);
  });

  testWidgets('WebDAV 弹窗测试通过后才允许保存，改字段后失效', (tester) async {
    debugWebdavTestConnection = (_) async {};
    addTearDown(() => debugWebdavTestConnection = null);
    await pumpPage(tester, const DataManagementPage());

    await tester.tap(find.text('云备份'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WebDAV 服务器'));
    await tester.pumpAndSettle();

    FilledButton saveButton() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, '保存'));
    await tester.enterText(
      find.byType(TextField).first,
      'https://dav.example.com/verifin/',
    );
    await tester.pump();
    expect(saveButton().onPressed, isNull);

    await tester.tap(find.widgetWithText(TextButton, '测试连接'));
    await tester.pumpAndSettle();
    expect(find.text('连接成功'), findsOneWidget);
    expect(saveButton().onPressed, isNotNull);

    // 改了地址，上一次的测试结论不再有效。
    await tester.enterText(
      find.byType(TextField).first,
      'https://dav.example.com/other/',
    );
    await tester.pump();
    expect(saveButton().onPressed, isNull);
    expect(find.text('保存前请先测试连接'), findsOneWidget);
  });

  testWidgets('从 WebDAV 恢复时先显示读取中的加载弹窗', (tester) async {
    final completer = Completer<List<WebdavRemoteFile>>();
    debugWebdavListOverride = (_) => completer.future;
    addTearDown(() => debugWebdavListOverride = null);
    final controller = await makeController();
    controller.setWebdavConfig(
      const WebdavConfig(
        url: 'https://dav.example.com/dav/',
        username: 'u',
        password: 'p',
      ),
    );
    await pumpPage(tester, const DataManagementPage(), controller: controller);

    await tester.tap(find.text('云备份'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('从 WebDAV 恢复'));
    await tester.pump();

    // 列表请求期间必须给出反馈，避免用户以为卡住而重复点击。
    expect(find.text('正在读取 WebDAV 备份…'), findsOneWidget);
    expect(find.byType(SolidDialog), findsOneWidget);

    completer.complete(const <WebdavRemoteFile>[]);
    await tester.pumpAndSettle();
    // 请求结束后加载弹窗必须关闭，不能把用户留在遮挡里。
    expect(find.text('正在读取 WebDAV 备份…'), findsNothing);
    expect(find.byType(SolidDialog), findsNothing);
  });
}
