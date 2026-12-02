# 多语言（i18n）真机验证清单

多语言（i18n）真机验收指引。安装 CI 构建的 release APK 后按下列顺序验证。

## 实现要点（验证前先了解）

- 语言入口：**我的 → 设置 → 语言**，三个选项：跟随系统 / 简体中文 / English。选择后**即时生效**、无需重启；偏好存本机 KV（`verifin.locale.v1`），不进 JSON 备份，初始化数据时保留。
- 「跟随系统」时按系统语言解析：系统是中文显示中文，其他任何语言显示英文（回落规则：非中文一律英文）。
- **VS Code ARB 诊断**：`l10n.yaml` 只把 `app_zh.arb` 定为模板，`placeholder` 与 `@key` 元数据只要求出现在模板；`app_en.arb` 是翻译文件，不重复维护元数据。仓库的 `.vscode/settings.json` 因此只屏蔽 `missing_metadata_for_key` 与 `placeholder_without_metadata` 两条模板专用告警。真正的键一致性仍由 `test/l10n_keys_test.dart`、`flutter gen-l10n` 与全量测试验证，不能用屏蔽扩展告警代替。
- **种子数据按首启动语言播种**：全新安装（或初始化数据）时，默认账本名（日常账本 / Daily Ledger）、默认分类（餐饮 / Dining…）、个人简介按当时的语言偏好写入。播种后它们是**用户数据**，切换语言不会跟着变（可手动改名）。
- 有意保留中文、不随语言切换的内容：
  - 隐私政策 / 用户协议**正文**（法律文本以中文为准，标题与按钮已本地化）；
  - 银行 / 品牌图标名（工商银行、支付宝等专有名词）；
  - CSV 导入模板的表头（`日期,类型,金额…`，导入格式兼容所需）与逐行错误提示；
  - WebDAV / 平台桥接（SAF 读写）等无界面上下文的**错误消息**——正常流程全部本地化，仅失败提示暂为中文（有意暂缓，未英文化）。检查更新的错误提示已改为 Flutter 侧本地化文案，不再属于这一项。

## 一、切换与持久化（5 分钟）

1. 打开应用（中文界面）→ 我的 → 设置 → 语言，确认三个选项显示为「跟随系统 / 简体中文 / English」。
2. 选 **English**：设置页立即变英文（Theme / Language / App lock / Check for updates…），返回后底部导航文字为 Home / Assets / Reports / Me。
3. **杀掉进程重开**：仍是英文，且应用锁（若开启）锁屏文案为英文（Enter password / Biometric unlock）。
4. 切回**简体中文**，确认即时恢复中文。
5. 选**跟随系统**：把手机系统语言切到英文 → 应用显示英文；切回中文 → 应用中文。

## 二、四大 Tab 全页面走查（英文模式，15 分钟）

切到 English 后逐页检查**不应出现任何中文**（上述「有意保留」除外）：

- **首页**：走势卡（Spending trend / Net / Income / Days tracked / Daily average）、预算卡（Jul budget / Remaining / Budget …）、日历卡（Calendar，周表头 Mon–Sun）、最近交易、空态文案；图表点按气泡的日期应为「Jul 5」样式（中文为「7月5日」）。
- **资产**：资产卡（Net worth / Assets / Liabilities）、分区标题（账户类型 Online payment / Cash…）、资产操作菜单、添加账户表单（含校验错误 Account name is required）、账户详情（Balance trend / Statement day / Due day / 还款提醒条）、隐藏账户页、分组管理页、账户报告页。
- **看板**：顶部「日常 / 月统计 / 年统计」三个 Tab 与各自面板和空态（近 7 日统计、资产汇总、本月收支、预算执行、分类统计（前5 / 全部）、分类 · 标签排行、日趋势、本年收支、收支统计、收支热力）；面板管理页（开关、排序、恢复默认弹窗）。
- **我的**：宫格入口、账本 / 分类 / 标签管理（含各删除确认弹窗与轻提示）、周期记账、个人信息编辑、设置页、鸣谢页、数据管理中枢与「本地备份 / 云备份 / 备份设置」子页全链路（导出 / 导入 / CSV / 本地备份 / 加密 / WebDAV / 初始化双重确认 / 检查更新的弹窗与轻提示）、设置页「更多」的软件日志入口。

## 三、记账链路（英文模式，5 分钟）

1. 快速记账数字键盘 → 保存；交易详情页各行（Type / Category / Account / Date / Time / Note / Tag / Mark reimbursable / Refund）。
2. 转账（From account / To account / Fee）、待报销徽标（Reimbursable）、退款到账徽标（Received）。
3. 交易列表：筛选（时间 / 排序 / 账户 / 分类 / 标签 / 待报销）、搜索占位、多选批量操作栏（Select all / Category / Account / Delete）、删除确认弹窗。
4. 图片附件行（Attachments / Take photo / Choose from gallery）。

## 四、系统集成点（英文模式，10 分钟）

这些是**无界面上下文**的文案，专门写了按语言偏好解析的通道，需重点验证：

1. **桌面小组件**：语言切到 English 后（语言偏好变化会触发一次投影推送），组件正文的指标行应随所选指标变为 Spent today / Spent this week / Spent this month / Last 7 days / Last 30 days / Last 90 days / Budget remaining / Budget used / Net worth / Total assets / Total liabilities（中文为「今日支出」「本周支出」「本月支出」「近 7 日支出」「近 30 日支出」「近 90 日支出」「剩余预算」「已用预算」「净资产」「总资产」「总负债」）；系统选择器里的模板名应变成 Quick entry / Budget progress / Cash flow trend / Net worth。配置页的指标选项使用短文案 Today / This week / This month / Last 7 days / Last 30 days / Last 90 days / Remaining budget / Budget used / Net worth / Total assets / Total liabilities（中文「今日」「本周」「本月」「近 7 日」「近 30 日」「近 90 日」「剩余预算」「已用预算」「净资产」「总资产」「总负债」），同样跟随应用语言。桌面文案来自原生 `strings.xml`，由投影推送携带的应用语言解析，不跟随系统语言。
2. **记账提醒通知**：English 下设置每日提醒，到点后通知标题 / 内容应为英文（Daily reminder / Don't forget to record today's spending!）。
3. **生物解锁系统弹窗**：English 下触发生物解锁，系统弹窗的标题、取消按钮等应为英文（中文模式下应全中文，无中英混杂）。
4. **首启动播种**：卸载重装（或初始化数据），系统语言为英文时完成引导 → 默认账本应为 "Daily Ledger"、分类为 Dining / Transport…；系统语言中文时应为「日常账本 / 餐饮…」。

## 五、中文回归（5 分钟）

切回简体中文后抽查：首页 / 资产 / 看板 / 我的、一次记账、一次删除确认——确认所有文案与当前中文规范一致。自动化测试默认使用中文脚手架覆盖主要流程，真机仍需抽查系统选择器、通知、小组件和生物识别等平台文案。

## 已知限制（验证时不算失败）

- 隐私政策 / 用户协议正文为中文（设计决定）。
- 银行 / 品牌图标名为专有名词，不翻译。
- CSV 模板表头与逐行导入错误为中文（导入格式兼容 + 来源均为中文记账软件）。
- WebDAV 连接失败等**错误提示**暂为中文（有意暂缓，未英文化）。
- 应用语言切换后，已排期的提醒通知按新语言重排要等下一次打开应用或修改提醒设置时生效。
