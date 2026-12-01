# Android 本地开发与真机验收

Veri Fin 只维护 Android 应用；电脑上的单元/widget/ffi 测试保留。
设计评审直接使用正式 `lib/main.dart`，不复制页面。公共规范由 `AGENTS.md` 和 docs 维护，
`CLAUDE.md` 只链接 AGENTS。

## 环境检测与自动补齐

每次 Android 任务先检查工作树、`flutter --version`、`flutter doctor -v`、
`adb devices -l`、Java 和 `android/local.properties`。Flutter 版本以发版 CI 工作流
的 `flutter-version` 为准，当前 **3.47.2**。不要静默升级到其他 stable 版本。

上述检查已收进 `dart run scripts/doctor.dart`（加 `--devices` 附带 adb 设备列表）：
它会比对 PATH 上的 Flutter 版本与 CI 固定版本、核对 Android SDK 是否真的装了
platforms/build-tools、检查 JDK/adb/gh，并在失败项上给出对应的修复入口。

**工具缺失时先定位并说明官方安装步骤；能复用现有安装就不要改动环境。** 涉及系统级改动
（JDK/SDK/PATH/注册表）或权限、设备授权时先取得用户同意，不能只以“没有 Android 环境”结束。
优先复用现有安装，不覆盖其他项目的 SDK、不改签名，不把管理员机器的固定路径写进已提交配置。
只在下载/权限/设备授权确实阻塞时说明具体原因。

Windows 安装顺序：

1. 用 `Get-Command flutter,java,adb,git,gh`、`JAVA_HOME`、`ANDROID_HOME` 和
   `android/local.properties` 找现有工具，不要假设固定安装路径。
2. 缺 Git/JDK 时优先使用系统包管理器，例如 winget 的 `Git.Git`、
   `EclipseAdoptium.Temurin.17.JDK`。CI 使用 Java 17；本地可用 17 或更高版本，
   但要以 `flutter doctor` 与实际 Gradle 构建为准，不要静默改变 CI 固定版本。
   重新定位可执行文件，不假定新安装立即刷新了当前进程 PATH。
3. 缺匹配 Flutter 时，从 [官方归档](https://docs.flutter.dev/install/archive) 的
   `releases_windows.json` 找 CI 指定版本，下载对应 archive 并核对其 SHA-256，
   解压到独立版本目录。Git clone 对应标签也是官方支持的源码安装方式。
   慢网可用 [官方文档列出的 CFUG 镜像](https://docs.flutter.dev/community/china)，
   在当前终端设置 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`。
4. 缺 Android SDK 时，从 [Android 官方工具页](https://developer.android.com/tools)
   下载 Windows Command-line Tools，核对官方校验值，将工具放入
   `<sdk>/cmdline-tools/latest/`；不得从不明镜像下载执行文件。
   安装 platform-tools、与 Flutter/Gradle 配置匹配的 platforms/build-tools；
   NDK 与 CMake 的版本从 Flutter Gradle 插件及构建报错读取，不能把手机 API
   版本直接当作 compileSdk。
5. 为当前终端设置 PATH/JAVA_HOME/ANDROID_HOME，运行 `flutter pub get`、
   `flutter doctor -v` 和 `adb devices -l` 复核。macOS/Linux 同样使用官方 Flutter
   归档、JDK 与对应平台 Command-line Tools，不执行 Windows 安装命令。

**当前构建前置（Flutter 3.47.2）**：Flutter 的 Gradle 插件会强制使用 NDK
`28.2.13676358`，AGP 9 默认使用 CMake `3.22.1`。`cmdline-tools` 23 起
`sdkmanager` 已弃用，Flutter 的自动 NDK 安装可能报
“Android sdkmanager did not install NDK …”；优先用 Android Studio SDK Manager
或 `android sdk install` 安装，并确认以下文件存在：

```text
<android-sdk>/ndk/28.2.13676358/source.properties
<android-sdk>/cmake/3.22.1/bin/cmake.exe
```

新版 cmdline-tools 下 `flutter doctor --android-licenses` 可能提示该选项已不再需要；
`flutter doctor` 的 “Android license status unknown” 不一定代表构建被阻断，以实际
Gradle 构建为准。不要把本机 SDK/JDK 路径写进仓库文档或提交的配置；
`android/local.properties` 由 Flutter 维护且不提交。

复核（新终端）：

```powershell
dart run scripts/doctor.dart --devices
flutter doctor -v
adb devices -l
```

遇到 Java AF_UNIX 临时目录或跨盘 Kotlin 缓存报错时，按需临时叠加（不要写进 CI 或提交的配置）：

```powershell
$javaTmp = Join-Path $env:TEMP 'verifin-java-tmp'
New-Item -ItemType Directory -Force $javaTmp | Out-Null
$env:JAVA_TOOL_OPTIONS="-Djava.io.tmpdir=$javaTmp -Djdk.net.unixdomain.tmpdir=$javaTmp -Dorg.gradle.project.kotlin.incremental=false"
```

设置 `JAVA_TOOL_OPTIONS` 后先执行 `android\gradlew.bat --stop`，否则复用的 Gradle daemon
不会带上新参数。若 Gradle 下载 Flutter 引擎产物
（`storage.googleapis.com/download.flutter.io`）时出现 `Remote host terminated the handshake`，
可在当前终端临时设置 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn` 后重试，
不要改持久化配置。

仅在复现同类错误时使用上述 Java/Kotlin 绕过，不复制到 CI 全局配置。`local.properties`
由 Flutter 维护且不提交；正式 keystore 永远不替换或输出。

**不要并行执行 `input tap`。** 每次 `input` 都会在设备上启动一个 JVM；并发过高会使模拟器卡死，
表现为冷启动变慢、`NO_INPUT_CHANNEL`、点击无效或 ANR。需要时先 `adb reboot` 恢复。
连点、快速切页等压力验证使用 `flutter test` 的 widget 测试；真机/模拟器只做最终确认。

## 日常真机开发

手机开启 USB 调试并授权电脑；某些 ROM 还需允许 USB 安装。`unauthorized`、锁屏或
`INSTALL_FAILED_USER_RESTRICTED` 时请用户解锁/允许，不能绕过设备安全机制。
出现多个设备时必须显式选择 `-s <serial>` / `-d <device-id>`，不得盲装。

```powershell
flutter run -d <device-id> --flavor diagnostic
```

设备侧仪器测试（CI 跑不了、需要真机/模拟器，`testInstrumentationRunner` 是标准
`androidx.test.runner.AndroidJUnitRunner`）：

```powershell
dart run scripts/widget_previews.dart        # 桌面组件：构建+安装+跑 WidgetRemoteViewsInstrumentationTest，
                                             # 并把选择器预览 PNG 拉回 res/（改组件视觉后必须重跑）
cd android && ./gradlew :app:connectedDiagnosticDebugAndroidTest
                                             # 分享/采集入口契约（ShareReceiverInstrumentationTest）
                                             # + 桌面组件仪器测试，跑在 diagnostic 包上隔离数据
flutter test integration_test/ -d <device-id> --flavor diagnostic
flutter test integration_test/attachment_sqlite_test.dart -d <device-id> --flavor diagnostic
                                             # 附件表在设备系统 SQLite 上的保存/回读/整账本重建；
                                             # 兼容性修复必须至少在一台 API 24–28（SQLite ≤3.22）设备验证
```

`ShareReceiverInstrumentationTest` 守住 `ACTION_SEND`（image/text）与显式 `CAPTURE_TEXT`
能解析到无界面跳板、空 intent 不转发、跳板立即 finish；转发后的字节与草稿流程由
Flutter 侧 `capture_entry_test.dart` 与真机手工验收覆盖。

`integration_test/` 的用例在真机上**只断言最终态**并打印帧耗时：live binding 的相邻帧间隔
就是设备真实帧间隔，慢设备/模拟器上一帧可能长于进场动画，逐帧动画断言会假失败——
动画连续性由 `test/anchored_menu_test.dart` 用确定性时钟覆盖。仪器测试与帧耗时采样都只做冒烟，
**不能替代**下面的真机评审。

默认调试使用独立 applicationId `top.talyra42.verifin.graphicsdiagnostic`，显示名称
“Veri Fin 图形诊断”；仍是正式页面、Controller、SQLite 和原生插件，数据与用户正式应用隔离。
debug 支持 hot reload；最终图形/图片识账/插件行为必须另外用 release/R8 检查。CI 发版构建会把 `build/app/outputs/mapping/<variant>/mapping.txt` 作为独立 artifact `verifin-android-symbols` 归档（不放进 GitHub Release 附件）；收到混淆后的原生崩溃堆栈时先取对应版本的 mapping 做 retrace。
同一工作区的 `flutter test`、`flutter pub get` 与 Android 构建必须顺序执行：它们会更新
插件注册文件和依赖元数据，并行运行可能让 release 编译误引用 integration_test 插件。
若 release 构建报 `程序包 dev.flutter.plugins.integration_test 不存在`，说明
`flutter test` 生成的 `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java`
残留了测试插件：删除该生成文件（不要提交它）后重新构建即可；CI 每次全新检出，不受影响。
用户明确要求在正式应用目录调试时使用 `--flavor github`，先核对签名/版本号；不得为
解决签名不一致卸载正式应用。GitHub/Play 的发布差异仍以 AGENTS 为准。

采集日志先保存历史 crash buffer，再启动目标应用；记录 package、pid、版本、引擎和时间。
按目标 pid 保存本次 logcat，避免把其他应用日志混入结论。日志和截图放在被忽略的
`build/`，不提交账目、凭证或原始敏感内容。图形问题分离绘制路径复现。

需要持续亮屏时，先记录 `adb shell settings get global stay_on_while_plugged_in`，
可临时 `adb shell svc power stayon usb`；任务结束恢复原值，不改变用户永久息屏习惯。
若连接电脑仍自动息屏，先看 `adb shell dumpsys battery`：某些 USB-PD 连接会被识别为 AC 而不是 USB，
此时可在已获准的测试期间临时使用 `svc power stayon true`，结束后仍恢复原值。

## 验收与交付

- 本地构建即发布外观（只有一套排版参数）；widget 测试保留 393×852 和 360dp 布局检查，
  真机按其实际逻辑尺寸截图，不能把桌面测试当作原生验收。
- 材质与导航验收：强停冷启、四页切换、底栏点击/页面滑动/取消、菜单与弹层进出、深浅色、前后台。
  卡片、弹层与默认停靠底栏必须保持不透明实色；作为可选底部导航样式的液态玻璃
  （`root_navigation_liquid_glass.dart` 适配的本地 vendor `GlassTabBar.bottom`）是唯一例外。其他位置出现背景模糊、渐变或 Shader 滤镜即为回归。
- 提交前 format、analyze、全量测试及发布外观专项；数据库相关改动跑 ffi 持久化/迁移矩阵。
- 正式 APK/AAB 只由授权后的 CI 发布生成。本地 APK 是诊断证据，不作为正式交付。
- GitHub 自分发 APK 由 CI 校验：原生库只能包含 `arm64-v8a`，且 `versionCode` 必须与 `pubspec.yaml` 的 build number 一致；ABI 拆分不得恢复默认的 versionCode 偏移，否则 GitHub / Play 渠道间无法正常覆盖升级。
- Google Play 上架使用 CI 预发布中的 AAB 上传 Play Console；商店版本由 Play 负责更新，应用内不提供「检查更新」入口。两个渠道使用同一签名，可直接覆盖安装；若未来更改签名配置，需重新确认跨渠道升级。
- CI 成功后下载同签名、更高 versionCode APK 覆盖安装，保留账目；用户验收后才提升 Latest。
- 应用内「检查更新」只识别正式版；预发布版本请在 Releases 页面手动下载。发布后核对 releases 列表中的版本与 APK 元数据。
  用户要求自行通过应用内检查更新升级时，只把用户带到对应的 Release 页面，不代替用户下载或安装。
- 清理测试应用前先列出并核对 package。只卸载确认为本任务测试用途的
  `top.talyra42.verifin.graphicsdiagnostic`；**不得卸载 `top.talyra42.verifin` 或清数据**。
  如果测试应用里已有用户新录入的数据，先明确处理方式再删除。
