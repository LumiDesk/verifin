// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Veri Fin';

  @override
  String get statRangeLabel => '统计区间';

  @override
  String get backupInvalidFile => '备份文件无效或已损坏';

  @override
  String get fileEmptyError => '文件为空';

  @override
  String get dbErrorTitle => '无法打开数据';

  @override
  String get dbErrorBody => '你的账目数据很可能仍完好保存在本机，请不要清除应用数据或卸载应用。';

  @override
  String get dbErrorHint => '如果你刚刚降级了应用版本，请重新安装最新版本后再打开。若问题持续，可截图此页面反馈。';

  @override
  String get dbErrorDetail => '错误详情';

  @override
  String get startupPreparingTitle => '正在准备账本';

  @override
  String get startupPreparingBody => '首次载入数据可能需要一点时间，请稍候。';

  @override
  String get startupStagePreferences => '读取本机设置';

  @override
  String get startupStageDatabase => '打开账本数据库';

  @override
  String get startupStageController => '载入账本数据';

  @override
  String get startupStageRecurring => '补记周期账目';

  @override
  String get startupStageWarmUp => '准备界面资源';

  @override
  String get startupStageReady => '即将进入';

  @override
  String startupElapsed(int seconds) {
    return '已等待 $seconds 秒';
  }

  @override
  String get startupSlowTitle => '启动比平时慢';

  @override
  String startupSlowBody(String stage) {
    return '仍在进行：$stage。你的账目数据不会被改动；可以继续等待，或重试一次。';
  }

  @override
  String get startupFailedTitle => '启动没有完成';

  @override
  String startupFailedBody(String stage) {
    return '在「$stage」阶段没有完成。账目数据仍保存在本机，请不要清除应用数据或卸载应用。';
  }

  @override
  String get startupRetry => '重试';

  @override
  String get startupCopyDiagnostics => '复制诊断信息';

  @override
  String get startupDiagnosticsCopied => '已复制';

  @override
  String get tabHome => '首页';

  @override
  String get tabAssets => '资产';

  @override
  String get tabReports => '看板';

  @override
  String get reportTabDaily => '日常';

  @override
  String get reportTabMonthly => '月统计';

  @override
  String get reportTabYearly => '年统计';

  @override
  String get tabProfile => '我的';

  @override
  String get navigationStyleLabel => '导航栏样式';

  @override
  String get navigationStylePickerHint => '四个入口在所有样式下保持不变';

  @override
  String get navigationStyleInUse => '使用中';

  @override
  String get navigationStyleDockedName => '停靠底栏';

  @override
  String get navigationStyleDockedDesc => '整宽贴底的不透明底栏，切换时图标扫过';

  @override
  String get navigationStyleLiquidGlassName => '液态玻璃';

  @override
  String get navigationStyleLiquidGlassDesc => '浮动胶囊，真实采样背景并折射，内容从玻璃下滚过';

  @override
  String get quickEntry => '快速记账';

  @override
  String get pressBackAgainToExit => '再次返回退出程序';

  @override
  String get settingsLanguage => '语言';

  @override
  String get languagePickerTitle => '选择语言';

  @override
  String get localeFollowSystem => '跟随系统';

  @override
  String get commonCancel => '取消';

  @override
  String get commonConfirm => '确认';

  @override
  String get commonEdit => '编辑';

  @override
  String get commonDelete => '删除';

  @override
  String get commonExpand => '展开';

  @override
  String get commonCollapse => '收起';

  @override
  String get commonBack => '返回';

  @override
  String get commonProcessing => '正在处理…';

  @override
  String get badgeRefunded => '已到账';

  @override
  String get badgeReimbursable => '待报销';

  @override
  String get reimbursementFilterName => '报销';

  @override
  String get reimbursementFilterTitle => '报销状态';

  @override
  String get reimbursementStatusAll => '全部';

  @override
  String get reimbursementNotReimbursable => '无需报销';

  @override
  String get reimbursementReimbursed => '已到账';

  @override
  String get excludedFromBudget => '不计入预算';

  @override
  String get excludedFromBudgetHint => '标记本身不改变金额：这笔仍计入账户余额与收支统计，只是不占用预算。';

  @override
  String get budgetScopeFilterName => '预算';

  @override
  String get budgetScopeFilterTitle => '预算计入';

  @override
  String get budgetScopeAll => '全部';

  @override
  String get budgetScopeIncluded => '计入预算';

  @override
  String get calendarTitle => '日历';

  @override
  String get calendarPrevMonth => '上个月';

  @override
  String get calendarNextMonth => '下个月';

  @override
  String get calendarPrevYear => '上一年';

  @override
  String get calendarNextYear => '下一年';

  @override
  String get periodPickMonthTitle => '选择月份';

  @override
  String get periodPickYearTitle => '选择年份';

  @override
  String get weekdayMon => '一';

  @override
  String get weekdayTue => '二';

  @override
  String get weekdayWed => '三';

  @override
  String get weekdayThu => '四';

  @override
  String get weekdayFri => '五';

  @override
  String get weekdaySat => '六';

  @override
  String get weekdaySun => '日';

  @override
  String get entryAddTags => '添加标签';

  @override
  String get iconGroupGeneric => '通用图标';

  @override
  String get accountIconPickerTitle => '选择账户图标';

  @override
  String get accountIconSearchHint => '搜索图标、银行或支付平台';

  @override
  String get accountIconSearchEmpty => '没有找到图标';

  @override
  String get accountIconSearchEmptyDesc => '试试银行全称、简称或英文缩写。';

  @override
  String get accountHandleTitle => '处理此账户？';

  @override
  String accountHandleMessage(String name, int count) {
    return '账户「$name」已有 $count 笔相关交易。你可以隐藏账户，或删除账户并同步删除这些交易记录。';
  }

  @override
  String get accountHide => '隐藏账户';

  @override
  String get accountDeleteWithEntries => '删除账户和交易';

  @override
  String get accountDeleteTitle => '删除此账户？';

  @override
  String accountDeleteMessage(String name) {
    return '账户「$name」删除后无法恢复。';
  }

  @override
  String accountRecurringRulesDisabled(int count) {
    return '已停用 $count 条引用该账户的周期记账并清空其账户，请前往复查';
  }

  @override
  String get tagCreateTitle => '新建标签';

  @override
  String get tagNameLabel => '标签名称';

  @override
  String get entryTypeExpense => '支出';

  @override
  String get entryTypeIncome => '收入';

  @override
  String get entryTypeTransfer => '转账';

  @override
  String get entryTypeRefund => '退款';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get accountTypeOnlinePayment => '网络支付';

  @override
  String get accountTypeCreditAccount => '信用账户';

  @override
  String get accountTypeCreditCard => '信用卡';

  @override
  String get accountTypeDebitCard => '储蓄卡';

  @override
  String get accountTypeInvestment => '投资账户';

  @override
  String get accountTypeCash => '现金';

  @override
  String get accountTypeBasicHint => '基础余额账户';

  @override
  String get accountTypeCardHint => '支持卡号与后四位';

  @override
  String get accountTypeCreditHint => '支持额度、账单日与还款';

  @override
  String get accountTypeCardCreditHint => '支持卡号、额度、账单日与还款';

  @override
  String get assetViewGroup => '分类视图';

  @override
  String get assetViewType => '类型视图';

  @override
  String get assetViewToggleToType => '切换为类型视图';

  @override
  String get assetViewToggleToGroup => '切换为分类视图';

  @override
  String get recurringDaily => '每天';

  @override
  String get recurringWeekly => '每周';

  @override
  String get recurringMonthly => '每月';

  @override
  String get recurringYearly => '每年';

  @override
  String get genderUnset => '不设置';

  @override
  String get genderMale => '男';

  @override
  String get genderFemale => '女';

  @override
  String get panelTrendLabel => '支出走势';

  @override
  String get panelTrendDesc => '可自定义展示的数据与走势曲线';

  @override
  String get trendCustomizeTitle => '自定义走势卡片';

  @override
  String get trendCustomizeEntry => '自定义';

  @override
  String get trendCustomizeDisplayData => '展示数据';

  @override
  String get trendCustomizeChart => '曲线';

  @override
  String get trendCustomizeTitleField => '卡片标题';

  @override
  String get trendCustomizeTitleHint => '留空则显示「概览」';

  @override
  String get trendDefaultTitle => '概览';

  @override
  String get trendSlotBig => '大数字';

  @override
  String get trendSlotPill => '结余位';

  @override
  String get trendSlotCard1 => '小卡片 1';

  @override
  String get trendSlotCard2 => '小卡片 2';

  @override
  String get trendSlotCard3 => '小卡片 3';

  @override
  String get trendSlotChart => '曲线数据';

  @override
  String get trendResetTitle => '恢复默认走势卡片？';

  @override
  String get trendResetMessage => '会把卡片标题与各处展示的数据恢复为默认。';

  @override
  String get trendResetConfirm => '恢复默认';

  @override
  String get pickMetricTitle => '选择展示数据';

  @override
  String get pickChartSeriesTitle => '选择曲线数据';

  @override
  String get metricSeriesNet => '结余';

  @override
  String get metricGroupMonth => '本月';

  @override
  String get metricGroupToday => '今日';

  @override
  String get metricGroupWeek => '本周';

  @override
  String get metricGroupYear => '本年';

  @override
  String get metricGroupTotal => '总额';

  @override
  String get metricGroupAssets => '资产';

  @override
  String get metricGroupReimburse => '报销';

  @override
  String get metricMonthExpense => '本月支出';

  @override
  String get metricMonthIncome => '本月收入';

  @override
  String get metricMonthNet => '本月结余';

  @override
  String get metricIncome => '收入';

  @override
  String get metricExpense => '支出';

  @override
  String get metricNet => '结余';

  @override
  String get metricDailyAvgExpense => '日均消费';

  @override
  String get metricDailyAvgIncome => '日均收入';

  @override
  String get metricTodayExpense => '今日支出';

  @override
  String get metricTodayIncome => '今日收入';

  @override
  String get metricTodayNet => '今日结余';

  @override
  String get metricWeekExpense => '本周支出';

  @override
  String get metricWeekIncome => '本周收入';

  @override
  String get metricWeekNet => '本周结余';

  @override
  String get metricYearExpense => '本年支出';

  @override
  String get metricYearIncome => '本年收入';

  @override
  String get metricTotalExpense => '总支出';

  @override
  String get metricTotalIncome => '总收入';

  @override
  String get metricTotalNet => '总结余';

  @override
  String get metricTotalAssets => '总资产';

  @override
  String get metricTotalLiabilities => '负债';

  @override
  String get metricNetAssets => '净资产';

  @override
  String get metricReimbursablePending => '待报销';

  @override
  String get metricReimbursed => '已到账';

  @override
  String get panelRecentLabel => '最近交易';

  @override
  String get panelRecentDesc => '展示最近 5 条交易记录';

  @override
  String get panelBudgetLabel => '月度预算';

  @override
  String get panelBudgetDesc => '本月预算进度与分类超支提醒';

  @override
  String get panelCalendarDesc => '按日历查看每天的收支情况';

  @override
  String get panelSummaryLabel => '本月收支';

  @override
  String get panelSummaryDesc => '本月收入、支出与结余合计';

  @override
  String get panelRecentDailyLabel => '近7日统计';

  @override
  String get panelRecentDailyDesc => '近 7 日或本周的收支柱状图与日均';

  @override
  String get panelThisWeekLabel => '本周统计';

  @override
  String get recentTotalExpense => '总支出';

  @override
  String get recentDailyAvgExpense => '日均支出';

  @override
  String get recentTotalIncome => '总收入';

  @override
  String get recentDailyAvgIncome => '日均收入';

  @override
  String recentStatLine(String label, String amount) {
    return '$label：$amount';
  }

  @override
  String get panelAssetSummaryLabel => '资产汇总';

  @override
  String get panelAssetSummaryDesc => '按账户占比查看正资产或负资产';

  @override
  String get panelCategoryStatsLabel => '分类统计';

  @override
  String get panelCategoryStatsDesc => '按顶级分类查看支出占比，可切换前5或全部';

  @override
  String get categoryStatsModeLabel => '分类显示范围';

  @override
  String get categoryStatsModeTop5 => '前5';

  @override
  String get categoryStatsModeAll => '全部';

  @override
  String get panelRankingLabel => '分类 · 标签排行';

  @override
  String get panelRankingDesc => '按顶级分类 / 子分类 / 标签排行，点行可下钻';

  @override
  String get panelYearSummaryLabel => '本年收支';

  @override
  String get panelYearSummaryPeriodLabel => '年收支';

  @override
  String get panelYearSummaryDesc => '本年收入、支出与结余合计';

  @override
  String get metricYearNet => '本年结余';

  @override
  String get panelYearTrendLabel => '收支统计';

  @override
  String get panelYearTrendDesc => '本年每月收入与支出双柱对比';

  @override
  String get panelYearHeatmapLabel => '收支热力';

  @override
  String get panelYearHeatmapDesc => '按天查看全年支出 / 收入的深浅';

  @override
  String get assetPositive => '正资产';

  @override
  String get assetNegative => '负资产';

  @override
  String get assetSummaryAmount => '资产金额';

  @override
  String get assetSummaryShare => '资产占比';

  @override
  String assetSummaryShowAll(int count) {
    return '展开全部（$count）';
  }

  @override
  String get assetSummaryCollapse => '收起';

  @override
  String incomeAmountLabel(String amount) {
    return '收入 $amount';
  }

  @override
  String get panelBudgetExecutionLabel => '预算执行';

  @override
  String get panelBudgetExecutionDesc => '本月预算、支出与分类预算执行情况';

  @override
  String get panelDailyTrendLabel => '日趋势';

  @override
  String get panelDailyTrendDesc => '近 7 天每日支出趋势';

  @override
  String panelCountLabel(int count, String page) {
    return '$count个$page面板';
  }

  @override
  String panelPageTitle(String page) {
    return '$page面板';
  }

  @override
  String get panelSortHint => '拖动手柄调整顺序';

  @override
  String get panelToggleHint => '开关与排序';

  @override
  String get panelSortDone => '完成排序';

  @override
  String get panelSortStart => '排序面板';

  @override
  String panelResetTitle(String page) {
    return '恢复默认$page面板？';
  }

  @override
  String get panelResetMessage => '将恢复默认顺序并开启全部面板。';

  @override
  String get panelResetConfirm => '恢复默认';

  @override
  String panelKeepOneMessage(String page) {
    return '至少保留一个开启的$page面板';
  }

  @override
  String get iconLabelCategory => '分类';

  @override
  String get iconLabelDining => '餐饮';

  @override
  String get iconLabelTransport => '交通';

  @override
  String get iconLabelShopping => '购物';

  @override
  String get iconLabelHousing => '居住';

  @override
  String get iconLabelEntertainment => '娱乐';

  @override
  String get iconLabelMedical => '医疗';

  @override
  String get iconLabelSalary => '收入';

  @override
  String get iconLabelInterest => '利息';

  @override
  String get iconLabelBonus => '奖励';

  @override
  String get iconLabelWork => '工作';

  @override
  String get iconLabelTransferOut => '转出';

  @override
  String get iconLabelTransferIn => '转入';

  @override
  String get iconLabelRepayment => '还款';

  @override
  String get iconLabelAdjust => '调整';

  @override
  String get iconLabelCredit => '信用';

  @override
  String get iconLabelBank => '银行';

  @override
  String get iconLabelCash => '现金';

  @override
  String get iconLabelInvestment => '投资';

  @override
  String get iconLabelSavings => '储蓄';

  @override
  String get iconLabelCard => '卡片';

  @override
  String get iconLabelWallet => '钱包';

  @override
  String get iconGroupCredit => '信用账户';

  @override
  String get iconGroupPayment => '支付平台';

  @override
  String get iconGroupInvestment => '投资理财';

  @override
  String get iconGroupCard => '卡组织';

  @override
  String get iconGroupDigital => '跨境与数字账户';

  @override
  String get iconGroupBank => '银行';

  @override
  String get balanceAdjustNote => '余额调整';

  @override
  String get commonNone => '暂无';

  @override
  String get commonDone => '完成';

  @override
  String get homeNoEntriesTitle => '还没有交易';

  @override
  String get homeNoEntriesDesc => '点击右下角加号开始第一笔记账。';

  @override
  String dateMonthDay(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat('M月d日', localeName);
    final String dateString = dateDateFormat.format(date);

    return '$dateString';
  }

  @override
  String dateYearMonthDay(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat(
      'yyyy年M月d日',
      localeName,
    );
    final String dateString = dateDateFormat.format(date);

    return '$dateString';
  }

  @override
  String monthBudgetTitle(DateTime month) {
    final intl.DateFormat monthDateFormat = intl.DateFormat('M月', localeName);
    final String monthString = monthDateFormat.format(month);

    return '$monthString预算';
  }

  @override
  String get budgetRemaining => '剩余';

  @override
  String get budgetDailyRemaining => '剩余日均';

  @override
  String budgetTotalLabel(String amount) {
    return '预算 $amount';
  }

  @override
  String get incomeExpenseTitle => '收支统计';

  @override
  String get homeNoStatsTitle => '暂无统计';

  @override
  String get homeNoStatsDesc => '当前月份没有对应记录。';

  @override
  String get statTypeTitle => '统计类型';

  @override
  String get statPeriodWeek => '周';

  @override
  String get statPeriodMonth => '月';

  @override
  String get statPeriodQuarter => '季';

  @override
  String get statPeriodYear => '年';

  @override
  String statQuarterRange(int year, int quarter) {
    return '$year年第$quarter季度';
  }

  @override
  String budgetCatOver(String category, String amount) {
    return '$category超出 $amount';
  }

  @override
  String budgetCatUsed(String category, String percent) {
    return '$category已用 $percent%';
  }

  @override
  String entriesCount(int count) {
    return '$count笔';
  }

  @override
  String get categoryAll => '全部分类';

  @override
  String get tagPickerTitle => '选择标签';

  @override
  String get coverBlueCity => '蓝色城市';

  @override
  String get coverAurora => '极光夜色';

  @override
  String get coverFinanceOffice => '金融办公';

  @override
  String get coverDeepBlue => '深蓝渐层';

  @override
  String get assetsUngrouped => '未分组';

  @override
  String get netAssets => '净资产';

  @override
  String get assetsActions => '资产操作';

  @override
  String assetsAmount(String amount) {
    return '总资产 $amount';
  }

  @override
  String liabilitiesAmount(String amount) {
    return '负债 $amount';
  }

  @override
  String netAssetsAmount(String amount) {
    return '净资产 $amount';
  }

  @override
  String monthNumber(int month) {
    return '$month月';
  }

  @override
  String get assetsEmptyTitle => '还没有资产账户';

  @override
  String get assetsEmptyDesc => '请先点击右上角添加资产，之后可以在这里按类型或分组查看资产。';

  @override
  String get assetsEmptyAddAction => '添加第一个账户';

  @override
  String hiddenAccountsCount(int count) {
    return '$count个隐藏账户';
  }

  @override
  String get assetsCoverTitle => '资产卡片背景';

  @override
  String get assetDisplaySettingsTitle => '资产显示设置';

  @override
  String get assetViewModeLabel => '账户分区方式';

  @override
  String get assetOrderHint => '拖动分区手柄或长按账户调整顺序';

  @override
  String get coverUseOnline => '使用线上图片';

  @override
  String get coverEnterUrl => '输入图片链接';

  @override
  String get coverPickLocal => '选择本地图片';

  @override
  String get coverClear => '清除背景图片';

  @override
  String get coverCustomTitle => '自定义图片';

  @override
  String get coverUrlLabel => '图片链接';

  @override
  String get coverCropTitle => '裁剪资产背景';

  @override
  String get coverGenerating => '正在生成背景图…';

  @override
  String get accountAdd => '添加账户';

  @override
  String get groupManage => '管理分组';

  @override
  String get sortLabel => '排序';

  @override
  String get hiddenAccountsTitle => '隐藏账户';

  @override
  String get hiddenAccountsEmptyTitle => '暂无隐藏账户';

  @override
  String get hiddenAccountsEmptyDesc => '隐藏账户会在这里集中展示。';

  @override
  String get accountGroupsTitle => '账户分组';

  @override
  String get groupAdd => '新增分组';

  @override
  String get groupsEmptyTitle => '还没有账户分组';

  @override
  String get groupsEmptyDesc => '点击右上角加号创建分组，用来整理不同账户。';

  @override
  String accountsCount(int count) {
    return '$count个账户';
  }

  @override
  String get commonRename => '重命名';

  @override
  String get commonIcon => '图标';

  @override
  String get groupRenameTitle => '重命名分组';

  @override
  String get groupNameLabel => '分组名称';

  @override
  String get groupDeleteTitle => '删除分组';

  @override
  String groupDeleteMessage(String name) {
    return '确定删除“$name”分组吗？';
  }

  @override
  String groupDeleteInUseMessage(String name, int count) {
    return '删除“$name”分组后，其中 $count 个账户将移到“未分组”。账户和交易不会被删除。';
  }

  @override
  String get accountIconLabel => '账户图标';

  @override
  String get accountTypeLabel => '账户类型';

  @override
  String get accountNameLabel => '账户名称';

  @override
  String get accountNameRequired => '账户名称必填';

  @override
  String get cardLast4Label => '卡号后四位';

  @override
  String get cardLast4Invalid => '请输入 1-4 位数字';

  @override
  String get cardLabel => '卡号';

  @override
  String get cardNumberLabel => '完整卡号（选填）';

  @override
  String get cardNumberTitle => '完整卡号';

  @override
  String get cardLast4Follow => '跟随卡号';

  @override
  String get copiedToClipboard => '已复制到剪贴板';

  @override
  String get accountSectionBasic => '基本信息';

  @override
  String get accountSectionCard => '卡片信息';

  @override
  String get accountSectionCredit => '信用';

  @override
  String get accountSectionDisplay => '展示与记账';

  @override
  String get accountSectionDanger => '危险操作';

  @override
  String get accountBalanceLabel => '账户余额';

  @override
  String get accountNoteLabel => '账户备注';

  @override
  String get accountGroupLabel => '账户分组';

  @override
  String get accountTypePickerTitle => '选择账户类型';

  @override
  String get accountGroupPickerTitle => '选择账户分组';

  @override
  String get balanceAdjustTooltip => '调整余额';

  @override
  String get currentBalance => '当前余额';

  @override
  String get balanceTrend => '余额趋势';

  @override
  String get dayShort => '日';

  @override
  String get monthShort => '月';

  @override
  String balanceAmount(String amount) {
    return '余额 $amount';
  }

  @override
  String get viewReport => '查看报告';

  @override
  String get addEntryTooltip => '记一笔';

  @override
  String get noEntriesTitle => '暂无交易';

  @override
  String get accountNoEntriesDesc => '该账户还没有交易记录。';

  @override
  String accountEntriesTitle(String name) {
    return '$name交易';
  }

  @override
  String get allEntries => '所有交易';

  @override
  String get includeInAssets => '计入资产';

  @override
  String get commonType => '类型';

  @override
  String get commonName => '名称';

  @override
  String get notSet => '未设置';

  @override
  String get clearOption => '不设置';

  @override
  String get statementDay => '账单日';

  @override
  String get dueDay => '还款日';

  @override
  String get creditLimitLabel => '信用额度';

  @override
  String get creditLimitEditTitle => '设置信用额度';

  @override
  String get creditUsedLabel => '已用';

  @override
  String get creditAvailableLabel => '可用额度';

  @override
  String get currentBillLabel => '本期账单';

  @override
  String get creditRepayTitle => '还款';

  @override
  String get creditRepayAction => '还款';

  @override
  String get creditRepayAmountLabel => '还款金额';

  @override
  String get creditRepayFromAccount => '扣款账户';

  @override
  String get creditRepayNoAccountLabel => '无账户（代还）';

  @override
  String get creditRepayNoAccountHint => '他人代还，不从你的账户扣款';

  @override
  String get creditRepayDefaultNote => '还款';

  @override
  String get creditRepaySuccess => '已记录还款';

  @override
  String monthlyDayLabel(int day) {
    return '每月 $day 日';
  }

  @override
  String get commonCurrency => '货币';

  @override
  String get commonNote => '备注';

  @override
  String get commonNoneShort => '无';

  @override
  String get commonGroup => '分组';

  @override
  String get accountDelete => '删除账户';

  @override
  String get deletableLabel => '可删除';

  @override
  String get hasEntriesLabel => '已有交易';

  @override
  String get balanceEditConfirmTitle => '是否确认修改余额？';

  @override
  String get balanceEditNegativeHint => '负余额表示欠款，信用卡、贷款这类负债账户通常为负。';

  @override
  String balanceEditConfirmMessage(String name, String amount) {
    return '将把「$name」的余额调整为 $amount。';
  }

  @override
  String get balanceEditRecord => '计入收支';

  @override
  String get balanceEditRecordDesc => '生成一笔余额调整交易；不勾选则直接修改账户初始余额，不影响收支统计。';

  @override
  String get accountNameEditTitle => '编辑账户名称';

  @override
  String get pickDueDay => '选择还款日';

  @override
  String get pickStatementDay => '选择账单日';

  @override
  String get accountNoteEditTitle => '编辑账户备注';

  @override
  String get accountReportTitle => '账户报告';

  @override
  String get accountReportOpeningBalance => '期初余额';

  @override
  String get accountReportClosingBalance => '期末余额';

  @override
  String get accountReportNetChange => '净变化';

  @override
  String get accountReportNoEntriesInPeriod => '该时间段没有交易';

  @override
  String get accountReportNoMatchDesc => '换一个分类或标签再试。';

  @override
  String get accountReportFlowChartTitle => '收支对比';

  @override
  String get accountReportCategoryTitle => '支出构成';

  @override
  String get viewMore => '查看更多';

  @override
  String get thisMonth => '本月';

  @override
  String get dueToday => '就是今天';

  @override
  String dueInDays(int days) {
    return '还有 $days 天';
  }

  @override
  String monthlyRepayLine(int day) {
    return '每月 $day 日还款';
  }

  @override
  String get attachTakePhoto => '拍照';

  @override
  String get attachFromGallery => '从相册选择';

  @override
  String get attachFromGalleryHint => '可一次选择多张';

  @override
  String get attachAdding => '正在添加图片…';

  @override
  String attachAddingProgress(int done, int total) {
    return '正在添加图片 $done/$total';
  }

  @override
  String attachBatchPartial(int added, int failed) {
    return '已添加 $added 张，$failed 张无法读取';
  }

  @override
  String get attachBatchAllFailed => '所选图片无法读取，请换一批试试';

  @override
  String get attachPickFailed => '添加图片失败，请重试';

  @override
  String get attachTitle => '图片附件';

  @override
  String attachCount(int count) {
    return '$count 张';
  }

  @override
  String get attachUnsupported => '当前平台不支持添加图片附件';

  @override
  String get attachDeleteTooltip => '删除这张';

  @override
  String get entryDetailSubtitle => '记账详情';

  @override
  String get entryMoreInfo => '更多信息';

  @override
  String get entrySaveReasonAmount => '请先输入金额';

  @override
  String get entrySaveReasonAccount => '请先添加账户，或选择「无账户」';

  @override
  String get entrySaveReasonTransferAccount => '请选择转入账户（不能与转出账户相同）';

  @override
  String get entrySaveReasonTransferAmount => '请填写转出和转入金额';

  @override
  String get refundSaveReasonOverCap => '退款金额不能超过剩余可退';

  @override
  String entryTagCount(int count) {
    return '标签 $count';
  }

  @override
  String entryAttachmentCount(int count) {
    return '附件 $count';
  }

  @override
  String entryCategoryBranchTitle(String category) {
    return '选择$category分类';
  }

  @override
  String get commonCategory => '分类';

  @override
  String get allLabel => '全部';

  @override
  String get transferOutAccount => '转出账户';

  @override
  String get transferInAccount => '转入账户';

  @override
  String get pleaseSelect => '请选择';

  @override
  String get feeLabel => '手续费';

  @override
  String get feeNoneTapToFill => '无（点击填写）';

  @override
  String get accountLabel => '账户';

  @override
  String get noAccountLabel => '无账户';

  @override
  String get noAccountHint => '只记一笔金额，不计入任何账户余额';

  @override
  String get noUsableAccountTitle => '没有可用账户';

  @override
  String get noUsableAccountDesc => '添加一个账户后即可记账；已有账户被隐藏时也可到资产页取消隐藏。';

  @override
  String get noteHint => '点击添加备注';

  @override
  String get commonSave => '保存';

  @override
  String get unsavedChangesTitle => '保存修改？';

  @override
  String get unsavedChangesMessage => '此页面有尚未保存的修改。';

  @override
  String get discardChanges => '不保存';

  @override
  String get autoSaveFailedMessage => '最近的修改还没有保存成功。可以重试，或放弃这些修改后离开。';

  @override
  String get autoSaveRetry => '重试';

  @override
  String get autoSaveDiscardAndLeave => '放弃修改并离开';

  @override
  String get amountEditTitle => '修改金额';

  @override
  String get transferFeeTitle => '转账手续费';

  @override
  String get pickTransferOutAccount => '选择转出账户';

  @override
  String get pickAccountTitle => '选择账户';

  @override
  String get pickTransferInAccount => '选择转入账户';

  @override
  String get timeAll => '全部时间';

  @override
  String get timeYear => '本年';

  @override
  String get timeQuarter => '本季';

  @override
  String get timeWeek => '本周';

  @override
  String get timeLast12Months => '近12个月';

  @override
  String get timeLast30Days => '近30天';

  @override
  String get timeLast6Weeks => '近6周';

  @override
  String get sortDateDesc => '日期降序';

  @override
  String get sortDateAsc => '日期升序';

  @override
  String get sortAmountDesc => '金额降序';

  @override
  String get sortAmountAsc => '金额升序';

  @override
  String get sortGroupingByDate => '按日期分组';

  @override
  String get sortGroupingNone => '不分组';

  @override
  String get sortAndGroupingTitle => '排序与分组';

  @override
  String selectedCount(int count) {
    return '已选 $count 项';
  }

  @override
  String get dayEntriesTitle => '当日交易';

  @override
  String get entriesListTitle => '交易明细';

  @override
  String get exitMultiSelect => '退出多选';

  @override
  String get multiSelect => '多选';

  @override
  String entriesCountFull(int count) {
    return '$count 笔交易';
  }

  @override
  String get netLabel => '结余';

  @override
  String get noMatchTitle => '没有匹配交易';

  @override
  String get noMatchDesc => '换一个关键词、账户或分类再试。';

  @override
  String get emptyEntriesDesc => '保存交易后会在这里按日期展示。';

  @override
  String get filterTimeTitle => '筛选时间';

  @override
  String get filterAccountTitle => '筛选账户';

  @override
  String get allAccounts => '全部账户';

  @override
  String get filterCategoryTitle => '筛选分类';

  @override
  String get filterTagTitle => '筛选标签';

  @override
  String get allTags => '全部标签';

  @override
  String get noTagFilter => '无标签';

  @override
  String get hasTagFilter => '有标签';

  @override
  String get tagFilterQuickSection => '快捷筛选';

  @override
  String get tagFilterTagSection => '标签';

  @override
  String get unknownTag => '未知标签';

  @override
  String get tagLabel => '标签';

  @override
  String deleteEntriesTitle(int count) {
    return '删除 $count 笔交易？';
  }

  @override
  String get deleteEntriesMessage => '删除后无法恢复，相关图片附件也会一并移除。';

  @override
  String get changeCategoryTitle => '改分类（仅改同类型交易）';

  @override
  String changedCategoryCount(int count) {
    return '已修改 $count 笔交易的分类';
  }

  @override
  String get changeAccountTitle => '改账户';

  @override
  String changedAccountCount(int count) {
    return '已修改 $count 笔交易的账户';
  }

  @override
  String get batchAccountChangeUnsafe =>
      '批量改账户只支持原账户币种相同且已有实际账户金额的交易；跨币种、无账户或转入冲突请逐笔编辑。';

  @override
  String yearLabel(int year) {
    return '$year年';
  }

  @override
  String quarterLabel(int quarter) {
    return '季度$quarter';
  }

  @override
  String weekNumber(int week) {
    return '$week周';
  }

  @override
  String yearWeek(int year, int week) {
    return '$year年$week周';
  }

  @override
  String get prevRange => '上一段';

  @override
  String get nextRange => '下一段';

  @override
  String get searchHint => '搜索备注、分类、账户或金额';

  @override
  String get clearFilters => '清空筛选';

  @override
  String get prevDay => '前一天';

  @override
  String get nextDay => '后一天';

  @override
  String get entryMissing => '交易不存在';

  @override
  String get deleteEntryTooltip => '删除交易';

  @override
  String get amountLabel => '金额';

  @override
  String get dateLabel => '日期';

  @override
  String get timeLabel => '时间';

  @override
  String get markReimbursable => '标记待报销';

  @override
  String get reimbursableHint => '标记本身不产生资金变动；收到退款后净额才会相应减少。';

  @override
  String get refundRecordsTitle => '退款';

  @override
  String get refundAdd => '添加退款';

  @override
  String get refundEditTitle => '编辑退款';

  @override
  String get refundStatusSettled => '已到账';

  @override
  String get refundStatusPending => '待到账';

  @override
  String get refundToAccountLabel => '到账账户';

  @override
  String get refundArrivalDateLabel => '到账日期';

  @override
  String get refundInitiatedDateLabel => '发起日期';

  @override
  String get refundAmountShort => '退款金额';

  @override
  String get refundIsSettledLabel => '已到账（钱已退回账户）';

  @override
  String get refundMarkSettled => '标记已到账';

  @override
  String get refundEmpty => '暂无退款，点下方添加';

  @override
  String get refundDeleteConfirm => '确定删除这笔退款吗？删除后原支出净额会恢复。';

  @override
  String refundRemainingLabel(String amount) {
    return '剩余可退 $amount';
  }

  @override
  String refundNetLabel(String amount) {
    return '净支出 $amount';
  }

  @override
  String refundPendingTotal(String amount) {
    return '待到账 $amount';
  }

  @override
  String get pendingRefundsTitle => '待到账退款';

  @override
  String get pendingRefundsSubtitle => '已登记、还没到账的退款';

  @override
  String get pendingRefundsEmpty => '没有待到账的退款';

  @override
  String pendingRefundsCount(int count) {
    return '$count 笔在路上';
  }

  @override
  String get pickTypeTitle => '选择类型';

  @override
  String get noteEditTitle => '编辑备注';

  @override
  String noAccountTransferCurrencyChangeTitle(String from, String to) {
    return '转入币种由 $from 改为 $to';
  }

  @override
  String noAccountTransferNoRateTitle(String from, String to) {
    return '缺少 $from → $to 汇率';
  }

  @override
  String noAccountTransferConvert(String amount) {
    return '按汇率换算为 $amount';
  }

  @override
  String noAccountTransferReinterpret(String currency) {
    return '保留原金额数字，按 $currency 重新解释';
  }

  @override
  String get deleteEntryTitle => '删除此交易？';

  @override
  String get deleteEntryMessage => '删除后无法恢复，本地保存的这笔记录会被移除。';

  @override
  String get todayLabel => '今天';

  @override
  String get yesterdayLabel => '昨天';

  @override
  String get selectAll => '全选';

  @override
  String get changeCategoryShort => '改分类';

  @override
  String get changeAccountShort => '改账户';

  @override
  String get budgetSettingsTitle => '预算设置';

  @override
  String yearMonth(DateTime month) {
    final intl.DateFormat monthDateFormat = intl.DateFormat('y年M月', localeName);
    final String monthString = monthDateFormat.format(month);

    return '$monthString';
  }

  @override
  String yearNumber(DateTime year) {
    final intl.DateFormat yearDateFormat = intl.DateFormat('y年', localeName);
    final String yearString = yearDateFormat.format(year);

    return '$yearString';
  }

  @override
  String get budgetUsed => '已用';

  @override
  String get budgetOverspentThisMonth => '本月已超支';

  @override
  String get budgetAvailableThisMonth => '本月可用预算';

  @override
  String get budgetMonthExpense => '本月支出';

  @override
  String get budgetOverspentThisPeriod => '本期已超支';

  @override
  String get budgetAvailableThisPeriod => '本期可用预算';

  @override
  String get budgetPeriodExpense => '本期支出';

  @override
  String get budgetCycleStartDayTitle => '预算周期起始日';

  @override
  String budgetCycleStartDayOption(int day) {
    return '每月 $day 日';
  }

  @override
  String get budgetCycleNaturalMonth => '每月 1 日（自然月）';

  @override
  String budgetCycleRange(DateTime start, DateTime end) {
    final intl.DateFormat startDateFormat = intl.DateFormat.MMMd(localeName);
    final String startString = startDateFormat.format(start);
    final intl.DateFormat endDateFormat = intl.DateFormat.MMMd(localeName);
    final String endString = endDateFormat.format(end);

    return '$startString 至 $endString';
  }

  @override
  String get periodExpenseCategories => '本期支出分类';

  @override
  String get periodEnded => '本期已结束';

  @override
  String periodTotalDays(int days) {
    return '本期共 $days 天';
  }

  @override
  String get lastPeriodExpense => '上期支出';

  @override
  String budgetUsageLinePeriod(String percent, String delta) {
    return '预算使用率 $percent%，较上期 $delta';
  }

  @override
  String get deltaFlatVsLastPeriod => '与上期持平';

  @override
  String deltaMoreVsLastPeriod(String amount) {
    return '比上期多 $amount';
  }

  @override
  String deltaLessVsLastPeriod(String amount) {
    return '比上期少 $amount';
  }

  @override
  String get budgetOverAmountLabel => '超出预算';

  @override
  String get budgetRemainingQuota => '剩余额度';

  @override
  String get budgetAmountLabel => '预算金额';

  @override
  String get categoryBudgetTitle => '分类预算';

  @override
  String get monthExpenseCategories => '本月支出分类';

  @override
  String get noExpenseCategories => '还没有支出分类';

  @override
  String get setMonthBudgetTitle => '设置本月预算';

  @override
  String get dailyBudgetTitle => '按日预算';

  @override
  String get dailyBudgetNotSet => '未设置每日上限，点击设置';

  @override
  String dailyBudgetLimitLabel(String amount) {
    return '每日上限 $amount';
  }

  @override
  String get dailyBudgetTodaySpent => '今日已花';

  @override
  String get dailyBudgetTodayLeft => '今日剩余';

  @override
  String get dailyBudgetTodayOver => '今日超支';

  @override
  String get setDailyBudgetTitle => '设置每日预算';

  @override
  String get budgetHistoryTitle => '预算历史';

  @override
  String get last12MonthsSub => '最近 12 个月';

  @override
  String get monthSummary => '月份汇总';

  @override
  String get last6MonthsTrend => '近 6 月趋势';

  @override
  String get budgetLegend => '预算';

  @override
  String expenseAmountLabel(String amount) {
    return '支出 $amount';
  }

  @override
  String get historyCompare => '历史对比';

  @override
  String get lastMonthExpense => '上月支出';

  @override
  String get noExpenseYet => '暂无支出';

  @override
  String get compareBaseline => '对比基准';

  @override
  String budgetUsageLine(String percent, String delta) {
    return '预算使用率 $percent%，较上月 $delta';
  }

  @override
  String get notSetBudget => '未设置预算';

  @override
  String overBy(String amount) {
    return '超出 $amount';
  }

  @override
  String remainingAmount(String amount) {
    return '剩余 $amount';
  }

  @override
  String budgetHistoryLine(String budget, String expense, String percent) {
    return '预算 $budget · 支出 $expense · 已用 $percent%';
  }

  @override
  String get categoryBudgetOk => '分类预算正常';

  @override
  String categoryOverspent(String category) {
    return '$category已超支';
  }

  @override
  String categoryNearBudget(String category) {
    return '$category接近预算';
  }

  @override
  String categoryBudgetOkDesc(int count) {
    return '已设置 $count 个分类预算，当前没有临近超支的分类。';
  }

  @override
  String categoryOverspentDesc(String amount, String percent) {
    return '已超出 $amount，本月已用 $percent%。';
  }

  @override
  String categoryNearDesc(String amount, String percent) {
    return '剩余 $amount，本月已用 $percent%。';
  }

  @override
  String catNoBudgetLine(String amount) {
    return '未设置预算 · 本月支出 $amount';
  }

  @override
  String catRemainLine(String amount, String percent) {
    return '剩余 $amount · 已用 $percent%';
  }

  @override
  String catOverLine(String amount, String percent) {
    return '超出 $amount · 已用 $percent%';
  }

  @override
  String get lastMonthNone => '上月无支出';

  @override
  String lastMonthAmount(String amount) {
    return '上月 $amount';
  }

  @override
  String get setLabel => '设置';

  @override
  String get monthEnded => '月份已结束';

  @override
  String remainingDaysInclToday(int days) {
    return '含今天还剩 $days 天';
  }

  @override
  String monthTotalDays(int days) {
    return '本月共 $days 天';
  }

  @override
  String get budgetTipNoneTitle => '还没有设置预算';

  @override
  String get budgetTipNoneDesc => '设置本月预算后，首页和这里会同步展示预算进度、剩余额度和剩余日均。';

  @override
  String get budgetTipOverTitle => '预算已经超出';

  @override
  String budgetTipOverDesc(String amount) {
    return '本月支出已超过预算 $amount，后续支出会继续计入本月统计。';
  }

  @override
  String get budgetTipNearTitle => '预算接近用完';

  @override
  String budgetTipNearDesc(String percent, String amount) {
    return '本月预算已使用 $percent%，剩余 $amount。';
  }

  @override
  String get budgetTipOkTitle => '预算状态正常';

  @override
  String budgetTipOkDesc(String amount) {
    return '按当前预算，本月剩余每天约可支出 $amount。';
  }

  @override
  String get budgetTipEndedTitle => '本月预算已结算';

  @override
  String get budgetTipEndedDesc => '这个月份已结束，可切换到其他月份继续查看或调整预算。';

  @override
  String get deltaFlatVsLastMonth => '与上月持平';

  @override
  String deltaMoreVsLastMonth(String amount) {
    return '比上月多 $amount';
  }

  @override
  String deltaLessVsLastMonth(String amount) {
    return '比上月少 $amount';
  }

  @override
  String get usageFlat => '持平';

  @override
  String usageUp(String points) {
    return '增加 $points 个点';
  }

  @override
  String usageDown(String points) {
    return '降低 $points 个点';
  }

  @override
  String get okLabel => '确定';

  @override
  String get rankGroupCategory => '分类';

  @override
  String get rankGroupSubCategory => '子分类';

  @override
  String get rankGroupTag => '标签';

  @override
  String get rankGroupingLabel => '排行方式';

  @override
  String get tagRankOverlapNote => '同一笔可带多个标签，各标签占比之和可能超过 100%';

  @override
  String subCategoryOf(String name) {
    return '「$name」的子分类';
  }

  @override
  String noDimData(String dim) {
    return '暂无$dim数据';
  }

  @override
  String chartTrendSemantics(int count) {
    return '折线图，共 $count 个数据点；点按或横向滑动可查看每个数据点的数值。';
  }

  @override
  String chartBarSemantics(int count) {
    return '柱状图，共 $count 个数据项；点按或横向滑动可查看每项数值。';
  }

  @override
  String noDimDesc(String dim) {
    return '该时间范围内没有$dim记录。';
  }

  @override
  String get reportsSubtitle => '预算与统计';

  @override
  String get thisYearLabel => '今年';

  @override
  String get overBudgetLabel => '已超预算';

  @override
  String get remainingBudgetLabel => '剩余预算';

  @override
  String get expenseOnlyNote => '仅记录支出';

  @override
  String usedPercent(String percent) {
    return '已用 $percent%';
  }

  @override
  String get monthBudgetLabel => '本月预算';

  @override
  String countItems(int count) {
    return '$count 个';
  }

  @override
  String overCountLabel(int count) {
    return '$count 个超支';
  }

  @override
  String get normalLabel => '正常';

  @override
  String get othersLabel => '其他';

  @override
  String get bookkeepingDays => '记账天数';

  @override
  String get bookkeepingYears => '记账年数';

  @override
  String get reminderPickTime => '选择提醒时间';

  @override
  String get reminderTitle => '记账提醒';

  @override
  String get reminderDaily => '每日提醒';

  @override
  String get reminderTimeLabel => '提醒时间';

  @override
  String get reminderDescSupported =>
      '开启后每天到点会收到一条本地通知，提醒你记录当天收支。部分手机（小米 / 华为 / OPPO / vivo 等）会限制后台，若长时间收不到，请在系统设置里允许通知，并把本应用加入省电 / 自启动白名单。可先用下方「发送测试通知」确认通知能否显示。';

  @override
  String get reminderDescUnsupported =>
      '当前平台不支持本地通知，此设置仅在 Android / iOS 手机上生效。';

  @override
  String reminderDailyAt(String time) {
    return '每日 $time';
  }

  @override
  String get recurringTitle => '周期记账';

  @override
  String get recurringSubtitle => '打开应用时自动补记到期交易';

  @override
  String get recurringAddTooltip => '新增规则';

  @override
  String get recurringEmpty => '还没有周期规则，点击右上角新增\n例如每月房租、每月工资';

  @override
  String nextRun(String date) {
    return '下次 $date';
  }

  @override
  String get recurringNewTitle => '新增周期规则';

  @override
  String get recurringEditTitle => '编辑周期规则';

  @override
  String get recurringDeleteTooltip => '删除规则';

  @override
  String get recurringDeleteTitle => '删除这条周期规则？';

  @override
  String get recurringDeleteMessage => '删除后无法恢复这条规则。';

  @override
  String get tapToFill => '点击填写';

  @override
  String get addAccountFirst => '请先添加账户';

  @override
  String get frequencyLabel => '频率';

  @override
  String get startDateLabel => '开始日期';

  @override
  String get pickFrequencyTitle => '选择频率';

  @override
  String get skipLabel => '跳过';

  @override
  String get startBookkeeping => '开始记账';

  @override
  String get nextStep => '下一步';

  @override
  String get onboardWelcomeTitle => '欢迎使用 Veri Fin';

  @override
  String get onboardWelcomeDesc =>
      '一款完全免费、数据自主、本地优先的记账应用。\n\n你的账目只保存在本机，不上传服务器；可随时导出 JSON 备份或加密上传到自己的 WebDAV。\n\n下面用几步帮你快速开始。';

  @override
  String get onboardAccountTitle => '创建第一个账户';

  @override
  String get onboardAccountDesc =>
      '账户是记账的基础，比如「现金」「工资卡」。填写名称与当前余额即可，也可以稍后在「资产」页添加。';

  @override
  String get onboardAccountNameLabel => '账户名称（可选）';

  @override
  String get onboardAccountNameHint => '如：现金 / 工资卡';

  @override
  String get onboardBudgetDesc =>
      '设定每月预算后，首页与看板会展示预算执行进度，帮你控制支出。留空则暂不设预算，之后可在首页预算卡随时修改。';

  @override
  String get onboardBudgetLabel => '本月预算（可选）';

  @override
  String get onboardDoneTitle => '一切就绪';

  @override
  String get onboardDoneDesc =>
      '点击首页右下角的「+」即可快速记一笔。\n\n在「我的」页可以管理账本、分类、标签、周期记账，设置记账提醒与数据备份；收支统计与各种图表都在底部的「看板」页。\n\n祝你记账愉快！';

  @override
  String legalUpdated(String date) {
    return '更新日期：$date';
  }

  @override
  String get privacyAndTerms => '隐私政策与用户协议';

  @override
  String get agreeContinue => '同意并继续';

  @override
  String get disagreeExit => '不同意并退出';

  @override
  String get legalPrivacyPolicy => '隐私政策';

  @override
  String get legalUserAgreement => '用户协议';

  @override
  String get profileCenterSubtitle => '个人中心';

  @override
  String get settingsTooltip => '设置';

  @override
  String get entryCountStat => '交易笔数';

  @override
  String get bookkeepingMgmt => '记账管理';

  @override
  String get ledgerLabel => '账本';

  @override
  String get categoryMgmt => '分类管理';

  @override
  String get tagMgmt => '标签管理';

  @override
  String countRules(int count) {
    return '$count 条';
  }

  @override
  String get dataAndTools => '数据与工具';

  @override
  String get notEnabled => '未开启';

  @override
  String get dataManagement => '数据管理';

  @override
  String get backupRestoreShort => '备份 / 恢复';

  @override
  String currentBookLabel(String name) {
    return '当前：$name';
  }

  @override
  String get bookAdd => '新增账本';

  @override
  String get bookNameLabel => '账本名称';

  @override
  String get defaultBookLabel => '默认账本';

  @override
  String get bookActions => '账本操作';

  @override
  String get defaultBookUndeletable => '默认账本不可删除';

  @override
  String get bookRenameTitle => '重命名账本';

  @override
  String get bookDeleteTitle => '删除账本？';

  @override
  String bookDeleteMessage(String name) {
    return '账本「$name」及其中交易会被删除，此操作无法恢复。';
  }

  @override
  String get categoryMgmtSubtitle => '支持多级分类，用于记账和统计';

  @override
  String get addTopCategory => '新增顶级分类';

  @override
  String addCategoryTitle(String type) {
    return '新增$type分类';
  }

  @override
  String addSubCategoryTitle(String parent) {
    return '在「$parent」下新增子分类';
  }

  @override
  String get categoryNameLabel => '分类名称';

  @override
  String get categoryNameDuplicate => '同一父分类下已存在同名分类';

  @override
  String get viewCategoryEntries => '查看交易';

  @override
  String get changeIcon => '更换图标';

  @override
  String get addSubCategory => '新增子分类';

  @override
  String get moveTo => '移动到…';

  @override
  String get deleteCategory => '删除分类';

  @override
  String get noMoveTarget => '没有可移动到的目标';

  @override
  String moveCategoryTitle(String name) {
    return '移动「$name」到';
  }

  @override
  String get topCategory => '顶级分类';

  @override
  String get cannotMoveHere => '该分类无法移动到此处';

  @override
  String get mergeCategory => '合并到其他分类';

  @override
  String mergeCategoryPickTitle(String name) {
    return '把「$name」合并到';
  }

  @override
  String get mergeCategoryConfirmTitle => '合并分类？';

  @override
  String mergeCategoryConfirmMessage(String source, int count, String target) {
    return '「$source」的 $count 笔交易将并入「$target」，合并后「$source」会被删除，且不可撤销。';
  }

  @override
  String get mergeCategoryConfirmButton => '合并';

  @override
  String mergedCategoryResult(int count, String target) {
    return '已把 $count 笔交易并入「$target」';
  }

  @override
  String get mergeCategoryFailed => '无法合并该分类';

  @override
  String get renameCategoryTitle => '重命名分类';

  @override
  String get tagNameDuplicate => '已存在同名标签';

  @override
  String get pickIconTitle => '选择图标';

  @override
  String get iconSectionBuiltin => '内置图标';

  @override
  String get iconSectionEmoji => 'Emoji';

  @override
  String get iconEmojiHint => '输入或粘贴一个 emoji';

  @override
  String get iconEmojiUse => '使用';

  @override
  String get systemCategoryUndeletable => '系统分类不能删除';

  @override
  String categoryInUse(int count) {
    return '已有 $count 笔交易使用该分类，不能删除';
  }

  @override
  String categoryUsedByRecurring(int count) {
    return '该分类正被 $count 条周期记账使用，请先修改或删除相关规则';
  }

  @override
  String get moveSubFirst => '请先移动或删除其子分类';

  @override
  String get keepOneCategory => '至少需要保留一个分类';

  @override
  String get deleteCategoryTitle => '删除分类？';

  @override
  String deleteCategoryMessage(String name) {
    return '分类「$name」删除后无法恢复。';
  }

  @override
  String get categoryUndeletable => '该分类暂时不能删除';

  @override
  String catSubChildren(String type, int children, int count) {
    return '$type · $children 个子分类 · $count 笔';
  }

  @override
  String catSubPlain(String type, int count) {
    return '$type · $count 笔交易';
  }

  @override
  String get tagMgmtSubtitle => '记账时可给交易打多个标签';

  @override
  String get tagAdd => '新增标签';

  @override
  String get tagsEmpty => '还没有标签，点击右上角新增';

  @override
  String get deleteTag => '删除标签';

  @override
  String get tagRenameTitle => '重命名标签';

  @override
  String get tagDeleteTitle => '删除标签？';

  @override
  String tagDeleteInUse(String name, int count) {
    return '标签「$name」正被 $count 笔交易使用，删除后会从这些交易上移除。';
  }

  @override
  String tagDeleteMessage(String name) {
    return '标签「$name」删除后无法恢复。';
  }

  @override
  String get personalInfo => '个人信息';

  @override
  String get nicknameLabel => '昵称';

  @override
  String get bioLabel => '简介';

  @override
  String get genderLabel => '性别';

  @override
  String get birthdayLabel => '生日';

  @override
  String get birthdayClear => '清除生日';

  @override
  String get cityLabel => '城市';

  @override
  String get occupationLabel => '职业';

  @override
  String get pickGenderTitle => '选择性别';

  @override
  String get cropAvatarTitle => '裁剪头像';

  @override
  String get avatarGenerating => '正在生成头像…';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsSectionAppearance => '外观';

  @override
  String get settingsSectionAmountDisplay => '金额显示';

  @override
  String get settingsSectionGeneral => '通用';

  @override
  String get settingsSectionBookkeeping => '记账';

  @override
  String get settingsSectionAbout => '关于';

  @override
  String get settingsSectionMore => '更多';

  @override
  String get creditsTitle => '鸣谢';

  @override
  String get creditsIntro => '感谢这些人的支持，Veri Fin 才能一直免费、干净地做下去。';

  @override
  String creditsSupporterCount(int count) {
    return '$count 位';
  }

  @override
  String get creditsSupportNote => '这里没有会员特权，也没有解锁内容——你支持的是这款软件本身能继续做下去。';

  @override
  String get creditsSupportAction => '在爱发电支持 Veri Fin';

  @override
  String get openLinkFailed => '没能打开浏览器，请稍后再试。';

  @override
  String get themeMode => '主题模式';

  @override
  String get themeColorLabel => '主题色';

  @override
  String get themeColorDefault => '默认主题色';

  @override
  String get themeColorSystem => '跟随系统动态色';

  @override
  String get themeColorCustom => '自定义颜色';

  @override
  String get themeColorPickerTitle => '调整主题色';

  @override
  String get themeColorEffectivePrimary => '所选主题色';

  @override
  String get themeColorHex => 'HEX 颜色';

  @override
  String get themeColorHue => '色相';

  @override
  String get themeColorSaturation => '饱和度';

  @override
  String get themeColorBrightness => '明度';

  @override
  String get hapticsLabel => '触感反馈';

  @override
  String get hapticsSubtitle => '按键、选择与拖动排序时给出轻微震动';

  @override
  String get numberPadLayoutLabel => '数字键盘布局';

  @override
  String get numberPadLayoutPickerTitle => '选择数字键盘布局';

  @override
  String get numberPadLayoutStandard => '标准布局';

  @override
  String get numberPadLayoutPhone => '电话布局';

  @override
  String get amountTwoDecimalsLabel => '金额按货币标准精度';

  @override
  String get amountTwoDecimalsDesc =>
      '开启后按各货币的标准小数位显示（人民币 12.00、日元 12、第纳尔 12.000）；关闭时去掉多余的尾零';

  @override
  String get moneyUnitStyleLabel => '货币单位样式';

  @override
  String get moneyUnitStyleSymbol => '符号后置（100 ¥）';

  @override
  String get moneyUnitStyleCode => '代码前置（CNY 100）';

  @override
  String get hideSingleCurrencyUnitLabel => '单币种隐藏单位';

  @override
  String get hideSingleCurrencyUnitDesc =>
      '账本只使用一种货币时，不再标出币种（金额旁、页头、卡片角标与 AI 回答）';

  @override
  String get runningBalanceLabel => '显示逐笔结余';

  @override
  String get runningBalanceDesc => '交易列表每行显示该账户在这笔交易后的余额';

  @override
  String runningBalancePrefix(Object amount) {
    return '余额 $amount';
  }

  @override
  String moneyUnitLabel(String unit) {
    return '单位：$unit';
  }

  @override
  String get autoSuggestLabel => '自动识别';

  @override
  String get autoSuggestDesc => '记一笔时根据历史记账习惯，自动填写类型、分类、标签和备注';

  @override
  String get appLockLabel => '应用锁';

  @override
  String get enabledLabel => '已开启';

  @override
  String get checkUpdate => '检查更新';

  @override
  String get githubRepositoryLabel => 'GitHub 仓库';

  @override
  String get viewLabel => '查看';

  @override
  String get themePickerTitle => '选择主题模式';

  @override
  String get dataMgmtSubtitle => '备份、导入与重置';

  @override
  String get exportData => '导出为文件';

  @override
  String get jsonBackup => '另存到系统下载目录';

  @override
  String get importData => '从文件恢复';

  @override
  String get restoreFromFile => '选择备份文件导入';

  @override
  String get dataSectionImportExport => '导入与导出';

  @override
  String get dataSectionBackupRestore => '备份与恢复';

  @override
  String get dataSectionLocalBackup => '本地备份';

  @override
  String get dataSectionReset => '重置';

  @override
  String get cloudBackupTitle => '云备份';

  @override
  String get cloudBackupWebdavSection => 'WebDAV';

  @override
  String get cloudBackupWebdavHint =>
      '支持 WebDAV（群晖、坚果云、Nextcloud 等）。备份统一保存在地址下的 VeriFin 文件夹，配置后可手动上传，也可让自动备份一并上传。';

  @override
  String get backupSettingsTitle => '备份设置';

  @override
  String get backupSettingsSubtitle => '自动备份与加密';

  @override
  String get backupDestinationNeeded => '需设置目的地';

  @override
  String get backupDestinationMissingHint =>
      '自动备份还没有目的地：请先在「本地备份」选择备份目录，或在「云备份」开启自动上传。';

  @override
  String get downloadCsvTemplate => '下载 CSV 模板';

  @override
  String get excelHint => 'Excel 可另存为 CSV';

  @override
  String get importBillFile => '导入账单文件';

  @override
  String get importBillFileHint => '支付宝 / 微信 / 薄荷';

  @override
  String get selectBillSource => '选择账单来源';

  @override
  String get selectBillSourceHint => '先选平台，再选对应导出的文件，避免格式识别出错';

  @override
  String get selectBillSourceNotice =>
      '受各平台导出文件的字段所限，部分账户信息（如余额、类型、卡号）可能与原软件不完全一致，导入后可在预览页手动核对调整。';

  @override
  String get platformAlipay => '支付宝';

  @override
  String get platformAlipayHint => '交易明细 CSV';

  @override
  String get platformWechat => '微信';

  @override
  String get platformWechatHint => '支付账单 xlsx';

  @override
  String get platformMint => '薄荷记账';

  @override
  String get platformMintHint => '账单 CSV';

  @override
  String get platformYimuBill => '一木记账 · 账单';

  @override
  String get platformYimuBillHint => '账单导出（.xls）';

  @override
  String get platformYimuTransfer => '一木记账 · 转账还款';

  @override
  String get platformYimuTransferHint => '转账还款导出（.xls）';

  @override
  String get platformQianji => '钱迹';

  @override
  String get platformQianjiHint => '明细导出 CSV';

  @override
  String get platformSuishouji => '随手记';

  @override
  String get platformSuishoujiHint => '账单导出（.xlsx）';

  @override
  String get platformTally => 'Tally 记账';

  @override
  String get platformTallyHint => '备份 zip';

  @override
  String get platformCsvTemplate => 'CSV 模板';

  @override
  String get platformCsvTemplateHint => '本应用 CSV 模板';

  @override
  String get importGroupSoftware => '记账软件 / 支付平台';

  @override
  String get importGroupCsv => 'CSV 文件';

  @override
  String billImportGuideTitle(String source) {
    return '如何导出$source账单';
  }

  @override
  String get alipayImportGuide =>
      '支付宝 App →「我的」→「账单」→ 右上角「…」→「开具交易流水证明」→「用于个人对账」→ 选择时间范围，通过邮箱收到 CSV 文件，下载到手机后在此选择。\n\n还款、理财、转账等「不计收支」记录会自动跳过，避免重复记账。菜单以实际 App 版本为准。';

  @override
  String get wechatImportGuide =>
      '微信 →「我」→「服务」→「钱包」→「账单」→ 右上「常见问题」→「下载账单」→「用于个人对账」→ 选择时间范围，通过邮箱收到 xlsx 文件，下载到手机后在此选择。\n\n提现、理财、还款等「中性交易」会自动跳过。菜单以实际 App 版本为准。';

  @override
  String get mintImportGuide =>
      '薄荷记账 App →「我的」→ 账本/数据设置 → 导出账单（CSV），保存到本机后在此选择。菜单以实际 App 版本为准。';

  @override
  String get yimuBillImportGuide =>
      '一木记账 App →「我的」→「导入/导出」→「数据导出」→「账单导出」，选择 Excel（.xls）保存到本机后在此选择。\n\n只导入收支账单，分类按二级分类。转账请用另一个入口「一木记账 · 转账还款」。菜单以实际 App 版本为准。';

  @override
  String get yimuTransferImportGuide =>
      '一木记账 App →「我的」→「导入/导出」→「数据导出」→「转账还款导出」，选择 Excel（.xls）保存到本机后在此选择。\n\n导入转账记录，保留转出/转入账户与手续费。收支账单请用另一个入口「一木记账 · 账单」。菜单以实际 App 版本为准。';

  @override
  String get qianjiImportGuide =>
      '钱迹 App →「我的」→「设置」→「备份与导出」→「导出账单」→ 选择「CSV」格式（明细）、时间范围为「全部」，得到 QianJi 开头的 .csv 文件，保存到本机后在此选择。\n\n支出、收入、转账、信用卡还款、退款、报销都会导入：退款按「关联账单」自动冲抵原支出（净额=原额−退款），分类按二级分类还原层级、标签一并导入。钱迹的「债务 / 借贷」记录（借出、收款、利息等）不会导入——本应用没有债务功能、无法忠实表达；这类多是「垫钱再收回」的一进一出，跳过不影响你的真实收支。菜单以实际 App 版本为准。';

  @override
  String get suishoujiImportGuide =>
      '随手记 App →「我的」→「数据导出」/「导出账单」→ 选择 Excel（.xlsx）导出，保存到本机后在此选择。\n\n同一个文件里的支出、收入、转账和退款会导入：一级/二级分类还原层级，账户保留来源币种；退款因导出没有原支出编号会按收入导入（账户余额正确，但原支出净额不冲减）；「余额变更」按正负差额记入「余额调整」。「收债 / 借出 / 还债 / 借入」等债务记录和「负债变更」不会导入——本应用没有债务功能，负债变更的方向也无法从导出确定。成员、项目、记账人不导入，商家会并入备注。账户统一建为现金账户，导入后可在资产页调整类型。菜单以实际 App 版本为准。';

  @override
  String get tallyImportGuide =>
      'Tally 记账 App →「设置」→ 数据备份与恢复 →「导出备份」，得到 Tally 开头的 .zip 文件，保存到本机后在此选择。\n\n请选「备份 zip」而非 CSV「账单」导出：备份保留精确到秒的交易时间，收入/支出/转账、一级/二级分类、账户与备注都会一并导入（分类按二级分类）。菜单以实际 App 版本为准。';

  @override
  String get csvTemplateImportGuide =>
      '请先用本页「下载 CSV 模板」，按模板列填写后再导入。外币交易需填写币种，并提供本位币金额或汇率；跨币转账还需提供两端实际金额。含其他软件的列会导入失败。';

  @override
  String get billImportCommonNote => '交易会追加到当前账本，匹配不到的账户与分类按名称自动新建，不会删除现有数据。';

  @override
  String get backupDirLabel => '备份目录';

  @override
  String get notChosen => '未选择';

  @override
  String get backupNow => '立即备份';

  @override
  String get clearBackupDir => '清除备份目录';

  @override
  String get clearBackupDirConfirm => '清除后需要重新选择备份目录；已导出的备份文件不会被删除。';

  @override
  String get stopLocalBackup => '停止本地备份';

  @override
  String get autoBackup => '自动备份';

  @override
  String get backupFrequencyLabel => '备份频率';

  @override
  String get backupIntervalLabel => '备份间隔';

  @override
  String everyNHoursLabel(int n) {
    return '每 $n 小时';
  }

  @override
  String get retentionLabel => '保留份数';

  @override
  String latestNCopies(int n) {
    return '最近 $n 份';
  }

  @override
  String get backupEncryption => '备份加密';

  @override
  String get encryptionKey => '加密密钥';

  @override
  String get clearEncryptionKey => '清除加密密钥';

  @override
  String get noEncryptHint => '后续备份不加密';

  @override
  String get webdavServer => 'WebDAV 服务器';

  @override
  String get configuredLabel => '已配置';

  @override
  String get notConfigured => '未配置';

  @override
  String get uploadToWebdav => '上传到 WebDAV';

  @override
  String get uploadNow => '立即上传';

  @override
  String get restoreFromWebdav => '从 WebDAV 恢复';

  @override
  String get chooseBackup => '选择备份';

  @override
  String get autoUploadWebdav => '自动上传到 WebDAV';

  @override
  String get autoUploadWebdavHint => '自动备份触发时一并上传到 WebDAV';

  @override
  String get clearWebdav => '清除 WebDAV 配置';

  @override
  String get disconnectLabel => '断开连接';

  @override
  String get resetData => '初始化数据';

  @override
  String get deleteAllLocal => '删除所有本地数据';

  @override
  String get neverBackedUp => '尚未备份';

  @override
  String lastBackupAt(String time) {
    return '上次 $time';
  }

  @override
  String chosenBackupDir(String label) {
    return '已选择备份目录：$label';
  }

  @override
  String backedUpFile(String name) {
    return '已备份：$name';
  }

  @override
  String get backupFailedRetry => '备份操作失败，请稍后再试';

  @override
  String get backupVerifyFailed => '备份写入后校验未通过（文件可能已损坏），请重试或更换备份目录';

  @override
  String get pickBackupFrequency => '选择自动备份频率';

  @override
  String get backupIntervalTitle => '每隔多久备份一次';

  @override
  String get retentionTitle => '保留最近几份备份';

  @override
  String get encryptedSuffix => '（已加密）';

  @override
  String exportedTo(String hint) {
    return '已导出本地数据备份$hint，位置：下载目录';
  }

  @override
  String get exportFailed => '导出失败，请稍后再试';

  @override
  String get enterBackupKeyTitle => '输入备份密钥';

  @override
  String get enterBackupKeyMessage => '该备份已加密，请输入导出时设置的密钥。';

  @override
  String get backupKeyLabel => '备份密钥';

  @override
  String get changeKeyTitle => '修改加密密钥';

  @override
  String get setKeyTitle => '设置加密密钥';

  @override
  String get setKeyMessage =>
      '设置后，导出与备份文件会用该密钥加密；导入时需要输入相同密钥。密钥仅存于本机，忘记只能清除后重设。';

  @override
  String get keyMinLabel => '密钥（至少 4 位）';

  @override
  String get keyRepeatLabel => '再次输入密钥';

  @override
  String get keyTooShort => '密钥至少 4 位';

  @override
  String get keyMismatch => '两次输入不一致';

  @override
  String get keySet => '已设置备份加密密钥';

  @override
  String get clearKeyTitle => '清除加密密钥？';

  @override
  String get clearKeyMessage => '清除后新的导出与备份将不再加密。已经用旧密钥加密的备份文件，导入时仍需输入当时的密钥。';

  @override
  String get clearLabel => '清除';

  @override
  String get webdavUrlLabel => '服务器地址';

  @override
  String get webdavAppFolderNote => '备份会保存在该地址下的 VeriFin 文件夹中。';

  @override
  String get webdavUserLabel => '账号';

  @override
  String get webdavPassLabel => '密码';

  @override
  String get testingConnection => '正在测试连接...';

  @override
  String get connectionOk => '连接成功';

  @override
  String connectionFailed(String error) {
    return '连接失败：$error';
  }

  @override
  String get testConnection => '测试连接';

  @override
  String get fillServerUrl => '请填写服务器地址';

  @override
  String get webdavTestBeforeSave => '保存前请先测试连接';

  @override
  String get webdavSaved => '已保存 WebDAV 配置';

  @override
  String get fabActionTitle => '记一笔按钮';

  @override
  String get fabActionPickerTitle => '记一笔按钮行为';

  @override
  String get fabModeManual => '手动记账';

  @override
  String get fabModeAi => 'AI 记账';

  @override
  String get fabModeManualTapAiLongPress => '点击手动 · 长按 AI';

  @override
  String get defaultAccountTitle => '默认账户';

  @override
  String get defaultAccountPickerTitle => '默认付款账户';

  @override
  String get defaultAccountNone => '无默认账户';

  @override
  String get defaultAccountNoneHint => '记账时不预选账户';

  @override
  String get setAsDefaultAccount => '设为默认账户';

  @override
  String get setAsDefaultAccountHint => '记账时默认用此账户付款';

  @override
  String get calcIncomplete => '算式不完整';

  @override
  String get numberPadAmountHint => '请输入金额';

  @override
  String numberPadMax(String amount) {
    return '最多 $amount';
  }

  @override
  String get aiSettingsTitle => 'AI 设置';

  @override
  String get aiConfigured => '已配置';

  @override
  String get aiNotConfigured => '未配置';

  @override
  String get aiProviderCurrent => '当前渠道';

  @override
  String get aiProviderPickerTitle => '选择 AI 渠道';

  @override
  String get aiProviderPickerSubtitle => '选择后自动使用该渠道的固定请求地址';

  @override
  String get aiProviderChange => '更换';

  @override
  String get aiProviderSearchHint => '搜索渠道名称、说明或域名';

  @override
  String get aiProviderSearchEmpty => '未找到渠道';

  @override
  String get aiProviderSearchEmptyDesc => '试试厂商名、模型平台或域名';

  @override
  String get aiProviderGroupAll => '全部';

  @override
  String get aiProviderGroupChinaOfficial => '国内官方';

  @override
  String get aiProviderGroupGlobalOfficial => '国际官方';

  @override
  String get aiProviderGroupAggregator => '聚合平台';

  @override
  String get aiProviderGroupLocal => '本地服务';

  @override
  String get aiProviderGroupCustom => '自定义';

  @override
  String get aiProviderDescDeepSeek => 'DeepSeek 官方 OpenAI 兼容接口';

  @override
  String get aiProviderDescVolcengine => '火山方舟模型服务';

  @override
  String get aiProviderDescKimi => '月之暗面 Kimi 官方接口';

  @override
  String get aiProviderDescZhipu => '智谱 GLM 官方接口';

  @override
  String get aiProviderDescDashscope => '阿里云百炼兼容接口';

  @override
  String get aiProviderDescOpenai => 'OpenAI 官方接口';

  @override
  String get aiProviderDescOpenrouter => '多模型聚合与路由平台';

  @override
  String get aiProviderDescAimlapi => '多模型 AI 服务聚合平台';

  @override
  String get aiProviderDescOllama => '本地 Ollama 服务';

  @override
  String get aiProviderDescCustom => '任意 OpenAI 兼容端点';

  @override
  String get aiProviderCustomBaseUrlHint => '填写到 /v1，或完整 /chat/completions 地址';

  @override
  String get aiProviderModelListUrlLabel => '模型列表地址（可选）';

  @override
  String get aiProviderModelListUrlHint => '不填时按请求地址自动推导';

  @override
  String get aiProviderApiKeyLabel => 'API Key（可选）';

  @override
  String get aiProviderModelLabel => '模型';

  @override
  String get aiProviderModelHint => '获取模型列表或手动填写';

  @override
  String get aiProviderFetchModels => '获取模型列表';

  @override
  String get aiProviderFetchingModels => '正在获取模型列表…';

  @override
  String get aiProviderModelPickerTitle => '选择模型';

  @override
  String get aiProviderModelSearchHint => '搜索模型或厂商';

  @override
  String get aiProviderModelEmpty => '没有可用模型';

  @override
  String get aiProviderModelEmptyDesc => '换一种筛选，或返回手动填写模型 ID';

  @override
  String get aiProviderModelOtherGroup => '其他';

  @override
  String aiProviderModelFetchFailed(String message) {
    return '模型列表获取失败：$message';
  }

  @override
  String get aiProviderModelFetchEmpty => '连接成功，但没有获取到模型';

  @override
  String get aiProviderMissingBaseUrl => '请先填写渠道请求地址';

  @override
  String get aiChatTitle => 'AI 财务助理';

  @override
  String get aiChatClearHistory => '清空聊天记录';

  @override
  String get aiChatClearMessage => '将删除当前所有对话，无法恢复。';

  @override
  String get aiChatClearConfirm => '清空';

  @override
  String get aiChatChooseBook => '选择对话账本';

  @override
  String get aiChatClearCurrent => '清空对话';

  @override
  String get aiSendQuestion => '发送';

  @override
  String get aiStopGenerating => '停止生成';

  @override
  String aiChatCurrentBook(String book) {
    return '当前账本：$book';
  }

  @override
  String get aiChatUnconfiguredHint => '先配置 AI，才能开始对话查询账目';

  @override
  String get aiChatUnconfiguredTitle => '连接你的 AI';

  @override
  String get aiChatGoConfigure => '去配置 AI';

  @override
  String get aiChatEmptyTitle => '问问 AI 你的账目';

  @override
  String get aiChatInputHint => '问问你的账目…';

  @override
  String get aiChatHintTopCategory => '这个月花最多的是哪些分类？';

  @override
  String get aiChatHintLargeExpense => '最近三个月有哪些大额支出？';

  @override
  String get aiChatHintMonthSummary => '本月收支情况怎么样？';

  @override
  String get aiChatNoData => '暂无数据';

  @override
  String get aiChatNoMatchingTx => '无匹配交易';

  @override
  String get aiImageBlocked => '出于隐私考虑，未加载图片';

  @override
  String get aiClearConfig => '清空配置';

  @override
  String get aiClearConfigMessage => '将清空请求地址、API Key 与模型。清空后需重新填写才能使用 AI 功能。';

  @override
  String get aiSwitchProviderTitle => '切换 AI 渠道？';

  @override
  String get aiSwitchProviderMessage => '切换渠道会清空当前 API Key 与模型，需要重新填写。';

  @override
  String get aiConfigCleared => '配置已清空';

  @override
  String get aiBaseUrlLabel => '请求地址（Base URL）';

  @override
  String get aiBaseUrlHint => '如 https://api.openai.com/v1';

  @override
  String get aiFillAllFields => '请选择渠道并填写模型';

  @override
  String get aiToolModeTitle => '工具调用协议';

  @override
  String get aiToolModeAuto => '自动（推荐）';

  @override
  String get aiToolModeNative => '原生 Tool Calls';

  @override
  String get aiToolModePrompt => '兼容模式';

  @override
  String get aiToolModeAutoHint => '优先使用原生协议，不支持时自动兼容';

  @override
  String get aiToolModeNativeHint => '强制使用结构化 Tool Calls';

  @override
  String get aiToolModePromptHint => '用于不支持原生工具调用的模型或中转服务';

  @override
  String get aiDetectCapabilities => '检测能力';

  @override
  String get aiDetectingCapabilities => '正在检测连接、流式输出、Tool Calls 与图片识别…';

  @override
  String get aiCapabilityResultsTitle => '能力检测结果';

  @override
  String get aiCapabilityConnectionLabel => '连接';

  @override
  String get aiCapabilityStreamingLabel => '流式输出';

  @override
  String get aiCapabilityToolCallsLabel => '原生 Tool Calls';

  @override
  String get aiCapabilityProtocolLabel => '实际协议';

  @override
  String get aiCapabilityOk => '正常';

  @override
  String get aiCapabilitySupported => '支持';

  @override
  String get aiCapabilityUnsupported => '不支持';

  @override
  String get aiCapabilityProtocolNative => '原生 Tool Calls';

  @override
  String get aiCapabilityProtocolPrompt => '兼容模式';

  @override
  String get aiCapabilityProtocolAuto => '自动检测';

  @override
  String get aiVisionLabel => '图片识别';

  @override
  String get aiVisionStatusUnknownChecked => '未确认';

  @override
  String get aiVisionStatusSupported => '支持';

  @override
  String get aiVisionStatusUnsupported => '不支持';

  @override
  String get aiStepRunning => '调用中';

  @override
  String get aiStepSucceeded => '完成';

  @override
  String get aiStepFailed => '失败';

  @override
  String get aiStepRetrying => '重试中';

  @override
  String get aiToolSummary => '查询收支汇总';

  @override
  String get aiToolCategoryRanking => '查询分类排行';

  @override
  String get aiToolTagRanking => '查询标签排行';

  @override
  String get aiToolQueryTransactions => '查询交易明细';

  @override
  String get aiToolLargestTransactions => '查询大额交易';

  @override
  String get aiToolTrend => '查询收支趋势';

  @override
  String get aiToolCompare => '查询环比同比';

  @override
  String get aiToolAccountsOverview => '查询账户余额';

  @override
  String get aiToolNetWorth => '查询净资产';

  @override
  String get aiToolCreditCardBill => '查询信用卡账单';

  @override
  String get aiToolBudgetStatus => '查询预算执行';

  @override
  String get aiToolUnknown => '调用只读工具';

  @override
  String get aiAgentRetryTitle => '正在重新连接';

  @override
  String get aiAgentRetryNetwork => '连接中断，正在安全重试';

  @override
  String get aiAgentRetryProtocol => '端点不支持原生 Tool Calls，正在切换兼容模式';

  @override
  String get aiAgentRetryResource => '服务暂时繁忙，正在重试';

  @override
  String aiStepKeyword(String keyword) {
    return '关键词“$keyword”';
  }

  @override
  String aiStepLimit(int count) {
    return '最多 $count 条';
  }

  @override
  String aiStepTransactionsFound(int count) {
    return '找到 $count 笔交易';
  }

  @override
  String aiStepItemsFound(int count) {
    return '得到 $count 项结果';
  }

  @override
  String get aiStepDataReady => '数据已准备';

  @override
  String get aiRangeLastMonth => '上月';

  @override
  String get aiRangeThisYear => '今年';

  @override
  String get aiRangeLastYear => '去年';

  @override
  String get aiRangeLast7Days => '最近 7 天';

  @override
  String get aiRangeLast30Days => '最近 30 天';

  @override
  String get aiRangeLast3Months => '最近 3 个月';

  @override
  String get aiRangeLast6Months => '最近 6 个月';

  @override
  String get aiRangeLast12Months => '最近 12 个月';

  @override
  String get aiTypeExpense => '支出';

  @override
  String get aiTypeIncome => '收入';

  @override
  String get aiTypeTransfer => '转账';

  @override
  String get aiRetryAnswer => '重新回答';

  @override
  String get aiEntryTitle => 'AI 记账';

  @override
  String get aiEntryInputHint => '用一句话描述，例如「昨天打车 32」';

  @override
  String get aiEntryParse => '解析';

  @override
  String get aiEntryParsing => '正在解析…';

  @override
  String get aiEntryEmptyInput => '请先输入一句话';

  @override
  String get aiEntryNotConfiguredTitle => '尚未配置 AI';

  @override
  String get aiEntryNotConfiguredBody =>
      '请先在「我的 → 设置 → AI 设置」中填写请求地址、API Key 与模型。';

  @override
  String get aiEntryGoToSettings => '去设置';

  @override
  String get aiEntryReviewHint => '已由 AI 解析为草稿，确认或修改后保存';

  @override
  String get aiEntryNoResult => 'AI 未返回可识别的结果，请换种说法再试';

  @override
  String get aiEntryNoAmount => '未能识别金额，请在描述中说明金额，例如「打车 32」';

  @override
  String get aiWarningCategoryUnmatched => '分类未识别，请在记账页确认';

  @override
  String get aiWarningAccountUnmatched => '账户未匹配，已置为无账户，请确认';

  @override
  String get aiWarningCurrencyUnmatched => '币种未识别，已回退到账户币种或本位币，请确认';

  @override
  String get screenshotEntryButton => '图片识账';

  @override
  String get captureEntryRecognizing => '正在识别账单内容…';

  @override
  String get visionEntryUnsupported => '当前模型不支持图片输入，请在 AI 设置中更换支持视觉的模型';

  @override
  String get visionEntryNoResult => 'AI 未返回可识别的结果，请换一张更清晰的账单截图';

  @override
  String get visionEntryImageInvalid => '无法读取这张图片，请换一张';

  @override
  String get visionEntryImageTooLarge => '图片过大，请换一张或重新选择';

  @override
  String get captureEntryNoTransaction => '没有识别到交易，请确认内容是账单截图或账单文本';

  @override
  String get captureEntryFailedTitle => '识别失败';

  @override
  String get captureEntryFailedMessage => '识别没有完成，请稍后重试。详情已写入软件日志。';

  @override
  String get uploadingWebdav => '正在上传到 WebDAV...';

  @override
  String uploadedFile(String name) {
    return '已上传：$name';
  }

  @override
  String uploadFailed(String error) {
    return '上传失败：$error';
  }

  @override
  String readFailed(String error) {
    return '读取失败：$error';
  }

  @override
  String get webdavLoadingBackups => '正在读取 WebDAV 备份…';

  @override
  String get noWebdavBackups => 'WebDAV 上没有找到备份文件';

  @override
  String get chooseRestoreBackup => '选择要恢复的备份';

  @override
  String get restoreFromThisTitle => '从此备份恢复？';

  @override
  String restoreFromThisMessage(String name) {
    return '将用「$name」替换当前本地数据，建议先备份当前数据。';
  }

  @override
  String get restoreLabel => '恢复';

  @override
  String get restoredFromWebdav => '已从 WebDAV 恢复数据';

  @override
  String get restoreFailedFormat => '恢复失败：备份文件格式不正确';

  @override
  String restoreFailedError(String error) {
    return '恢复失败：$error';
  }

  @override
  String get clearWebdavTitle => '清除 WebDAV 配置？';

  @override
  String get clearWebdavMessage => '清除后将停止自动上传，服务器上已有的备份文件不会被删除。';

  @override
  String get csvTemplateSaved => '已保存 CSV 模板，位置：下载目录';

  @override
  String get csvTemplateSaveFailed => '保存模板失败，请稍后再试';

  @override
  String get exportTransactionsCsv => '导出交易 CSV';

  @override
  String get transactionsCsvExported => '已导出交易 CSV，位置：下载目录';

  @override
  String get transactionsCsvExportFailed => '导出交易 CSV 失败，请稍后再试';

  @override
  String get chooseFile => '选择文件';

  @override
  String importedEntries(int count) {
    return '已导入 $count 笔交易';
  }

  @override
  String skippedRows(int count) {
    return '，$count 行跳过';
  }

  @override
  String importFailedWithMessage(String message) {
    return '导入失败：$message';
  }

  @override
  String get importFailedCheckFile => '导入失败，请检查文件后重试';

  @override
  String lineError(int line, String message) {
    return '第 $line 行：$message';
  }

  @override
  String moreLines(int count) {
    return '\n… 其余 $count 行';
  }

  @override
  String importDoneTitle(int count) {
    return '导入完成（成功 $count 笔）';
  }

  @override
  String get importNothingTitle => '没有导入任何交易';

  @override
  String get allImported => '全部导入成功。';

  @override
  String skippedFollowing(String lines) {
    return '以下行被跳过：\n$lines';
  }

  @override
  String get gotIt => '知道了';

  @override
  String get importPreviewTitle => '导入预览';

  @override
  String importDuplicatesTitle(int count) {
    return '检测到 $count 笔疑似已导入';
  }

  @override
  String get importDuplicatesHint =>
      '这些交易与现有账目在日期、金额、账户、分类和备注上完全一致，已默认排除；如果确认是新消费，可点右侧「全部包含」。';

  @override
  String get importDuplicatesIncludeAll => '全部包含';

  @override
  String importPreviewTargetBook(String book) {
    return '导入到「$book」';
  }

  @override
  String ledgerBookSwitched(String book) {
    return '已切换到「$book」';
  }

  @override
  String get importPreviewHint => '点按可排除 / 恢复某笔，长按可编辑';

  @override
  String importPreviewSelectedOf(int selected, int total) {
    return '将导入 $selected / $total 笔';
  }

  @override
  String importPreviewSkipped(int count) {
    return '$count 行无法解析';
  }

  @override
  String get importPreviewSkippedTitle => '已跳过的行';

  @override
  String get importPreviewSelectAll => '全选';

  @override
  String get importPreviewDeselectAll => '全不选';

  @override
  String importPreviewConfirm(int count) {
    return '确认导入（$count）';
  }

  @override
  String importPreviewConfirmAccountsOnly(int count) {
    return '确认导入（$count 个账户）';
  }

  @override
  String get importPreviewNothingSelected => '没有勾选任何可导入的内容';

  @override
  String get importPreviewNothingToImport => '没有可导入的数据';

  @override
  String importedAccounts(int count) {
    return '已导入 $count 个账户';
  }

  @override
  String get importAccountMapping => '导入账户';

  @override
  String get importCategoryMapping => '导入分类';

  @override
  String get importTagMapping => '导入标签';

  @override
  String mappingSummary(int newCount, int mappedCount) {
    return '新建 $newCount · 映射 $mappedCount';
  }

  @override
  String get mappingRowNew => '新建';

  @override
  String mappingRowRenamed(String name) {
    return '新建 · 改名为「$name」';
  }

  @override
  String mappingRowMapped(String name) {
    return '映射到「$name」';
  }

  @override
  String mappingAccountSheetTitle(String name) {
    return '账户「$name」';
  }

  @override
  String mappingCategorySheetTitle(String name) {
    return '分类「$name」';
  }

  @override
  String mappingTagSheetTitle(String name) {
    return '标签「$name」';
  }

  @override
  String get mappingKeepNewAccount => '新建此账户';

  @override
  String get mappingKeepNewCategory => '新建此分类';

  @override
  String get mappingKeepNewTag => '新建此标签';

  @override
  String get mappingMapToExistingAccount => '映射到现有账户';

  @override
  String get mappingMapToExistingCategory => '映射到现有分类';

  @override
  String get mappingMapToExistingTag => '映射到现有标签';

  @override
  String get mappingRenameAccount => '重命名新账户';

  @override
  String get mappingRenameCategory => '重命名新分类';

  @override
  String get mappingRenameTag => '重命名新标签';

  @override
  String get mappingRenameTooltip => '重命名';

  @override
  String get mappingNewNameLabel => '新名称';

  @override
  String get importLocalTitle => '导入本地备份？';

  @override
  String get importLocalMessage => '导入会替换当前本地交易、账户、账本、预算、个人信息和设置。建议先导出当前数据。';

  @override
  String get importedLocal => '已导入本地数据';

  @override
  String get resetAllTitle => '初始化所有数据？';

  @override
  String get resetAllMessage => '这会删除本地交易、账户、账本、预算、个人信息和主题偏好，操作无法恢复。';

  @override
  String get continueLabel => '继续';

  @override
  String get resetConfirmTitle => '再次确认初始化';

  @override
  String get resetConfirmMessage => '确认后会立即清空所有本地数据，并恢复默认状态。此操作不能撤销。';

  @override
  String get resetConfirmAction => '确认初始化';

  @override
  String get checkingLabel => '检查中...';

  @override
  String get updateCheckFailed => '检查更新失败，请稍后再试。';

  @override
  String get updateAvailableTitle => '发现新版本';

  @override
  String updateAvailableMessage(String current, String latest) {
    return '当前版本：v$current\n最新版本：v$latest';
  }

  @override
  String get updateUpToDate => '已是最新版本';

  @override
  String get updateOpenRelease => '前往';

  @override
  String get closeLabel => '关闭';

  @override
  String get backupFreqManual => '仅手动';

  @override
  String get backupFreqOnOpen => '每次打开应用';

  @override
  String get backupFreqOnEntry => '每次记账后';

  @override
  String get backupFreqEveryN => '每隔一段时间';

  @override
  String patternTooShort(int count) {
    return '至少连接 $count 个点';
  }

  @override
  String get bioUnlockReason => '验证生物识别以解锁 Veri Fin';

  @override
  String get verifyFailedRetry => '验证失败，请重试';

  @override
  String get enterPassword => '输入密码';

  @override
  String get drawPatternUnlock => '请绘制图案解锁';

  @override
  String get enterPinUnlock => '请输入 6 位数字密码解锁';

  @override
  String get bioUnlock => '生物解锁';

  @override
  String get patternMismatch => '两次图案不一致，请重新绘制';

  @override
  String get pinMismatch => '两次输入不一致，请重新设置';

  @override
  String get drawAgainConfirm => '再次绘制以确认';

  @override
  String get drawPatternHint => '绘制解锁图案（至少 4 个点）';

  @override
  String get enterAgainConfirm => '再次输入以确认';

  @override
  String get setPinHint => '设置 6 位数字密码';

  @override
  String get setPatternTitle => '设置图案';

  @override
  String get setPinTitle => '设置密码';

  @override
  String get verifyPasswordTitle => '验证密码';

  @override
  String get drawCurrentPattern => '请绘制当前解锁图案';

  @override
  String get enterCurrentPin => '请输入当前 6 位数字密码';

  @override
  String get appLockSubtitle => '启动和回到前台时校验';

  @override
  String get lockMethodAndPassword => '锁定方式与密码';

  @override
  String get appLockHelp =>
      '支持 6 位数字密码或 3×3 图案。密钥仅以加盐哈希保存在本机，不会上传，也无法找回；忘记时可在锁屏页选择「忘记密码」并重置所有本地数据后重新设置。生物解锁调用系统生物识别（指纹 / 人脸，以设备支持为准），本应用不保存任何生物特征数据；系统生物信息变化后需重新验证。';

  @override
  String get appLockForgot => '忘记密码？';

  @override
  String get appLockDisableFailed => '关闭应用锁失败，请重试。';

  @override
  String get bioEnableReason => '验证生物识别以开启生物解锁';

  @override
  String get bioNotPassed => '生物识别未通过，未开启';

  @override
  String get closeAppLockTitle => '关闭应用锁';

  @override
  String get changeAppLockTitle => '修改应用锁';

  @override
  String get appLockUpdated => '应用锁已更新';

  @override
  String get pinSubtitle => '6 位数字';

  @override
  String get patternSubtitle => '3×3 连线图案';

  @override
  String get lockKindPin => '数字密码';

  @override
  String get lockKindPattern => '图案密码';

  @override
  String get bioSignInTitle => '生物解锁';

  @override
  String get bioHint => '验证身份';

  @override
  String get widgetGalleryTitle => '桌面小组件';

  @override
  String get widgetGallerySubtitle => '查看 VeriFin 提供的固定组件样式';

  @override
  String get widgetGalleryShort => '模板预览';

  @override
  String get widgetHowToAddDesc =>
      '长按桌面空白处 → 选择「小组件」→ 找到 Veri Fin → 拖动想要的小组件到桌面。';

  @override
  String get widgetConfigureHint => '添加到桌面后若显示「点击进入配置」，点一下就能选账本和外观。';

  @override
  String get widgetTemplateQuickEntry => '快速记账';

  @override
  String get widgetTemplateBudget => '预算进度';

  @override
  String get widgetTemplateTrend => '收支趋势';

  @override
  String get widgetTemplateNetWorth => '净资产';

  @override
  String get widgetConfigTitle => '配置小组件';

  @override
  String get widgetSaveConfig => '保存';

  @override
  String get widgetBook => '账本';

  @override
  String get widgetAppearance => '外观';

  @override
  String get widgetBookPlaceholder => '请选择账本';

  @override
  String get widgetNoLedgerYet => '还没有可选的账本。请先打开一次 Veri Fin 应用创建设置，再回来配置这个小组件。';

  @override
  String get widgetOpenApp => '打开应用';

  @override
  String get widgetPreview => '预览';

  @override
  String get widgetConfigCancelHint => '取消不会添加组件，也不会保存修改';

  @override
  String get widgetReloadBooks => '重新读取账本';

  @override
  String get widgetBackgroundImage => '背景图片';

  @override
  String get widgetBackgroundImageNone => '未选择';

  @override
  String get widgetBackgroundImageSet => '已选择';

  @override
  String get widgetBackgroundImageClear => '移除背景图';

  @override
  String get widgetOpacity => '不透明度';

  @override
  String get widgetHideAmounts => '隐藏金额';

  @override
  String get widgetHideAmountsDesc => '桌面用 •••• 代替金额，并隐藏图表';

  @override
  String get widgetStatsRange => '统计范围';

  @override
  String get widgetToday => '今日';

  @override
  String get widgetTrend7 => '近 7 日';

  @override
  String get widgetTrend30 => '近 30 日';

  @override
  String get widgetTrend90 => '近 90 日';

  @override
  String get widgetDisplayMetric => '显示内容';

  @override
  String get widgetNetWorth => '净资产';

  @override
  String get widgetTotalAssets => '总资产';

  @override
  String get widgetTotalLiabilities => '总负债';

  @override
  String get widgetBudgetRemaining => '剩余预算';

  @override
  String get widgetBudgetUsed => '已用预算';

  @override
  String get reminderNotifBody => '别忘了记录今天的收支～';

  @override
  String get reminderChannelDesc => '每日记账提醒通知';

  @override
  String get reminderTestButton => '发送测试通知';

  @override
  String get reminderTestBody => '这是一条测试通知——能看到它就说明通知功能正常。';

  @override
  String get reminderTestSent =>
      '已发送测试通知，请下拉通知栏查看。若收不到每日提醒，多为系统后台限制：请在系统设置里为本应用允许通知，并加入省电 / 自启动白名单。';

  @override
  String get reminderTestFailed => '测试通知发送失败，请检查通知权限和系统后台限制后重试。';

  @override
  String get reminderScheduleFailed =>
      '提醒设置已保存，但系统没有接受通知排程。请检查通知与精确闹钟权限，或先用「发送测试通知」确认。';

  @override
  String get cropAdjustHint => '调整图片位置';

  @override
  String get cropDone => '完成裁剪';

  @override
  String get zoomLabel => '缩放';

  @override
  String get horizontalLabel => '水平';

  @override
  String get verticalLabel => '垂直';

  @override
  String get resetLabel => '重置';

  @override
  String get saveFailed => '保存失败，请重试';

  @override
  String get appLog => '软件日志';

  @override
  String get appLogSubtitle => '记录错误与关键事件，反馈问题时可复制发给开发者';

  @override
  String get appLogEmpty => '暂无日志记录';

  @override
  String get appLogCopyAll => '复制全部';

  @override
  String get appLogCopied => '已复制到剪贴板';

  @override
  String get appLogCopyRecord => '复制这条';

  @override
  String get appLogDetails => '技术细节';

  @override
  String get appLogClear => '清空日志';

  @override
  String get appLogClearConfirm => '确定要清空全部日志吗？';

  @override
  String get cleartextWarnTitle => '明文传输风险';

  @override
  String get cleartextWarnBody =>
      '该地址使用未加密的 http，你的密钥/账号密码会以明文发送，可能被同一网络或链路上的第三方窃取。仅在你信任该网络（如本地/自建服务）时继续。';

  @override
  String get cleartextWarnContinue => '仍要保存';

  @override
  String get reminderPermissionDenied => '通知权限被拒，提醒将不会显示。请在系统设置中允许通知后重试。';

  @override
  String get backingUp => '备份中…';

  @override
  String get backupPhasePreparing => '准备数据';

  @override
  String get backupPhasePacking => '打包备份';

  @override
  String get backupPhaseEncrypting => '加密备份';

  @override
  String get backupPhaseWriting => '写入文件';

  @override
  String get backupPhaseVerifying => '校验备份';

  @override
  String get backupPhaseReading => '读取备份';

  @override
  String get backupPhaseDecrypting => '解密备份';

  @override
  String get backupPhaseUnpacking => '解包备份';

  @override
  String get backupPhaseImporting => '导入数据';

  @override
  String get backupPhaseCleaning => '清理临时文件';

  @override
  String get backupCancelled => '已取消';

  @override
  String get attachmentMigrationDone => '图片附件整理完成';

  @override
  String get attachmentMigrationFailed => '部分图片附件整理失败，将在下次启动时重试';

  @override
  String get aiErrNotConfigured => 'AI 未配置：请先填写请求地址、API Key 与模型';

  @override
  String get aiErrNotSupported => '当前平台不支持 AI 请求';

  @override
  String get aiErrTimeout => '请求超时，请检查网络或稍后重试';

  @override
  String get aiErrNetwork => '无法连接到服务器';

  @override
  String get aiErrTls => 'TLS 握手失败，请检查请求地址是否为 https';

  @override
  String get aiErrBadUrl => '请求地址无效，请检查基础地址格式';

  @override
  String get aiErrAuthFailed => 'API Key 无效或无权访问，请检查密钥';

  @override
  String get aiErrNotFound => '接口不存在，请检查请求地址与模型名';

  @override
  String get aiErrRateLimited => '请求过于频繁或额度不足';

  @override
  String get aiErrServer => '服务器返回错误';

  @override
  String get aiErrBadResponse => '无法解析服务器响应';

  @override
  String get aiErrResponseTooLarge => 'AI 返回内容过长，已停止处理';

  @override
  String get aiErrModelListUnsupported => '该渠道不支持获取模型列表，请手动填写模型';

  @override
  String get aiErrUpstream => '服务器返回错误';

  @override
  String get aiErrUnknown => '请求失败';

  @override
  String get budgetTitle => '预算';

  @override
  String budgetInheritChip(String amount) {
    return '沿用默认 $amount';
  }

  @override
  String get budgetOverrideScopeMonth => '本月';

  @override
  String get budgetOverrideScopePeriod => '本期';

  @override
  String budgetOverrideChip(String scope) {
    return '$scope单独设置 · 点此调整';
  }

  @override
  String budgetSetChip(String scope) {
    return '点此设置$scope预算';
  }

  @override
  String get budgetSettingsSectionOverall => '总预算与周期';

  @override
  String get budgetSettingsSectionCategory => '分类默认预算';

  @override
  String get defaultMonthlyBudgetTitle => '默认月预算';

  @override
  String get setDefaultMonthlyBudgetTitle => '设置默认月预算';

  @override
  String get defaultCategoryBudgetDesc => '设一次每月自动沿用；点分类设置默认额度';

  @override
  String setDefaultCategoryBudgetTitle(String category) {
    return '设置$category默认预算';
  }

  @override
  String get budgetClearAction => '清空预算';

  @override
  String budgetOverrideSheetTitle(String subject, String period) {
    return '$subject · $period';
  }

  @override
  String budgetOverrideSetAmount(String scope) {
    return '单独设置$scope额度';
  }

  @override
  String budgetOverrideAdjustAmount(String scope) {
    return '调整$scope额度';
  }

  @override
  String budgetOverrideRestore(String amount) {
    return '恢复默认（沿用 $amount）';
  }

  @override
  String budgetOverrideClear(String scope) {
    return '清除$scope单独设置';
  }

  @override
  String budgetOverrideAmountTitle(String scope) {
    return '设置$scope预算';
  }

  @override
  String get budgetCycleNotSet => '未设置';

  @override
  String get commonClear => '清除';

  @override
  String get currencySearchHint => '搜索代码、名称或符号';

  @override
  String get currencySearchEmpty => '没有找到货币';

  @override
  String get currencySearchEmptyDesc => '请尝试输入 ISO 代码或其他名称。';

  @override
  String currencyPickerMeta(String symbol, int digits) {
    return '符号 $symbol · $digits 位小数';
  }

  @override
  String get ledgerBaseCurrency => '账本本位币';

  @override
  String get ledgerBaseCurrencyDesc => '预算、统计和总资产将统一以此货币展示。';

  @override
  String get selectBaseCurrency => '选择账本本位币';

  @override
  String get selectAccountCurrency => '选择账户币种';

  @override
  String get selectRateCurrency => '选择要维护汇率的货币';

  @override
  String get ledgerCurrencyLocked => '这个账本已有财务数据，本位币已锁定。如需其他本位币，请新建账本。';

  @override
  String get ledgerCurrencyLockedShort => '已有财务数据，已锁定';

  @override
  String get ledgerCurrencyChangeTitle => '更改本位币？';

  @override
  String ledgerCurrencyChangeMessage(String code, String name) {
    return '空账本将改用 $code（$name）；现有零余额账户也会一并改为该币种。';
  }

  @override
  String get legacyCurrencySetupTitle => '确认现有金额的币种';

  @override
  String get legacyCurrencySetupDesc =>
      '这是升级前创建的账本。请先确认现有数字原本代表哪种货币，确认后才能添加外币账户和汇率。';

  @override
  String get legacyCurrencyStart => '开始确认';

  @override
  String legacyCurrencyConfirmCurrent(String code) {
    return '现有金额就是 $code';
  }

  @override
  String get legacyCurrencyChooseAnother => '现有金额其实是其他币种';

  @override
  String legacyCurrencyConfirmTitle(String code) {
    return '把现有金额解释为 $code？';
  }

  @override
  String legacyCurrencyConfirmMessage(
    int accounts,
    int entries,
    int rules,
    int budgets,
    String code,
  ) {
    return '将更新 $accounts 个账户、$entries 笔交易、$rules 条周期规则和 $budgets 项预算设置。所有数值保持不变，只把币种标签解释为 $code；确认后不可再次重解释。';
  }

  @override
  String get legacyCurrencyApply => '确认并应用';

  @override
  String legacyCurrencySaved(String code) {
    return '已将现有金额解释为 $code';
  }

  @override
  String accountBalanceCurrencyLabel(String code) {
    return '初始余额（$code）';
  }

  @override
  String get accountCurrencyLocked => '账户已有余额、信用额度或交易记录，币种已锁定。';

  @override
  String get entryCurrencyLockedByRefund => '交易已有退款，原币不可修改。请先处理关联退款。';

  @override
  String get entrySaveValidationFailed => '交易金额、币种或关联数据不完整，请检查后重试。';

  @override
  String get entrySaveStaleDraft => '这笔交易已在别处修改或删除，请返回后重新打开。';

  @override
  String get entrySaveInvalidRefund => '退款数据不完整，请检查退款金额和到账账户后重试。';

  @override
  String get entrySaveRefundExceedsExpense => '退款总额不能超过原支出金额。';

  @override
  String get entrySaveInvalidAttachments => '附件数据异常，请重新添加附件后重试。';

  @override
  String get entrySaveInvalidRememberedRate => '汇率无效，请检查汇率或取消“记住为当日汇率”后重试。';

  @override
  String get entrySaveInvalidScope => '分类或标签不属于当前账本，请重新选择。';

  @override
  String get importValidationFailed => '导入数据的金额、币种或关联关系不完整，未写入任何账目。';

  @override
  String entryConversionRateTrace(String date, String status) {
    return '使用 $date 生效的本地汇率$status';
  }

  @override
  String assetValuationRateTrace(String date, String status) {
    return '资产估值最旧汇率：$date$status';
  }

  @override
  String homeRecurringRatePending(int count) {
    return '$count 条周期记账等待汇率';
  }

  @override
  String homeRecurringRatePendingDesc(String codes) {
    return '缺少 $codes，点按前往处理';
  }

  @override
  String balanceAdjustMissingRate(String code) {
    return '缺少 $code 对本位币的有效汇率，无法生成余额调整交易。';
  }

  @override
  String get currencyRatesTitle => '货币与汇率';

  @override
  String get currencyRatesHelpTitle => '汇率说明';

  @override
  String get currencyRatesOfflineDesc =>
      '汇率保存在本机并由你维护。应用不会联网获取或自动刷新汇率；修改汇率也不会改变已保存交易的历史统计。';

  @override
  String get exchangeRateCurrencies => '外币汇率';

  @override
  String get exchangeRateAdd => '添加汇率';

  @override
  String get exchangeRateEmpty => '还没有外币汇率';

  @override
  String get exchangeRateEmptyDesc => '添加外币后，按日期维护它对账本本位币的汇率。';

  @override
  String exchangeRateEquation(String currency, String rate, String base) {
    return '1 $currency = $rate $base';
  }

  @override
  String get exchangeRateNotSet => '尚未设置汇率';

  @override
  String get creditRepayMissingRateHint =>
      '尚未设置汇率：可直接点上面的「转出金额」填入银行实际扣款金额，也可以先维护汇率。';

  @override
  String exchangeRateDateAndStatus(String date, String status) {
    return '$date · $status';
  }

  @override
  String get exchangeRateStale => '可能已过期';

  @override
  String get exchangeRateNotEffective => '未生效';

  @override
  String exchangeRateFutureCount(int count) {
    return '另有 $count 条未生效';
  }

  @override
  String get exchangeRateSourceManual => '手动维护';

  @override
  String get exchangeRateSourceImported => '导入';

  @override
  String exchangeRateHistory(String currency) {
    return '$currency 汇率历史';
  }

  @override
  String exchangeRateAgainst(String base) {
    return '相对 $base';
  }

  @override
  String get exchangeRateHistoryEmpty => '还没有历史记录';

  @override
  String get exchangeRateHistoryEmptyDesc => '点击右上角加号添加第一条生效汇率。';

  @override
  String get exchangeRateDeleteTitle => '删除这条汇率？';

  @override
  String get exchangeRateDeleteMessage => '已保存交易不会改变，但资产估值或待生成的周期交易之后可能缺少汇率。';

  @override
  String get exchangeRateEffectiveDate => '选择汇率生效日期';

  @override
  String exchangeRateInputTitle(String currency, String base) {
    return '1 $currency 等于多少 $base';
  }

  @override
  String get exchangeRateSaved => '汇率已保存';

  @override
  String get entryCurrencyLabel => '交易币种';

  @override
  String get entryCurrencyPickTitle => '选择交易币种';

  @override
  String get entryOriginalAmountLabel => '原币金额';

  @override
  String get entryAccountAmountExpense => '账户实际扣款';

  @override
  String get entryAccountAmountIncome => '账户实际入账';

  @override
  String get entryLedgerAmountLabel => '计入账本';

  @override
  String get entryTransferOutAmount => '转出金额';

  @override
  String get entryTransferInAmount => '转入金额';

  @override
  String get entryRateLabel => '换算汇率';

  @override
  String entryRateEquation(String source, String rate, String target) {
    return '1 $source = $rate $target';
  }

  @override
  String entryRateEditTitle(String source, String target) {
    return '1 $source 等于多少 $target';
  }

  @override
  String entryMissingRate(String currencies) {
    return '缺少 $currencies 的本地汇率，请填写实际金额或先维护汇率';
  }

  @override
  String get entryRememberRate => '记住为当日汇率';

  @override
  String get entryRememberRateHint => '默认关闭；开启后会把本单折算价保存到当前账本的汇率表。';

  @override
  String get entryConversionSourceRateTable => '已按本地汇率自动换算，可点击金额修改';

  @override
  String get entryConversionSourceManual => '本单金额已手动调整，历史统计将冻结保存值';

  @override
  String entryAmountInputTitle(String label, String currency) {
    return '填写 $label（$currency）';
  }

  @override
  String get refundAccountAmountLabel => '账户实际到账';

  @override
  String get refundBaseAmountLabel => '本位币冲抵额';

  @override
  String get refundCurrencyLockedHint => '退款原币沿用原支出，不可更改。';

  @override
  String get recurringRatePolicyLabel => '跨币种换算';

  @override
  String get recurringRatePolicyLatest => '每次使用最新本地汇率';

  @override
  String get recurringRatePolicyFixed => '固定当前金额';

  @override
  String get recurringMissingRate => '待补汇率';

  @override
  String recurringMissingRateCount(int count) {
    return '有 $count 条规则因缺少汇率等待补记';
  }

  @override
  String get recurringRetryNow => '立即补记';

  @override
  String recurringGeneratedCount(int count) {
    return '已补记 $count 笔交易';
  }

  @override
  String get recurringGenerateFailed => '补记失败，请重试';

  @override
  String assetValuationMissing(int count) {
    return '有 $count 个账户待设置汇率';
  }

  @override
  String assetValuationMissingDesc(String currencies) {
    return '缺少 $currencies 对本位币的汇率，暂不显示不完整的资产总额。';
  }

  @override
  String get assetTrendMissingRate => '还没有可用于折算的历史汇率，设置今天或更早的汇率后显示资产走势。';

  @override
  String assetTrendPartialMissing(String currencies, String months) {
    return '部分月份缺少 $currencies 汇率（$months），这些月份未绘制；补上这些月份或更早的汇率后显示。';
  }

  @override
  String get exchangeRateSetAction => '设置汇率';

  @override
  String baseCurrencyAmountLabel(String currency) {
    return '本位币 $currency';
  }

  @override
  String get importSaveExchangeRates => '保存导入汇率';

  @override
  String get importSaveExchangeRatesHint => '默认关闭；开启后只保存最终纳入交易使用的当日汇率。';

  @override
  String aiTitleSummary(String range) {
    return '$range · 收支汇总';
  }

  @override
  String aiTitleCategoryRanking(String range, String type) {
    return '$range · $type分类排行';
  }

  @override
  String aiTitleTagRanking(String range, String type) {
    return '$range · $type标签排行';
  }

  @override
  String aiTitleTransactions(int count) {
    return '交易明细（$count 笔）';
  }

  @override
  String aiTitleLargestTransactions(
    String range,
    String extreme,
    String type,
    int count,
  ) {
    return '$range · $extreme$type Top $count';
  }

  @override
  String aiTitleTrend(String range, String type) {
    return '$range · $type趋势';
  }

  @override
  String aiTitleCompare(String label) {
    return '$label · 环比与同比';
  }

  @override
  String get aiTitleCreditCards => '信用卡 / 信用账户';

  @override
  String aiTitleBudgetExecution(String period) {
    return '$period · 预算执行';
  }

  @override
  String get aiStatNet => '净额';

  @override
  String get aiStatSpent => '已花';

  @override
  String get aiStatTotalLiabilities => '总负债';

  @override
  String get aiStatLastYearMonthExpense => '去年同月支出';

  @override
  String get aiStatLastMonthIncome => '上月收入';

  @override
  String get aiStatLastYearMonthIncome => '去年同月收入';

  @override
  String get aiHeaderCurrency => '币种';

  @override
  String get aiHeaderBalance => '余额';

  @override
  String get aiHeaderCurrentDebt => '当前欠款';

  @override
  String get aiExtremeMax => '最大';

  @override
  String get aiExtremeMin => '最小';

  @override
  String get aiGranularityMonthly => '按月';

  @override
  String get aiGranularityDaily => '按天';

  @override
  String get aiOverBudget => '已超支';

  @override
  String get aiNoBudgetAttention => '没有超支或接近上限的分类。';

  @override
  String get aiNoAccounts => '当前账本还没有账户。';

  @override
  String get aiNoCreditAccounts => '当前账本没有信用类账户。';

  @override
  String get aiNoBudgetData => '当前账本没有预算数据。';

  @override
  String get aiNoMatchingTransactions => '没有符合条件的交易。';

  @override
  String get aiNoBaseline => '基期为 0，无法计算比例';

  @override
  String aiMonthYearLabel(int year, int month) {
    return '$year 年 $month 月';
  }

  @override
  String aiBudgetPeriodLabel(int year, int month) {
    return '$year 年 $month 月预算期';
  }

  @override
  String get aiSepSemicolon => '；';

  @override
  String get aiSepComma => '，';

  @override
  String get aiSepEnum => '、';

  @override
  String aiSummaryLine(
    String range,
    String income,
    int incomeCount,
    String expense,
    int expenseCount,
    String net,
  ) {
    return '$range 收入 $income（$incomeCount 笔），支出 $expense（$expenseCount 笔），净额 $net。';
  }

  @override
  String aiRankingRowLine(
    String label,
    String amount,
    String percent,
    int count,
  ) {
    return '$label $amount（$percent%，$count 笔）';
  }

  @override
  String aiNoRecords(String range, String type) {
    return '$range 没有$type记录。';
  }

  @override
  String aiNoTagRecords(String range, String type) {
    return '$range 没有带标签的$type记录。';
  }

  @override
  String aiCategoryRankingSummary(String range, String type, String detail) {
    return '$range $type分类排行：$detail';
  }

  @override
  String aiTagRankingSummary(String range, String type, String detail) {
    return '$range $type标签排行：$detail';
  }

  @override
  String aiFoundTransactions(int count, String detail) {
    return '找到 $count 笔交易：$detail';
  }

  @override
  String aiEntryNote(String note) {
    return '（$note）';
  }

  @override
  String aiLargestSummary(
    String range,
    String extreme,
    int count,
    String type,
    String detail,
  ) {
    return '$range $extreme的 $count 笔$type：$detail';
  }

  @override
  String aiTrendSummary(
    String range,
    String type,
    String granularity,
    int count,
    String total,
    String points,
  ) {
    return '$range $type趋势（$granularity，$count 个点，合计 $total）：$points';
  }

  @override
  String aiCompareSummary(
    String label,
    String expense,
    String expenseMom,
    String expenseYoy,
    String income,
    String incomeMom,
    String incomeYoy,
  ) {
    return '$label 支出 $expense（环比 $expenseMom，同比 $expenseYoy）；收入 $income（环比 $incomeMom，同比 $incomeYoy）。';
  }

  @override
  String aiAccountsSummary(int count, String accounts, String total) {
    return '共 $count 个账户：$accounts。$total。';
  }

  @override
  String aiAssetsTotalLine(String amount) {
    return '计入资产的账户合计 $amount';
  }

  @override
  String aiTotalMissingRateLine(String codes) {
    return '合计因缺汇率无法给出（缺 $codes）';
  }

  @override
  String aiMissingRatesNetWorth(String codes, String page) {
    return '有账户缺少汇率（$codes），无法给出总资产与净资产；请先在「$page」补齐。';
  }

  @override
  String aiNetWorthSummary(String assets, String liabilities, String net) {
    return '总资产 $assets，总负债 $liabilities，净资产 $net。';
  }

  @override
  String aiCardDebtLine(String name, String amount) {
    return '$name 当前欠款 $amount';
  }

  @override
  String aiCardAvailableLine(String amount) {
    return '，可用额度 $amount';
  }

  @override
  String aiCardBillLine(String amount) {
    return '，本期账单 $amount';
  }

  @override
  String aiCardDueLine(int day, String due) {
    return '，$day 号还款（$due）';
  }

  @override
  String aiBudgetNotSet(String period, String amount) {
    return '$period 还没有设置预算；本期已支出 $amount。';
  }

  @override
  String aiBudgetAttention(String items) {
    return '需要关注：$items。';
  }

  @override
  String aiBudgetAttentionRow(
    String label,
    String spent,
    String budget,
    String status,
  ) {
    return '$label $spent/$budget（$status）';
  }

  @override
  String aiDailyRemainingLine(String amount) {
    return '，剩余日均 $amount';
  }

  @override
  String aiBudgetSummary(
    String period,
    String budget,
    String spent,
    String remaining,
    String daily,
    String attention,
  ) {
    return '$period 预算 $budget，已花 $spent，剩余 $remaining$daily。$attention';
  }

  @override
  String aiAnswerProvenanceQueried(int count) {
    return '基于账本查询 · $count 次';
  }

  @override
  String get aiAnswerProvenanceNoQuery => '未查询账本';

  @override
  String get aiAnswerProvenanceUnverified => '未查询账本，请勿据此判断账目';

  @override
  String get aiErrRequestTooLarge => '输入或请求内容过长，请精简后重试';

  @override
  String get widgetPreviewFailed => '小组件预览暂时不可用';

  @override
  String get widgetConfigurationFailed => '无法读取此小组件，请返回桌面后重试。';
}
