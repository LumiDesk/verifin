# 账户报告页改版：期间、筛选、图表与「查看更多」

**结论**：把 `AccountReportPage` 从「当前余额全时段 / 收支全时段 / 趋势本月 / 最近交易全时段」四套口径，改成「一个时间范围 + 一组筛选驱动整页」：时间范围沿用交易明细的 8 档筛选与左右步进；余额、期初/期末、余额趋势按账户币种，收入/支出/结余、收支图表、分类构成、最近交易按账本本位币并受分类/标签筛选；最近交易加「查看更多」，带当前账户、时间范围和筛选进入交易明细。新增期初/期末/净变化、收支对比柱状图、支出构成环图。不改 SQLite、备份格式、交易写入语义、AI 与 Android 原生层。

**落地（2026-12-01）**：报告页在 `lib/pages/account_report_page.dart`；`TransactionPeriodBar` 在 `lib/pages/transaction_filter_widgets.dart`；`CategoryCompositionCard` 在 `lib/pages/report_widgets.dart`；`SectionHeaderAction` 在 `lib/app/common_widgets_scaffold.dart`；`accountBalanceWindowSeries` 在 `lib/app/series_math.dart`；`initialTagId` 已加到 `TransactionsPage`。默认本月、最近交易 6 条按确认执行。

---

## 1. 背景与问题

### 1.1 入口

`资产 → 某个账户 → 余额趋势卡片 → 查看报告` 进入 `AccountReportPage`，目前实现在 `lib/pages/account_detail_page.dart`（约 1020–1185 行），是一个 `StatelessWidget`。

### 1.2 现状的四个口径

| 区域 | 当前取数 | 时间口径 | 币种口径 |
| --- | --- | --- | --- |
| 顶部「当前余额 / 收入 / 支出」 | `accountBalance` + `sumByType(entries)`，`entries` 是该账户**全部历史**流水 | 全时段 | 余额=账户币种；收入/支出=本位币 |
| 「余额趋势」 | `accountBalanceSeries` | 本月（`monthAxisLabels(DateTime.now())`） | 账户币种 |
| 「最近交易」 | `controller.entries` 过滤该账户后取前 6 条 | 全时段 | 每条按自身币种 |
| 卡片角标 | `thisMonth` | 本月 | — |

用户看到的是：顶部「整体」，曲线「本月」，列表「最近几笔」，三者互相对不上。除此之外还有两个隐藏问题：

- 顶部同一张卡里，余额是账户币种、收入/支出是账本本位币；多币种账本下虽然金额各带单位，但「收入」「支出」到底属于哪套口径没有说明。
- 页面是 `StatelessWidget`，每次 `notifyListeners` 都在 build 里对全部交易做一次 `where` + `sumByType`，再重建曲线；账本大了以后是纯浪费。

### 1.3 可复用的既有能力

- 时间范围：`TransactionTimeFilter`（全部/本年/本季/本月/本周/近12个月/近30天/近6周）、`_activePeriod()`、`_periodLabel()`、`_movePeriod()` 已在交易明细页存在，但都是私有实现。
- 交易明细页的筛选：搜索框 + 账户/分类/标签/报销/预算胶囊；账户筛选在 `accountId` 固定时锁定。
- 图表：`InteractiveTrendChart`、`InteractiveBarChart`、`VeriDonutChart`，均支持点按/滑动读数与无障碍摘要。
- 统计：`reportSummary`、`reportCategoryStats`、`reportTagStats`、`reportTrend` 已是 `lib/app/report_analysis.dart` 的共享纯函数。
- 分类统计卡：看板月统计的 `_CategoryStatsPanel` 已实现「前 5 / 全部 + 环图 + 图例 + 分段选中」，但私有在看板页。
- 「查看更多」样式：首页「最近交易」卡使用 `SectionHeaderAction`（标题 + 右侧文案 + 圆形箭头，整行可点），目前也私有在 `home_page.dart`。

---

## 2. 目标与非目标

### 目标

1. 页面顶部有明确的时间范围切换与步进；切换后**下方所有非余额区域**按同一范围取数。
2. 提供分类、标签筛选；筛选后收支、图表、分类构成、最近交易一起变，**余额与余额趋势不变**（余额是真实账户状态，不能被分类筛选重算）。
3. 「最近交易」标题右侧加「查看更多」，进入交易明细页并预置当前账户、时间范围、分类、标签。
4. 增加有信息量的数据：期初/期末/净变化、收支对比图、支出构成图、笔数/日均支出/最大单笔。
5. 修复币种口径说明：余额组按账户币种，收支组按本位币，多币种时两组都带单位，并在必要时给一行说明。
6. 不引入新依赖、不改数据库/备份；不把报告页做成第二个交易列表。

### 非目标

- 不做搜索、排序、日期分组、批量操作；这些留在「查看更多」后的交易明细页。
- 不做预算执行卡片（预算是账本级，不是账户级）。
- 不做报告导出、分享、对比上期、AI 解读（可作为后续增强）。
- 不改变账户详情页的编辑、余额调整、还款、信用账单逻辑；报告页保持只读。
- 不改变退款/转账的既有会计口径（退款不进通用时间线、转账不计收支）。

---

## 3. 备选方案与否决原因

1. **只加一个「日 / 月」分段控件**：解决不了「全部 / 本周 / 近 30 天」等范围，也无法和「查看更多」的筛选一一对应。否掉。
2. **用 `MonthSwitcher` + 粒度分段控件**：`MonthSwitcher` 只负责步进某个锚点，范围选择还得再加一个控件；两行控件比交易明细的一行胶囊更重，且与「交易明细第一行第一个」不一致。否掉。步进行为与触感仍对齐 `MonthSwitcher`。
3. **收入/支出也换算成账户币种**：单账户口径看似统一，但分类/标签统计、退款净额、跨币退款全部要按账户币种重算，且与看板、交易明细、AI 的本位币口径分叉。否掉。
4. **筛选也作用于余额趋势**：余额是账户真实状态，「餐饮」筛选后的余额曲线没有会计含义。否掉。
5. **复制一份分类环图给报告页**：两套环图必然漂移；把看板的私有面板抽成共享卡。采用。
6. **报告页加搜索/排序/分组**：会让报告页变成第二个交易列表，和「查看更多」重复。否掉。
7. **报告页加预算执行**：预算按账本/周期，不能按账户拆；加上会制造假的「账户预算」。否掉。
8. **默认「全部时间」**：与现有趋势默认「本月」冲突，首屏容易变成全历史平均值；默认「本月」更接近当前体验。采用「本月」。

---

## 4. 决定后的信息架构

### 4.1 页面结构（自上而下）

```
VeriHeader（账户报告 / 账户名）
时间范围栏：‹ 12月 ›  [本月 ▾]
筛选行：[全部分类 ▾] [全部标签 ▾]  [清空筛选]
余额卡：当前余额 + 期初 / 期末 / 净变化 + 口径说明
余额趋势卡：折线图（按范围自适应日/月粒度）
收支概览卡：收入 / 支出 / 结余 + 笔数 / 日均支出 / 最大单笔
收支对比卡：收入/支出双柱（按范围自适应日/月粒度）
支出构成卡：环图 + 前5/全部 + 图例
最近交易卡：最多 6 条 + 「查看更多 ›」
```

账户从未有过交易时，只保留「余额卡 + 一个空状态卡」，不渲染三张空图表。

### 4.2 时间范围

直接复用交易明细的 `TransactionTimeFilter` 8 档与同一套窗口计算：

- `全部`：以该账户流水的**最早/最晚生效日**为界（含未来日期；详见 4.6）。
- `本年 / 本季 / 本月 / 本周`：自然年/季/月/ISO 周（周一至周日）。
- `近12个月 / 近30天 / 近6周`：以锚点为终点向前推的滚动窗口。

行为：

- 胶囊标签打开锚点菜单（8 档），选档后锚点回到今天。
- 非「全部」时显示 `‹` `›` 步进；步进单位与交易明细一致（年/季/月/周/12月/30天/6周）。
- **报告页不进入未来期间**：当前窗口已包含今天时 `›` 禁用（`全部` 也禁用）。交易明细页保持现状，不跟着改。
- 时间范围是临时界面状态：不持久化、不进备份，每次进入回到「本月」。
- 卡片右上角显示当前范围文案（`本月`、`2025年3月`、`近30天` 等，复用交易明细的标签规则），保证「卡片上的期间文字成对出现」。

### 4.3 筛选

两个胶囊，作用于**收支及其图表、最近交易**：

- **分类**：复用 `showCategoryPickerSheet`，顶部「全部分类」；选中某个分类时连同全部子孙分类一起命中（与交易明细一致）。
- **标签**：只列本账本已有标签 + 「全部标签」；不提供交易明细里的「无标签 / 有标签」快捷项（那两项无法一一传给交易明细，先不做）。
- 任一筛选生效时显示「清空筛选」，一次清掉分类与标签。
- 账本没有标签时隐藏标签胶囊。
- 选中分类筛选时隐藏「支出构成」卡：筛选后只剩该分类树，环图没有信息量；标签筛选仍显示分类构成。分类筛选下的子分类下钻列为后续增强，不在本期。
- 筛选同样是临时状态，不持久化。

### 4.4 作用域矩阵

| 区域 | 受时间范围影响 | 受分类/标签筛选影响 | 币种 |
| --- | --- | --- | --- |
| 当前余额 | 否（它是「现在」） | 否 | 账户币种 |
| 期初 / 期末 / 净变化 | 是 | 否 | 账户币种 |
| 余额趋势 | 是 | 否 | 账户币种 |
| 收入 / 支出 / 结余 | 是 | 是 | 账本本位币 |
| 笔数 / 日均支出 / 最大单笔 | 是 | 是 | 账本本位币 |
| 收支对比图 | 是 | 是 | 账本本位币 |
| 支出构成 | 是 | 是 | 账本本位币 |
| 最近交易 | 是 | 是 | 每条自身币种 |

筛选生效时，余额卡底部显示一行小字：「分类、标签筛选不影响余额」。这是有意为之，不是遗漏。

### 4.5 金额与币种

- 余额、期初、期末、净变化：`formatUserMoney(value, account.currencyCode)`。
- 收入、支出、结余、图表、分类构成、笔数相关金额：`formatUserMoney(value, activeBook.baseCurrencyCode)`。
- 不新增 `forceUnit: true`：多币种账本下这些格式化函数本来就带单位；单币种账本隐藏单位时，账户币种 = 本位币，不存在歧义。遵守 `docs/dev/multi-currency.md` 的「账户报告页头不声明单一货币单位，余额、收入与支出各自按实际币种显示单位」。
- 账户币种与本位币不同时，余额卡加一行「余额按 USD 计」，收支卡加一行「收支按 CNY 计」；相同则不显示，避免噪声。
- 余额卡固定一行脚注：「期末变化含转账、退款到账与手续费」——解释为什么「净变化」不一定等于「结余」。

### 4.6 余额与收支的取数定义

设账户为 `A`，时间窗口为闭区间 `W = [start, end]`（日历日），`D(e)` 为 `accountEffectDate(e)`（退款按到账日，其它按发生日）。

- `E_all(A)`：`entryTouchesAccount(e, A.id)` 的全部本账本流水（含转账两端、退款）。
- **当前余额**：`accountBalance(A)`（包含全部日期，含未来日期的交易）。
- **期初余额** = `A.initialBalance + Σ_{D(e) < start} accountDeltaForEntry(e, A.id)`。
- **期末余额** = `期初 + Σ_{start ≤ D(e) ≤ end} accountDeltaForEntry(e, A.id)`。
- **净变化** = 期末 − 期初。
- 转账：`accountDeltaForEntry` 已含两端与手续费；同账户转账只算一次，不重复。
- 退款：只有已到账（`settledAt != null`）计入 `D(e)`；待到账不影响余额。
- **「全部」窗口**：`start` 取该账户流水最早生效日（没有则今天），`end` 取 `max(今天, 最晚生效日)`。因此「全部」的期末余额 == 当前余额（含未来日期交易）。非「全部」的历史期间，期末是那个期间结束时的余额，通常不等于当前余额——这是正确的，卡片分别标「当前余额」「期末余额」。
- 余额趋势按生效日累计，所选期间内已录入的未来日期交易也会画进曲线（与「当前余额」的既有口径一致）；它不是「截至今天」的曲线。

收支（只统计 `expense` / `income`，转账与退款不计）：

- `E_period` = `{e ∈ E_all | occurredAt(e) ∈ W}`（按发生日归属期间；退款本身不进收支）。
- `E_flow` = `E_period` 中类型为收入/支出、且命中当前分类/标签筛选的条目。
- **收入** = `Σ netBaseAmount`（收入）。
- **支出** = `Σ netBaseAmount`（支出；已到账退款会冲减原支出，即使退款到账日在另一个期间）。
- **结余** = 收入 − 支出。
- **笔数** = `E_flow` 的收入 + 支出笔数（与 `reportSummary.entryCount` 一致；不含转账）。
- **日均支出** = `proratedMinorUnits(支出, 1, 已过天数)`；已过天数 = 窗口起点到今天的天数，窗口完全在过去则取整段天数，窗口完全在未来则不显示；期间内存在晚于今天的交易时也不显示（分子含未发生支出）。禁止用 `double` 手算。
- **最大单笔支出** = `E_flow` 中支出的最大 `netBaseAmount`；没有支出时显示「—」。
- 这是账本口径的**收支统计**，不是该账户的现金流：跨账户退款会按原支出冲减（不论钱退到哪个账户），转账与手续费完全不计。账户真实现金变化看「净变化」与余额趋势。
- 脚注：退款到账、转账、手续费都会改变余额，但不进「收支」；所以「净变化」与「结余」可能不相等。这是既有口径（见 `docs/dev/refund.md`），本次只负责把它说明白。

### 4.7 图表粒度

| 时间范围 | 余额趋势 | 收支对比 |
| --- | --- | --- |
| 本周 / 本月 / 近30天 / 近6周 | 按天 | 按天 |
| 本季 | 按天 | 按月 |
| 本年 / 近12个月 | 按月 | 按月 |
| 全部 | 按月（从最早月份到当前月） | 按月 |

- 本季刻意不统一粒度：余额折线按天保留细节（最多 92 个点，折线可读），收支柱按月避免 90 根柱子挤成一堵墙（与 `reportTrend` 现有的「> 62 天按月」一致）；两张卡都标同一期间，粒度差只影响可读性，不影响口径。
- 「本年 / 近12个月 / 全部」默认按月；当窗口总跨度 ≤ 62 天时按天（新账户的「全部」仍能看到逐日细节）。余额趋势用 `window.days.length > 62` 判断，收支柱沿用 `reportTrend` 的同一阈值。
- 横轴标签稀疏化：≤ 10 个点全显示；更多时按 `(count / 6).ceil()` 间隔显示，首尾保留。
- 余额纵轴用 `balanceAxisLabels(values, l10n, currencyCode: account.currencyCode)`，负余额（信用卡）由它处理 min/max 与零值精度。
- 收支纵轴用 `reportAxisLabels(max(收入, 支出))`（本位币）。
- 余额折线颜色沿用账户详情页的 `veriSemantic(context, veriBlue)`；收入/支出柱用 `veriIncome` / `veriExpense`；环图用 `veriChartPalette(context)`。
- 所有图表保留 `InteractiveTrendChart` / `InteractiveBarChart` / `VeriDonutChart` 自带的点按、滑动、气泡与 Semantics。

---

## 5. 用户看到的变化

### 5.1 改版前

```
账户报告
┌ 当前余额 0 $ │ 收入 72 ¥ │ 支出 72 ¥ ┐   ← 全时段、两种币种
└──────────────────────────────────────┘
┌ 余额趋势                        本月 ┐
│ 本月曲线                              │
└──────────────────────────────────────┘
┌ 最近交易                              ┐
│ 6 条（全时段，不分筛选）               │
└──────────────────────────────────────┘
```

### 5.2 改版后

```
账户报告
‹ 12月 ›  [本月 ▾]                         ← 时间范围（8 档）
[全部分类 ▾] [全部标签 ▾]                  ← 筛选（分类/标签）
┌ 余额                          12月 ┐
│ 当前余额                              │
│ 0 $                                   │
│ 期初 0 $   期末 0 $   净变化 0        │
│ 余额按 USD 计 · 期末变化含转账、退款到账与手续费 │
└──────────────────────────────────────┘
┌ 余额趋势                        12月 ┐
│ 折线图（按天/按月）                    │
└──────────────────────────────────────┘
┌ 收支概览                        12月 ┐
│ 收入 72 ¥   支出 72 ¥   结余 0        │
│ 2 笔收支 · 日均支出 2.4 ¥ · 最大单笔 72 ¥ │
└──────────────────────────────────────┘
┌ 收支对比                        12月 ┐
│ 收入/支出双柱                          │
└──────────────────────────────────────┘
┌ 支出构成                        12月 ┐
│ 环图 + 前5/全部 + 图例                 │
└──────────────────────────────────────┘
┌ 最近交易                    查看更多 › ┐
│ 6 条（当前范围 + 筛选）                │
└──────────────────────────────────────┘
```

### 5.3 交互细节

- **切换时间范围**：点胶囊选档 → 锚点回到今天 → 余额（期初/期末）、趋势、收支、图表、列表全部刷新；「当前余额」不变。
- **步进**：`‹` / `›` 按档位步进；当前窗口含今天时 `›` 禁用；每次步进发 `VeriHaptics.tick()`。
- **筛选**：选分类/标签 → 收支、图表、分类构成、列表刷新，余额与趋势保持；出现「清空筛选」。
- **查看更多**：整行可点，进入交易明细，账户锁定为当前账户，时间档/锚点、分类、标签全部预置；用户可在明细页继续搜索、排序、分组、清空筛选。预览没有可展示的交易时整行不渲染，只留空态。
- **颜色**：收入/支出/结余/净变化经 `veriSemantic` 取语义色；零金额用中性色，不出现 `-0`；信用卡负余额沿用账户详情的负值色。
- **空态**：
  - 账户从无交易：余额卡 + 一张「该账户还没有交易记录」，不渲染图表。
  - 当前范围无交易：余额卡 + 趋势（平线/空态）+ 收支 0 + 最近交易「该时间段没有交易」；余额仍可能因退款到账/转账而变化，趋势会体现，收支对比与支出构成只在有对应数据时渲染。
  - 筛选后无匹配：收支卡与列表使用「没有匹配交易 / 换一个分类或标签再试」，并保留「清空筛选」。
  - 分类筛选生效时支出构成卡整卡不渲染；清空分类筛选后恢复。
- **点交易行**：仍进交易详情；返回后因 Controller 通知自动刷新。
- **只读**：报告页不提供余额调整、记账、编辑入口；这些仍在账户详情页。

---

## 6. 技术实现

### 6.1 文件清单

| 文件 | 改动 |
| --- | --- |
| `lib/pages/account_report_page.dart` | **新增**：`AccountReportPage` 改成 `StatefulWidget`，承载期间/筛选/派生缓存/全部卡片 |
| `lib/pages/account_detail_page.dart` | 移除 `AccountReportPage`，加 `export 'account_report_page.dart';` 保持既有测试 import 不变 |
| `lib/app/transaction_period.dart` | **新增**：从交易明细抽出 `TransactionTimeFilter`、窗口/标签/步进/可前进/已过天数/全部时间窗口等纯函数 |
| `lib/pages/transaction_filter_widgets.dart` | **新增**：`TransactionPeriodBar`（从 `_TransactionFilterBar` 抽出） |
| `lib/pages/entry_filter_pickers.dart` | **新增**：分类/标签筛选选择器的共享调用（交易明细与报告页复用） |
| `lib/pages/transactions_pages.dart` | 改用共享期间/选择器；`TransactionTimeFilter` 通过 `export` 保持可见；新增 `initialTagId` |
| `lib/app/series_math.dart` | **新增**：`accountBalanceWindowSeries`、`AccountBalanceWindowSeries`、稀疏月份轴标签；当前月曲线可委托新实现 |
| `lib/app/report_analysis.dart` | **新增**：`sparseTrendLabels`（`ReportTrend` 的横轴稀疏标签） |
| `lib/pages/report_widgets.dart` | **新增**：从看板抽出 `CategoryCompositionCard`（环图 + 图例 + 前5/全部） |
| `lib/pages/reports_page.dart` | 改用 `CategoryCompositionCard`，删除私有分类环图面板 |
| `lib/app/common_widgets_scaffold.dart` | 从首页移入 `SectionHeaderAction`（+ 私有圆形箭头），供首页与报告页共用 |
| `lib/pages/home_page.dart` | 删除 `SectionHeaderAction`，改用共享件 |
| `lib/l10n/app_zh.arb` / `app_en.arb` | 新文案（见 6.6），中英同步 |
| `test/transaction_period_test.dart` | **新增**：窗口/标签/步进/边界 |
| `test/series_math_test.dart` | 扩展：窗口余额序列、期初期末、转账/退款/负余额/月粒度 |
| `test/report_analysis_test.dart` | 扩展：`sparseTrendLabels` 稀疏标签 |
| `test/account_report_test.dart` | **新增**：期间、筛选、查看更多、币种、空态、图表 |
| `test/reports_category_test.dart` | 回归：抽取后键与行为不变 |
| `test/entries_test.dart` | 回归：期间/筛选胶囊与锚点菜单 id 不变 |
| `CHANGELOG.md`、`docs/design/components.md`、`docs/design/ui-guidelines.md`、`docs/product/product.md`、`docs/product/acceptance-checklist.md` | 同一提交同步 |

不改：`lib/data/`、`lib/app/backup/`、`lib/app/models/`、`lib/app/ai/`、`android/`、`pubspec.yaml`。

### 6.2 期间逻辑抽取（`lib/app/transaction_period.dart`）

把交易明细的私有实现原样搬出并补上「报告页需要的边界」：

```dart
enum TransactionTimeFilter { all, year, quarter, month, week, last12Months, last30Days, last6Weeks }

DateWindow? transactionPeriodWindow(TransactionTimeFilter filter, DateTime anchor);
String transactionPeriodLabel(
  TransactionTimeFilter filter,
  DateTime anchor,
  AppLocalizations l10n, {
  DateTime? now,
});
DateTime shiftTransactionPeriodAnchor(
  TransactionTimeFilter filter,
  DateTime anchor,
  int direction,
);
bool transactionPeriodCanStepForward(
  TransactionTimeFilter filter,
  DateTime anchor, {
  DateTime? now,
});
int elapsedDaysInWindow(DateWindow window, {DateTime? now});
DateWindow allTimeWindowFor(Iterable<LedgerEntry> entries, {DateTime? now});
```

约束：

- 全部日历运算走 `calendarDaysBetween` / `addCalendarDays` / `DateUtils.getDaysInMonth`，禁止 `difference().inDays` 与 `Duration(days:)`。
- `transactionPeriodWindow` 的边界必须与交易明细现状逐字一致（ISO 周、季度首月、近12个月从 11 个月前的 1 号起、近30天含今天、近6周到本周日）。
- `allTimeWindowFor` 同时看 `occurredAt` 与 `settledAt`，保证余额侧不漏已到账退款。
- 交易明细页只换实现，不改语义；`TransactionTimeFilter` 继续从 `transactions_pages.dart` 可见（`export`），避免测试与调用点 import 变化。

### 6.3 余额窗口序列（`lib/app/series_math.dart`）

```dart
class AccountBalanceWindowSeries {
  const AccountBalanceWindowSeries({
    required this.values,
    required this.bucketEnds,
    required this.openingBalance,
    required this.closingBalance,
    required this.monthly,
  });

  final List<int> values;          // 每个日/月桶结束时的余额
  final List<DateTime> bucketEnds; // 气泡标题用
  final int openingBalance;        // 窗口开始前
  final int closingBalance;        // 窗口结束时
  final bool monthly;
}

AccountBalanceWindowSeries accountBalanceWindowSeries({
  required Account account,
  required Iterable<LedgerEntry> entries, // 传该账户全部流水，不要先按窗口过滤
  required DateWindow window,
  required bool monthly,
});
```

实现要点：

- 一次遍历：`D(e) < start` 累进期初；窗口内按日/月桶累加；`> end` 忽略。
- 日粒度：`values.length == window.days.length`，每天累加后写入。
- 月粒度：从 `start` 所在月到 `end` 所在月生成桶；每个桶取月末（最后一桶取 `window.end`）累计。
- 同账户转账用 `accountDeltaForEntry` 只算一次；退款只在已到账且 `settledAt` 落在窗口时计入。
- 负余额不钳制。
- 旧 `accountBalanceSeries` **委托**新函数（`monthWindowFor(now)` + 日粒度），不保留两套实现；加「委托前后本月结果一致」的回归测试，避免两条口径漂移。

### 6.4 共享组件抽取

#### `TransactionPeriodBar`

从 `transactions_pages.dart` 的 `_TransactionFilterBar` 原样搬出，公开为：

```dart
class TransactionPeriodBar extends StatelessWidget {
  const TransactionPeriodBar({
    required this.label,
    required this.showNavigation,
    this.onPrevious,
    this.onNext,
    required this.onTap,
  });
}
```

- `showNavigation == false`（全部）只显示胶囊。
- `onPrevious/onNext == null` 时按钮禁用；报告页在「当前窗口含今天」时把 `onNext` 传 null。
- 点击箭头发 `VeriHaptics.tick()`（与 `MonthSwitcher` 一致）；交易明细因此也获得期间步进触感，属于一致性修正。
- 胶囊本体仍由调用页包 `AnchoredMenuChoice<TransactionTimeFilter>`，菜单 id 在交易明细保持 `transaction_time_*`，报告页用 `account_report_time_*`。

#### `CategoryCompositionCard`（`lib/pages/report_widgets.dart`）

把看板 `_CategoryStatsPanel`、`_categoryStatsSlices`、`_CategoryStatsLegendRow` 搬出并参数化：

```dart
class CategoryCompositionCard extends StatefulWidget {
  const CategoryCompositionCard({
    required this.entries,      // 已按期间/筛选过滤
    required this.title,
    this.type = EntryType.expense,
    this.keyPrefix = 'category_stats',
    this.periodKey,             // 期间/筛选变化时重置选中
    this.currencyCode,          // null = 沿用现有无单位格式化；非空 = formatUserMoney
  });
}
```

- 看板调用：`entries: entriesInWindow(controller.entries, window)`、`title: l10n.panelCategoryStatsLabel`、默认 `keyPrefix`、`periodKey: '${window.start}|${window.end}'`；既有测试键 `category_stats_card` / `category_stats_range_top5` / `category_stats_center_*` 不变。
- 报告页调用：`entries: flowEntries`、`title: l10n.accountReportCategoryTitle`、`keyPrefix: 'account_category_stats'`、`periodKey: deriveSignature`、`currencyCode: baseCurrencyCode`。
- 只做搬家 + 参数化，不改取数、配色、空态与选中逻辑。

#### 筛选选择器

`showCategoryPickerSheet` / `showOptionSheet` 的调用与「全部分类」「全部标签」哨兵处理抽到 `lib/pages/entry_filter_pickers.dart`：

```dart
Future<String?> pickEntryCategoryFilter(
  BuildContext context,
  VeriFinController controller, {
  String? selectedId,
});
Future<String?> pickEntryTagFilter(
  BuildContext context,
  VeriFinController controller, {
  String? selectedId,
});
```

- 返回 `null` 表示取消；返回「全部」哨兵表示清空该维度。调用页再映射成 `_selectedCategoryId` / `_selectedTagId`。
- 交易明细的「无标签 / 有标签」快捷项仍留在原页，共享函数只覆盖两边都要的具体分类/具体标签；避免把选择器参数化成配置怪物。

#### `SectionHeaderAction`

从 `home_page.dart` 搬到 `common_widgets_scaffold.dart`，由 `common_widgets.dart` 导出：

- 保留现有外观：标题、右侧文案、圆形箭头、整行 `InkWell`。
- 补 `Semantics(button: true)`，并把 `trailing` 改为可选（报告页仍传「查看更多」）。
- `test/material_stability_test.dart` 已同时 import `common_widgets.dart` 与 `home_page.dart`，搬家后仍可编译。

### 6.5 报告页状态与派生缓存

```dart
class _AccountReportPageState extends State<AccountReportPage> {
  TransactionTimeFilter _timeFilter = TransactionTimeFilter.month;
  DateTime _periodAnchor = DateTime.now();
  String? _selectedCategoryId;
  String? _selectedTagId;
  _AccountReportData? _derived;
  List<Object?>? _signature;
}
```

`_ensureDerived(controller, context)` 的签名包含：`controller.entries`、`controller.accounts`、`controller.categories`、`controller.tags`、账户 id、时间档、锚点、分类、标签、locale、`currencyFractionStyle`、`moneyUnitStyle`、`hideUnitInSingleCurrency`、`activeBookUsesMultipleCurrencies`。签名不变则复用上一轮结果，避免无关 `notifyListeners` 反复全量过滤。

一次派生输出：

- `window`（`all` 时用 `allTimeWindowFor`）；
- `accountEntries`（该账户全部流水，余额侧用）；
- `periodEntries`（窗口内，按发生日；最近交易用）；
- `flowEntries`（收入/支出 + 分类/标签筛选；收支与图表用）；
- `balanceSeries`（`accountBalanceWindowSeries`）；
- `summary`（`reportSummary(flowEntries)`）；
- `dailyAverage`、`largestExpense`；
- `incomeTrend` / `expenseTrend`（`reportTrend` ×2；它现有的「> 62 天按月」正好符合 4.7 的收支柱粒度，本季即按月）；
- `recentEntries`（`periodEntries` 去退款 + 筛选后取 6）。

不要按当前账本过滤后的分类/标签列表回传保存——报告页只读，不写库。

### 6.6 新文案（中英 ARB 同步）

| key | zh | en |
| --- | --- | --- |
| `viewMore` | 查看更多 | View all |
| `accountReportBalanceTitle` | 余额 | Balance |
| `accountReportOpeningBalance` | 期初余额 | Opening balance |
| `accountReportClosingBalance` | 期末余额 | Closing balance |
| `accountReportNetChange` | 净变化 | Net change |
| `accountReportBalanceChangeNote` | 期末变化含转账、退款到账与手续费 | Period change includes transfers, settled refunds, and fees |
| `accountReportBalanceInCurrency` | 余额按 {currency} 计 | Balances in {currency} |
| `accountReportFlowTitle` | 收支概览 | Income & expense |
| `accountReportFlowInCurrency` | 收支按 {currency} 计 | Income and expense in {currency} |
| `accountReportFlowCount` | {count} 笔收支 | {count} income/expense entries |
| `accountReportAverageDailyExpense` | 日均支出 | Average daily expense |
| `accountReportLargestExpense` | 最大单笔 | Largest expense |
| `accountReportNoEntriesInPeriod` | 该时间段没有交易 | No transactions in this period |
| `accountReportNoMatchDesc` | 换一个分类或标签再试。 | Try a different category or tag. |
| `accountReportBalanceFilterNote` | 分类、标签筛选不影响余额 | Category and tag filters don't affect the balance |
| `accountReportFlowChartTitle` | 收支对比 | Income vs expense |
| `accountReportCategoryTitle` | 支出构成 | Expense breakdown |

- 复用现有：`currentBalance`、`entryTypeIncome`、`entryTypeExpense`、`netLabel`、`entriesCount`、`monthNumber`、`yearMonth`、`dateMonthDay`、`allEntries`、`categoryAll`、`allTags`、`clearFilters`、`filterTimeTitle`、`timeAll`、`noMatchTitle`、`accountNoEntriesDesc`、`panelRecentLabel`、`categoryStatsModeTop5/All`、`noDimData/noDimDesc`、`othersLabel`。
- 所有新键必须被 `lib/` 或 `test/` 引用，否则 `test/l10n_keys_test.dart` 失败；中英键集必须一致。
- 日期/月份一律走 l10n helper；图轴标签复用 `series_math` / `reportTrend` 的既有短标签约定，不新拼用户可见日期。

### 6.7 「查看更多」参数

`TransactionsPage` 增加：

```dart
final String? initialTagId;
```

`initState` 里 `_selectedTagId = widget.initialTagId;`；只接受具体标签 id（不接受「无标签/有标签」哨兵）。报告页传：

```dart
TransactionsPage(
  accountId: account.id,
  initialTimeFilter: _timeFilter,
  initialPeriodAnchor: _periodAnchor,
  initialCategoryId: _selectedCategoryId,
  initialTagId: _selectedTagId,
  title: l10n.accountEntriesTitle(account.name),
)
```

交易明细页已有 `accountLocked`（`widget.accountId != null` 时账户胶囊锁定），分类/标签胶囊可继续改，搜索/排序/分组/批量操作照旧。

### 6.8 性能

- 派生数据只在签名变化时计算；渲染路径只读已算好的 list，不再 `where`/`sum`。
- 余额曲线一次遍历；收支双柱一次遍历生成两条序列；分类统计复用 `reportCategoryStats`。
- 折线点上限：日粒度 ≤ 92（本季），月粒度从最早月份到当前月；不做无限日点。
- 列表最多 6 行，无分页问题。
- 不新增依赖、不新增 I/O、不在渲染路径读数据库。

---

## 7. 测试计划

### 纯函数

- `test/transaction_period_test.dart`
  - 8 档窗口的起止（闰年 2 月、季度、跨年 ISO 周、近12/30/6 周）。
  - 标签在当前年/往年/滚动窗口的文案。
  - 步进：年/季/月/周/12月/30天/6周；`all` 不步进。
  - `transactionPeriodCanStepForward`：本月禁、上月放、全部禁、未来窗口禁。
  - `elapsedDaysInWindow`：本月按今天、过去整段、未来 0。
  - `allTimeWindowFor`：含 `settledAt` 的最晚日期、未来交易、空列表。
- `test/series_math_test.dart`
  - 窗口前基线、窗口内每日累计、窗口后忽略。
  - 转账转出/转入/手续费、同账户转账。
  - 退款按到账日、待到账不计、跨窗口退款。
  - 负余额（信用卡）、月粒度月末值、期末与当前余额在「全部」下一致。
  - 与旧 `accountBalanceSeries` 的本月结果等值。
- `test/report_analysis_test.dart`
  - `sparseTrendLabels` 的 ≤10 全显、长序列间隔、首尾保留。

### Widget

- `test/account_report_test.dart`
  1. 默认「本月」：只统计本月收支；当前余额仍是全量；上月交易不进来。
  2. 切到「本年」/上一月：摘要、趋势、列表随之变化；`当前余额` 不变。
  3. `‹` / `›` 步进改变锚点；当前窗口时 `›` 禁用。
  4. 分类筛选：收支/图表/列表收窄，余额文本与趋势 `values` 不变；出现「清空筛选」；支出构成卡隐藏。
  5. 标签筛选同理；账本无标签时不显示标签胶囊。
  6. 「查看更多」：进入 `TransactionsPage`，断言 `accountId`、`initialTimeFilter`、`initialPeriodAnchor`、`initialCategoryId`、`initialTagId` 正确；页面内账户胶囊锁定、分类/标签胶囊显示所选值。
  7. 空态：账户无交易 → 只有余额 + 空态；当前范围无交易 → 期间空态文案；筛选无匹配 → `noMatchTitle` + `accountReportNoMatchDesc`。
  8. 外币账户：余额/期初期末带账户币种单位，收支/图表带本位币单位；不出现无单位的歧义金额。
  9. 最近交易最多 6 条，标题行有「查看更多」。
  10. 图表存在且可点：`InteractiveTrendChart` / `InteractiveBarChart` / `VeriDonutChart` 至少各一（有数据时）。
  11. 360dp 宽 + 大字号（1.5/2.0）无 overflow；深色主题无异常。
- 回归
  - `test/reports_category_test.dart`：抽取后默认键与行为不变。
  - `test/entries_test.dart`：时间/排序/分组/筛选胶囊、锚点菜单 id、空态与清空筛选不变。
  - `test/accounts_assets_test.dart`：多币种报告仍同时出现 `10 $` 与 `72 ¥`，页头不出现「单位：」。
  - `test/single_currency_unit_test.dart`：账户报告页头仍只留账户名。
  - `test/design_consistency_test.dart`：把 `AccountReportPage` 加入页面清单（用 `controller.accounts.first` 构造），断言 360/393 + 浅/深色下可返回且无异常。
  - `test/haptics_*`：期间步进发 `tick`，不引入直接 `HapticFeedback`。

### 真机/模拟器

- `diagnostic` flavor：393×852 与 360dp，浅/深色，系统字号 1.0/1.5/2.0。
- 外币账户、信用卡负余额、无交易账户、上千笔账本滚动与图表切换。
- 图表点按/滑动气泡数值与卡片汇总一致；切换范围/筛选后无残留选中点。
- 「查看更多」→ 改筛选 → 返回报告页，期间/筛选保持；编辑交易后返回自动刷新。
- 离开报告页再进入回到「本月」、无筛选（临时状态不持久化；报告页不是根 Tab，冷启动不会自动回到它）。

---

## 8. 文档与 CHANGELOG

同一提交内更新：

- `docs/design/components.md`：新增 `TransactionPeriodBar`、`CategoryCompositionCard`、`SectionHeaderAction`、`accountBalanceWindowSeries`、`transactionPeriod*` 纯函数条目；标注 `SectionHeaderAction` 已从首页移入公共组件。
- `docs/design/ui-guidelines.md`：新增「账户报告」小节——期间是临时状态、默认本月、不能进未来；余额/趋势不受分类标签筛选；收支与图表按本位币；「查看更多」的预置参数与交易明细一致。
- `docs/product/product.md`：资产段落补一句账户报告支持期间、筛选、收支对比、支出构成与查看更多。
- `docs/product/acceptance-checklist.md`：在资产/多币种验收项补报告页的期间、筛选、币种与「查看更多」。
- `docs/dev/multi-currency.md`：既有原则已覆盖「余额按账户币种、收支按本位币、各自带单位」；不新增重复段落。如新增说明文案与既有原则冲突，改文案，不改原则。
- `CHANGELOG.md` 顶部 `## [Unreleased]` 的「变更」：
  - 账户报告支持时间范围切换与步进，余额、收支、趋势和最近交易统一按所选范围取数。
  - 账户报告新增分类/标签筛选、期初/期末/净变化、收支对比与支出构成。
  - 最近交易新增「查看更多」，带当前账户、时间范围与筛选进入交易明细。
- 完成后把本笔记移到 `.agents/notes/implemented/`，只补路径/类名/默认值，不改当初决策。

---

## 9. 分阶段实施

1. **只搬不改**：抽 `transaction_period.dart`、`TransactionPeriodBar`、`SectionHeaderAction`、`CategoryCompositionCard`；跑 `flutter analyze` + 全量 `flutter test`，保证交易明细与看板零行为变化。
2. **数据底座**：`accountBalanceWindowSeries` + 期间纯函数 + 测试；暂不接页面。
3. **报告页主体**：期间栏、筛选、余额卡、趋势卡、收支概览、最近交易 +「查看更多」；接 `initialTagId`。
4. **图表增强**：收支对比、支出构成、日均/最大单笔、空态与币种说明。
5. **收尾**：l10n、文档、CHANGELOG、360dp/大字号/深色/真机验证。

每阶段结束都跑 `dart format .`、`flutter analyze`、相关测试；全部完成跑全量 `flutter test`。不推送、不发版，除非用户明确授权。

---

## 10. 风险与缓解

| 风险 | 缓解 |
| --- | --- |
| 抽取分类环图/期间逻辑导致看板或交易明细回归 | 第一步只搬不改；保留默认 key 与锚点菜单 id；跑既有测试 |
| 期间语义两页漂移 | 单一 `transaction_period.dart`；两页都调用；纯函数测试覆盖边界 |
| 余额与收支口径被误解为「对不上」 | 作用域矩阵 + 余额卡脚注（转账/退款/手续费）+ 外币两行币种说明 |
| 退款/转账让净变化与结余不等 | 保持既有会计口径，不强行凑数；用脚注说明；测试固定行为 |
| 大账本首屏卡顿 | 签名缓存派生；余额一次遍历；日粒度点上限 92；列表 6 行 |
| 多币种下金额无单位歧义 | 余额组账户币种、收支组本位币；`formatUserMoney` 自带单位；不新增 `forceUnit` |
| 未来日期交易/期末余额 | 「全部」窗口取 max(今天, 最晚生效日)；非全部期间分别标「当前余额」「期末余额」 |
| 「查看更多」筛选传丢 | `initialTagId` + 参数断言测试；分类含子孙与交易明细同源 |
| 360dp/大字号布局溢出 | 360/393 × 1.0/1.5/2.0 widget 测试；`SummaryMetric` 自身 ellipsis |
| 抽取后 ARB 出现死键 | `test/l10n_keys_test.dart`；新键全部在代码/测试中引用 |

---

## 11. 已确认的决策（2026-12-01）

1. **时间范围**：沿用交易明细的 8 档，默认「本月」；不进入未来期间。
2. **筛选范围**：只做「分类 + 标签」；搜索、排序、日期分组、报销/预算状态留在交易明细页。分类筛选生效时隐藏「支出构成」卡；标签筛选不隐藏。
3. **币种口径**：余额、期初/期末、余额趋势按账户币种；收入、支出、结余、图表、分类构成按账本本位币。
4. **图表**：收支对比双柱 + 支出构成环图都做。
5. **「查看更多」**：给 `TransactionsPage` 增加 `initialTagId`；报告页的时间范围、分类、标签全部带入下一页面，不丢筛选。
6. **最近交易**：6 条。

---

## 12. 验证方式

- **行为**：默认「本月」；切档后余额（期初/期末/净变化）、趋势、收支、图表、最近交易一致刷新；`‹`/`›` 符合档位且当前窗口时 `›` 禁用。
- **筛选**：分类（含子孙）与标签生效；余额与趋势不变；「清空筛选」可用；筛选无匹配时空态正确。
- **图表**：收支对比与支出构成在有数据时出现，点按/滑动可读数；无数据时显示空态或整卡省略。
- **跳转**：最近交易最多 6 条；「查看更多」带账户/期间/分类/标签进入交易明细，明细页账户锁定且筛选预置。
- **币种**：外币账户余额按账户币种、收支按本位币，两组都带单位；单币种账本仍隐藏重复单位；页头不出现「单位：」。
- **会计口径**：退款、转账、手续费、负余额、未来日期交易符合第 4.6 节；净变化与结余可能不相等，但验收后页面不再写脚注解释。
- **布局**：360dp、393×852、大字号 2.0、浅/深色无 overflow、无异常；三种空态文案正确。
- **质量门禁**：`dart format .`、`flutter analyze`、`flutter test` 全绿；`docs/design/components.md`、`docs/design/ui-guidelines.md`、`docs/product/product.md`、`docs/product/acceptance-checklist.md`、`CHANGELOG.md` 同步。
- **范围**：未改 SQLite schema、备份格式、AI 工具、Android 原生层；未新增依赖；UI 截图/录屏随交付说明提供。

---

## 13. 验收调整（2026-12-01）

用户验收后按实际观感调整（结论以当前源码与 `docs/design/ui-guidelines.md` 为准）：

- 余额卡移除「当前余额」大数字和底部小字（转账/退款说明、筛选说明）；当前余额仍只在账户详情页展示。
- 收支概览移除底部「N 笔收支 / 日均支出 / 最大单笔」小字，只保留收入/支出/结余与各自笔数。
- 时间范围与分类/标签筛选合并到同一个 `Wrap`，空间不足自动换行；未选择时胶囊用短标签「分类」「标签」，保证常见宽度下与时间范围同一行。修复 `AnchoredMenuChoice` 作为 ListView 直接子项被拉满导致锚点菜单偏右、「全部时间」胶囊占满整行的问题。
- 余额卡与收支概览卡合并为顶部一张 3×2 汇总卡（第一行期初/期末/净变化，第二行收入/支出/结余，两行之间有细分隔线），移除各自标题行；不重复显示当前余额与底部小字。
- 「查看更多」通过 `SectionHeaderAction.trailingOffsetY: -1` 与箭头光学对齐；首页数字保持默认 0。

