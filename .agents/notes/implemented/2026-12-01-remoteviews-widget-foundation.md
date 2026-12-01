# 桌面小组件迁移到 RemoteViews（地基）

**结论**：小组件渲染从 Jetpack Glance 完整迁到原生 `RemoteViews` + `AppWidgetProvider`，同时移除
`home_widget`、Compose/Glance 依赖；配置改为强制，预览与桌面共用同一套布局。

> 后续变更：模板与指标改为「模板 × 指标」、快照升 v5、配置升 v2，
> 见 [2026-12-01-widget-metrics-and-preview.md](2026-12-01-widget-metrics-and-preview.md)。本篇其余内容
> 记录的是当时的决策，当前事实以 `docs/dev/home-widgets.md` 与源码为准。

## 背景

旧实现用 `home_widget` 的 Glance Provider。用户可见问题集中在三处：选择器预览与真实落格比例不一致、
添加时因 `configuration_optional` 先落一个「点击进入配置」的空组件、2×2 被误认为应当是正方形。
调研官方文档与 Breezy Weather / Orbit / Cashew 后确认：2×2 在手机网格里是 130×220dp 的高矩形；
`previewLayout` 按 widget 默认尺寸拉伸；`configuration_optional` 允许宿主跳过首次配置；
配置 Activity 只有 `RESULT_OK` 才会让宿主保留新组件。

`home_widget` 0.10.0 在 Android 侧 `api` 依赖 `androidx.glance`，只换渲染器无法真正移除 Glance。

## 备选方案

1. **保留 Glance，重做 previewLayout/PNG**：改动小，但预览与桌面仍是两套布局，且 Glance 依赖无法移除。
2. **Vendor/fork `home_widget`，去掉 Glance 部分**：能保留插件调度/存储，但引入长期 fork 维护。
3. **完整迁 RemoteViews + 内部小型 WidgetBridge**（采用）：Provider、布局、预览、配置、调度全部自有；
   `home_widget` 的共享存储文件名/键名沿用，已有实例配置可迁移。

## 决定

- 四个 Provider 类名保持不变，避免升级丢桌面实例。
- Dart 侧仍只推数字/格式化金额；原生 `WidgetViews` 是唯一渲染入口，`previewLayout` 直接指向实际布局。
- 配置 Activity 启动即 `RESULT_CANCELED`，保存成功才 `RESULT_OK`；Provider 只声明 `reconfigurable`。
- 尺寸按官方 Pixel 网格写 `targetCellWidth/Height`，旧系统 `minWidth/minHeight` 用 `70n−30` 对齐
  （2 列 110dp、4 列 250dp、1 行 40dp、2 行 110dp）；产品明确固定尺寸，不做 resize，也不做应用内添加/管理。
  所有模板占格但可见卡片用 `setViewPadding` 按名字比例居中（2×1/4×2=2:1、2×2=1:1），
  解决不同 Launcher 下被拉成瘦高或扁宽条的问题。
- 午夜刷新由自有 `AlarmManager` + `WidgetUpdateReceiver` 负责，开机/升级重排。
- API 35+ 用 `setWidgetPreview`；API 35 以下统一保留按同一比例导出的 `previewImage` PNG。
- 实例配置扩展 `surface`（default/soft）、`opacity`（100/85/70）、`accent`（royal/mint/amber/indigo）、
  `hideAmounts`；**v1.23.2 已改为 0–100 滑条、相册背景图，并移除 surface/accent 的配置入口**；
  随后 `accent` 端到端移除（旧配置里的该键解码时忽略），`surface` 仅作旧实例兼容并在重新配置时保留；
  背景由独立 `widget_backdrop` ImageView 做 tint + alpha，描边单独一层 `widget_backdrop_border`，文字按实例的浅/深色主题取色（不读取图片亮度）。
  `hideAmounts` 同时隐藏环/曲线，避免用图形反推数值。
- 趋势模板增加 7/30/90 天范围：快照 v3 一次下发 `trend_7`/`trend_30`/`trend_90`，
  实例配置 `trendDays` 选择，原生指标行同步切换；默认 30 天。
- 预算模板增加 `budgetMetric`（remaining/used）：快照同时带 `amount`/`usedAmount`，原生只换金额与指标行。

## 代价 / 风险

- 原生代码量增加，但按 contract/storage/views/providers/updater/preview/bridge 拆分，替换了原先
  一个 558 行的 Glance 文件。
- 旧 Android 的 `previewImage` 仍是构建产物，改视觉要跑 `scripts/widget_previews.dart`。
- 固定尺寸是产品边界，不提供 resize / 应用内添加管理。跨月时预算进入同步提示，趋势/净资产用「截至日期」标注旧快照（见 known-limitations L21）。
- API 35 首次添加时 `readWidgetLocale` 可能返回空串，配置页需把空串当 null，避免 `Locale('')` 断言红屏；配置页 resumed 时重读空账本。
- API 35 实测 Launcher 不保证在系统深浅色变化时主动 `onUpdate`，因此 `WidgetUpdateReceiver` 监听 `CONFIGURATION_CHANGED` 重渲染。

## 验证

- 选择器 PNG 只渲染可见卡片（2×1/4×2=2:1、2×2=1:1），避免旧 Launcher 固定预览容器把透明边距裁掉。

- `flutter analyze`、`flutter test`、`flutter build apk --debug --flavor diagnostic` 通过。
- 仪器测试 `WidgetRemoteViewsInstrumentationTest` 覆盖四 Provider、长金额、短 2×2 预算环、样式/透明度/隐藏金额、趋势范围、删除账本回配置态、预览导出（需真机/模拟器）。
- API 28 Launcher3 实测：添加直接进配置页；取消后桌面不新增组件；选账本保存后组件立即出现；桌面 2×2 实际约 124×160dp，说明 2×2 尺寸随 Launcher 变化。
- 依赖树无 `androidx.glance` / `home_widget`；debug APK 中无 Glance/HomeWidget 类。
