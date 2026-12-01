package top.talyra42.verifin

import top.talyra42.verifin.widget.VeriFinWidgetProvider
import top.talyra42.verifin.widget.WidgetTemplate

/**
 * 四个桌面小组件的 Provider。类名是发布契约，必须与历史版本保持一致。
 */
class QuickEntryWidgetProvider : VeriFinWidgetProvider(WidgetTemplate.QUICK_ENTRY)

class BudgetWidgetProvider : VeriFinWidgetProvider(WidgetTemplate.BUDGET)

class TrendWidgetProvider : VeriFinWidgetProvider(WidgetTemplate.TREND)

class NetWorthWidgetProvider : VeriFinWidgetProvider(WidgetTemplate.NET_WORTH)
