# 桌面小组件

Veri Fin 提供四个固定模板的 Android 桌面小组件：快速记账（`quick_entry`）、预算进度（`budget`）、
收支趋势（`trend`）、净资产（`net_worth`）。渲染完全走原生 `RemoteViews` + `AppWidgetProvider`，
桌面进程不需要启动 Flutter；也没有 Jetpack Glance、Compose 或 `home_widget` 依赖。

**模板决定「怎么排版」，指标决定「展示哪个数字」**：四个模板各有自己的指标组（见下表），
一个实例按保存的 `metric` 渲染。桌面上出现的文字（模板名、指标行、状态行）全部来自
`android/app/src/main/res/values*/strings.xml`，Flutter 只推送数字与格式化后的金额。

| 模板 key | Provider | 选择器/应用内名称 | 可选指标 | targetCell | 典型可用尺寸 | 可见卡片比例 | 呈现 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `quick_entry` | `QuickEntryWidgetProvider` | 快速记账 | 今日 / 本周 / 本月支出 | 2×1 | 130×102dp | 2:1 | 指标行 + 金额 + 记一笔按钮 |
| `budget` | `BudgetWidgetProvider` | 预算进度 | 剩余 / 已用预算 | 2×2 | 130×220dp | 1:1 | 指标行 + 金额 + 使用率环 |
| `trend` | `TrendWidgetProvider` | 收支趋势 | 近 7/30/90 日、本周、本月支出 | 4×2 | 276×220dp | 2:1 | 指标行 + 金额 + 曲线 |
| `net_worth` | `NetWorthWidgetProvider` | 净资产 | 净资产 / 总资产 / 总负债 | 2×2 | 130×220dp | 1:1 | 指标行 + 金额 + 30 点曲线 |

- 自然周从周一 00:00 起、自然月从 1 号起，与应用内「本周/本月」口径一致；曲线只画已经过去的
  日子（本周一只有 1 个点时不画图），不补未来的 0 点。
- 总资产 = 正余额账户折合本位币之和，总负债 = 负余额账户绝对值之和，净资产 = 两者之差
  （与资产页、AI `netWorth` 工具同一口径；缺汇率时三者都不给部分和）。
- 指标 key 是发布契约：Dart 的 `lib/app/widgets/widget_catalog.dart` 与原生
  `WidgetMetrics.kt` 各维护一份，由 `test/widget_catalog_test.dart` 比对；
  一个实例只能选自己模板支持的指标，未知值回退该模板默认值。

“典型可用尺寸”按官方 Pixel 4 竖屏网格估算（`73n-16 × 118m-16`）。手机桌面的格子宽高不同，
2 列×2 行在 Pixel 4 上约 130×220dp，在 Pixel 2（API 28 Launcher3）上实测约 124×160dp。
**所有模板的可见卡片都强制为名字对应的比例**：2×1 和 4×2 为 2:1，2×2 为 1:1。
组件仍占满 Launcher 分配的格子，但 `WidgetViews` 用 `setViewPadding` 把背板和内容收成
目标比例并居中，多余宽度/高度留透明边距；用户看到的是约定形状，不再被 Launcher 的
矩形网格拉成瘦高或扁宽条。选择器与桌面都使用同一套比例；API 35+ 用生成的 RemoteViews，
API 35 以下用按同一比例导出的 `previewImage` PNG。

模板名同时存在于 Android `strings.xml`（选择器要用的原生资源）与 `lib/l10n/app_*.arb`
（应用内宫格与说明），由 `test/widget_string_parity_test.dart` 强制一致。

## 实现结构

Dart 侧只负责“取数、格式化、算投影、决定何时发布”，原生只负责“读共享状态、画 RemoteViews”：

- `lib/app/widgets/widget_catalog.dart`：唯一词表（模板、Provider 类名、默认尺寸、外观与四组指标枚举、应用内名称、默认指标）。
- `lib/app/widgets/widget_projection.dart`：纯函数投影与快照编码、快照结构版本 `widgetSnapshotVersion`。
- `lib/app/widgets/widget_refresh_coordinator.dart`：刷新时机（数据变化防抖、启动/回前台立即推送、切后台冲刷）。
- `lib/app/widgets/widget_service.dart`：投影发布管线（失效信号、三道闸门、串行写入与刷新）。
- `lib/app/widgets/widget_instance_config.dart`：实例配置与配置会话（读账本列表、保存并校验账本与指标）。
- `lib/app/native_widget_preview.dart` + `lib/app/platform_bridge_widget.dart`：应用内预览与通道。
- 原生 `android/app/src/main/kotlin/top/talyra42/verifin/widget/`：
  - `WidgetContract.kt`：模板/外观/配置/展示模型与共享键；`SNAPSHOT_VERSION`。
  - `WidgetMetrics.kt`：指标 key、模板默认值与自然周/月判定。
  - `WidgetStorage.kt`：SharedPreferences 读写、三态解析、旧配置兼容、样例数据；沿用旧
    `HomeWidgetPreferences` 文件名和键名，升级后已有实例配置仍可读取（旧统计范围映射成指标），
    旧快照需等应用推送 v5 后恢复。
  - `WidgetTheme.kt`：浅/深色令牌、尺寸、旧实例背板材质与实例不透明度；强调色固定品牌蓝。
  - `WidgetGraphics.kt`：按实际像素尺寸绘制预算环、迷你曲线与圆角背景图。
  - `WidgetViews.kt`：四个模板的 RemoteViews 构建、点击 PendingIntent、文本/图形绑定。
  - `WidgetProviders.kt` + 根包 `VeriFinWidgetProviders.kt`：Provider 基类与四个**类名稳定**的 Provider。
  - `WidgetUpdater.kt`：全量/单实例刷新、尺寸读取、午夜闹钟与开机/升级 Receiver。
  - `WidgetPreview.kt`：真实 RemoteViews 渲染成位图（应用内预览）与 API 35 generated preview 发布。
  - `WidgetBridge.kt`：`verifin/app` 通道上的共享状态、刷新、配置会话、预览与完成回调。
- `WidgetConfigurationActivity.kt`：独立 Flutter 引擎的配置页，不构造 Controller、不读写账本数据库。

Provider 类名是**发布契约**：Android 用组件名识别桌面实例。四个类必须保留在
`top.talyra42.verifin` 根包，不能随源码搬进 `widget/` 子包，否则升级会丢掉用户已添加的组件。

## 数据契约（设备本地、不进备份）

| key（`HomeWidgetPreferences`） | 内容 |
| --- | --- |
| `verifin.widget.snapshots` | `{"version":5,"<bookId>":{"date":"yyyy-MM-dd","quick_entry":{"today":{"amount":"…"},"week":{"amount":"…"},"month":{"amount":"…"}},"budget":{"remaining":{"amount":"…","usage":0.37},"used":{"amount":"…","usage":0.37}},"trend":{"last7":{"amount":"…","points":[…]},"last30":{…},"last90":{…},"week":{…},"month":{…}},"net_worth":{"net":{"amount":"…","points":[…30 点]},"assets":{…},"liabilities":{…}}}}` |
| `verifin.widget.books` | `[{"id","name"}]`，配置页选择账本用 |
| `verifin.widget.locale` | 应用语言，原生按它解析桌面文案（不与系统语言混用） |
| `verifin.widget.config.<appWidgetId>` | 实例配置 `{"v":2,"bookId":"…","appearance":"system/light/dark","surface":"default","opacity":100,"hideAmounts":false,"metric":"last30","backgroundImage":"data:image/jpeg;base64,…"}` |

- 快照按「模板 → 指标 → 数字」组织，原生按实例配置的 `metric` 取**同名变体**；缺失时退回
  「打开应用同步数据」，不拿别的指标冒充。`amount` 是 Dart 按**该实例所属账本**的单位口径
  格式化好的字符串（单币种 +「隐藏单位」时不含单位）；无法计算（缺汇率、未设预算）时为
  `—`。预算的两个变体各自带 `usage`，环在两个口径下相同。
- `points` 是曲线点（本位币主单位）：近 7/30/90 日固定 7/30/90 个日历日；本周为周一至今天的
  天数、本月为 1 号至今天的天数（周一当天、每月 1 号只有 1 个点，渲染层不画图）。
  任一点缺汇率时整个 `points` 不下发。
- `v` 是配置结构版本（当前 2）。旧配置没有 `metric` 时：`trendDays` 映射成 `last7/last30/last90`，
  `budgetMetric` 映射成 `remaining/used`，其余模板用默认指标；`surface` 只给旧实例兼容，
  配置页不开放、重新配置时**原样保留**（配置页预览也按它渲染，避免预览与桌面不一致）；
  `accent` 已随「强调色固定品牌蓝」移除，旧键在解码时被忽略。
- **快照结构升到 v5**：旧 v4 快照（每个模板一个数字、`trend_7` 平铺）不再被接受，桌面上会显示
  「打开应用同步数据」，等应用更新后首次推送新快照恢复；这是按指标拆分变体的必要代价。
  Dart 的 `widgetSnapshotVersion` 与 Kotlin `SNAPSHOT_VERSION` 必须成对修改，
  由 `test/widget_catalog_test.dart` 强制一致。
- 快照/配置只存在设备本地；删除实例时 Provider 的 `onDeleted` 清理该实例配置，备份不携带。

## 状态机

| 条件 | 表现 | 点击行为 |
| --- | --- | --- |
| 没有实例配置，或配置里的账本已不在 `verifin.widget.books` | 整卡一行「点击进入配置」，**不显示任何金额** | 打开 `WidgetConfigurationActivity`（`ACTION_APPWIDGET_CONFIGURE` + `EXTRA_APPWIDGET_ID` + 带实例 id 的 data） |
| 已配置，但该账本的快照缺失、版本不符或没有该指标的变体 | 一行「打开应用同步数据」 | 打开应用 |
| 预算指标跨月，或本周/本月指标跨期（快照属于上一周/上一月） | 预算显示「打开应用更新预算」，周/月指标显示「打开应用同步数据」 | 打开应用 |
| 已配置且有快照 | 指标行 + 金额 + 环/曲线；同一期内的旧快照追加「截至 MM-DD」 | 整卡打开应用并切到该实例账本；快速记账的 `+` 区域进入快速记账 |

- 「今日支出」在快照日期不是今天时直接显示 `0`，不显示「截至」；本周/本月不做归零，
  同一周/月内显示「截至 MM-DD」，跨期则进入同步态——把上一期的合计显示成本期数据是错的。
- 「点击进入配置」的动作必须同时带 `ACTION_APPWIDGET_CONFIGURE`、`EXTRA_APPWIDGET_ID` 和带实例 id 的
  data：`Intent` 的 extras 不参与 `filterEquals`，只有 data 不同才能保证每个实例的 PendingIntent 互不覆盖。
  已配置组件的点击沿用 `verifin://widget/<id>/<route>?bookId=…` 路由，由 `MainActivity` 解析后交给 Shell。

## 强制配置

Provider 的 `widgetFeatures` **只声明 `reconfigurable`，不声明 `configuration_optional`**。
因此 Android 12+ 的 Launcher 在添加时必定拉起 `WidgetConfigurationActivity`：

1. Activity 启动即把结果设为 `RESULT_CANCELED`；
2. 配置页只在用户点保存时写实例配置、刷新该实例，然后由原生 `finishWidgetConfiguration` 设为
   `RESULT_OK` 并 finish；
3. 用户返回/取消、配置引擎失败或没有可用账本时保持 `RESULT_CANCELED`，宿主不会添加这个组件。

配置页要求选择账本（必选），可选外观（跟随系统/浅色/深色）、背景图片、0–100 不透明度、隐藏金额，
以及该模板的指标（快速记账/趋势叫「统计范围」，预算/净资产叫「显示内容」）。保存前会校验账本属于
当前账本列表、指标属于当前模板，任一不合法都不写配置、不向宿主确认成功。
顶部预览按实例真实尺寸实时反映这些选择，底部保存按钮固定可见。预览区用内置示例背景图，不再读取壁纸或申请权限。
预览面板四周固定留 16dp，卡片本身按模板限制最大宽度（4×2 为 320dp，2×1 为 200dp，2×2 为 180dp），
可用宽度不足时等比缩小；因此 4×2 不会再把整块预览区占满。
应用从未打开过、还没有推送账本时，
页面给出去向（打开应用）和「重新读取账本」而不是空表单；回到配置页会自动重读。
启用应用锁时先验证 PIN/图案，验证前不读取账本名称或真实预览，原生窗口设置 `FLAG_SECURE`。
配置页的独立引擎初始化有界（偏好 5 秒、语言 3 秒超时），失败时 fail closed。

首次添加时如果应用还没推送过账本，配置页显示「打开应用」和「重新读取账本」；从主应用
回到配置页时会自动重读，不需要取消重加。API 35 的新引擎在 locale 尚未写入时按系统语言启动，
不会再构造空 `Locale` 触发 Flutter 断言红屏。

## 尺寸与布局

- `res/xml/*_widget_info.xml` 同时写 `targetCellWidth/Height`（Android 12+）和按旧公式
  `70n-30` 对齐的 `minWidth/minHeight`（旧系统/仍读 dp 的 Launcher）：2 列为 110dp，4 列为 250dp，
  1 行为 40dp，2 行为 110dp。不要让 min 值落在“旧公式 2 行、新公式 1 行”的危险区。
- **产品明确固定尺寸**：`resizeMode="none"`，不声明会被忽略的 `minResize/maxResize`，也不做拖动 resize。
  尺寸变化只来自 Launcher 的网格/屏幕差异；组件内部按可见卡片比例居中，不按 resize 断点重排。
- `res/layout/widget_<template>.xml` 是**唯一布局来源**：实际 RemoteViews 直接使用它；默认文本/图形是固定样例，Provider 在运行时覆盖为真实值。
- 浅色/深色由 `WidgetTheme` 显式设色；布局默认值通过 `values-night/widget_colors.xml` 适配选择器预览。
- 实例背景图在 `WidgetGraphics.background` 中按卡片像素解码、裁剪和圆角化；圆角靠未绘制像素保持
  透明，位图必须是 `ARGB_8888`（`RGB_565` 没有 alpha，会得到不透明黑角）。透明度只作用于背板/背景图。
- 快速记账在 API 26+ 用 `autoSizeTextType` 自动缩放，API 24–25 由 `WidgetViews` 按金额长度设置字号兜底。

## 刷新管线

- 失效信号（`VeriFinController.onWidgetDataChanged`）只挂在真正影响投影的落库咽喉点：
  交易、账户、账本、汇率、预算、预算周期，以及语言偏好（桌面文案随语言）。
  **不挂在整个 `notifyListeners()` 上**——改主题、折叠分区这类无关变化不再重算。
  `test/widget_projection_signal_test.dart` 逐条走过这些入口，防止新增写入点漏通知。
- **版本号在 `WidgetRefreshCoordinator.schedule()` 内部推进**（`markWidgetDataChanged()`）。
  闸门①按「同一数据版本」跳过重复推送，所以「排一次防抖」与「推进版本」必须成对发生；
  把它放在 `schedule` 里，接线处（`main.dart` 的数据变化与语言监听）只挂 `schedule` 就不会漏。
- 三道闸门，按代价从低到高：①同一数据版本已推送过 → 直接返回；②桌面上没有任何实例
  （数据变更触发时）→ 连投影都不算；③推送内容与上次完全相同 → 不写共享存储、不刷 Provider、不排闹钟。
- 冷启动与回前台强制推一次，保证用户之后新添加的实例第一次渲染就能读到数据。
- 进入后台（`paused` / `hidden`）时立即取消 250ms 防抖，先刷盘挂起写入，再强制检查一次投影；
  即使桌面上暂时没有实例，这一步也准备最新快照，供之后新增的组件直接读取。
- **退出应用前同步冲刷**：Shell 连按返回退出前经 `WidgetRefreshScope` 等一次
  `WidgetRefreshCoordinator.flush()`（600ms 超时兜底，超时仍退出，未完成的发布由下次冷启动补推）。
  `test/widget_exit_flush_test.dart` 断言「冲刷完成前不关闭 Activity」与超时路径。
- 投影是纯函数：一次遍历得到逐日支出与账户余额增量，净资产/总资产/总负债曲线按
  「期初余额 + 逐日前缀和」推进（同一份逐日余额同时算出三个口径），趋势的近 7/30/90 日与
  本周/本月共用同一份逐日支出桶；复杂度 `O(交易数 + 账户数 × 天数)`。
  `test/widget_projection_perf_test.dart` 以 20 账户 × 5000 笔数据约束完整投影不超过 40 ms。
- Dart 发布时由 `WidgetBridge.saveWidgetState` 一次性 `commit` 快照/账本/语言，再调用
  `updateWidgets` 让原生刷新所有有实例的 Provider 并重排下一次本地午夜；桌面上没有实例时只写快照，
  不发广播、不排闹钟。
- 午夜：`WidgetScheduler` 用 `AlarmManager.setAndAllowWhileIdle` 在下一个本地 0:00 触发
  `WidgetUpdateReceiver`，刷新后重排；开机/应用更新由同一 Receiver 重排。快照日期与今天不符时，
  「今日支出」在渲染层直接显示 `0`；本周/本月指标由渲染层判断是否跨期。
- 系统深浅色、字体缩放等配置变化也会触发 `WidgetUpdateReceiver` 的全量刷新，`appearance=system`
  的实例不会停在旧主题；这是 API 35 实测发现的现象（Launcher 不保证主动 `onUpdate`）。

## 预览（三层）

| 层 | 适用 | 实现 |
| --- | --- | --- |
| 生成预览 | API 35+ | `AppWidgetManager.setWidgetPreview` 发布 `WidgetViews` 的样例 RemoteViews；指纹 = 应用版本 + 样例版本 + 模板 + 深浅色 + 语言，随发版失效 |
| 选择器预览 | API 35 以下 | 四个模板统一使用**只含可见卡片**的 `previewImage` PNG（2×1/4×2=2:1、2×2=1:1）；不画 Launcher 格子外的透明边距，避免旧选择器容器裁切 |
| 应用内预览 | 应用内 | `renderWidgetPreview` 把**真实 RemoteViews**渲染成位图；画廊按当前账本渲染真实数据，配置页按实例真实尺寸渲染（未选账本时为样例态） |

- 生成预览与选择器预览使用固定样例，**不读用户账目**；样例金额/环/曲线是固定值（每个指标各有样例，
  如本周 7 点、本月 21 点、总资产/总负债各一条曲线），避免选择器里全是 `0` 看起来像坏掉。
- 应用内「我的 → 桌面小组件」页通过 `renderWidgetPreview` 请求原生把**真实 RemoteViews**渲染成位图：
  先按模板真实卡片尺寸（2×1=130×65、2×2=130×130、4×2=276×138dp）渲染，再按各自的展示宽度等比放大
  （4×2 按整宽、其余按列宽）。不直接按展示宽度重排布局，避免固定 11sp/48dp 等尺寸在放大后的卡片里
  显得过小；也不展示格子外的透明边距。
  **画廊是两列瀑布流**：4×2 收支趋势保留整宽（它相当于两列宽），其余三张按卡片高度放进较矮的列，
  添加说明卡补在较矮列的末尾；不再把 2×1 卡片垂直居中到 2×2 旁边，也不按行对齐。
  配置页传入 `widgetId`，原生用 `AppWidgetManager.getAppWidgetOptions` 的真实宽高渲染，因此预览与
  保存后的桌面同比例、同布局；面板再按「强制配置」一节的卡片最大宽度显示，四周保留内边距。
- 16 张选择器 PNG 只渲染可见卡片本身（不包含格子透明边距），由真机渲染器产出：`dart run scripts/widget_previews.dart [<device-id>]`（需要一台已授权设备；多设备时显式指定）。
  改组件视觉后必须重跑，PNG 是构建产物，见 [known-limitations.md](known-limitations.md) L10。
- API 35 以下的选择器 PNG 按系统语言限定符选图，应用内单独切换语言时，实际桌面跟随应用语言，
  但该层预览可能仍是系统语言。API 35+ 生成预览与应用内预览都走 `verifin.widget.locale`，不受此限。

## 备份边界

小组件实例配置只存在设备原生 `HomeWidgetPreferences` 中（按 `appWidgetId`），**不属于备份范围**；
导出/导入不会创建或修改桌面实例。恢复账本后，已有实例在下一次刷新时按自己的设备本地配置读取数据；
删除实例时原生 Receiver 清理对应配置。

## 验收

1. API 31：选择器四张预览互不相同、与各自 targetCell 比例一致；添加后立刻进入配置页；不保存直接返回，
   桌面**不会**新增组件；保存后组件立即按所选账本与外观渲染。
2. API 35+：生成预览随语言、深浅色与版本变化更新；setWidgetPreview 被限流时不崩溃。
3. 四个模板仍占 Launcher 分配的格子，但可见卡片按名字比例（2×1/4×2=2:1、2×2=1:1）居中；不含金额/图表裁切。
4. 强停 Flutter 应用后桌面仍显示快照；跨天后今日支出显示 `0`。
5. 两个实例选择不同账本/外观/背景图片/透明度/指标互不串数据；配置里的账本被删除时回到「点击进入配置」。
6. 调整背景图片、0–100 不透明度和隐藏金额时，配置页预览立即变化；保存后桌面按新样式渲染；
   背景图四个圆角透出桌面壁纸，不是黑色。
7. 快速记账切换今日/本周/本月，趋势切换近 7/30/90 日与本周/本月后，配置页预览与桌面的指标行、金额和
   曲线点数一起变化；本周只在周一至今天出点。
8. 预算切换剩余/已用、净资产切换净资产/总资产/总负债后，指标行和金额（以及净资产曲线）一起变化；
   预算使用率环不变。
9. 跨月且快照未更新时，预算显示「打开应用更新预算」；本周/本月指标跨期时显示「打开应用同步数据」；
   同一期内旧快照的趋势/净资产指标行追加「截至 MM-DD」，不伪装成当天数据。
10. 桌面无实例时改账目：不产生 Provider 刷新与闹钟重排。
11. 运行 `dart run scripts/widget_previews.dart`：仪器测试全绿并重导出 16 张旧启动器预览图。
12. 强停后从磁贴记账并立即离开：组件在离开应用前完成刷新，不依赖下次回前台补推。
13. APK 的依赖树不含 `androidx.glance`、`home_widget` 或 Compose UI。
14. API 35 首次添加且尚未打开应用时：配置页不红屏，显示打开应用/重新读取；创建账本返回后可直接保存；取消不会新增。
15. 系统切换深浅色或字体缩放后，`system` 外观的组件无需打开应用即可重渲染。
16. 升级安装后：旧实例配置（无 `metric`）按 `trendDays`/`budgetMetric` 继续显示原口径；旧 v4 快照在
    打开应用同步前显示同步提示，推送后恢复。
