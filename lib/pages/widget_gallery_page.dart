import 'dart:async';

import 'package:flutter/material.dart';

import '../app/common_widgets.dart';
import '../app/native_widget_preview.dart';
import '../app/veri_fin_scope.dart';
import '../app/widgets/widget_catalog.dart';
import '../app/widgets/widget_service.dart';
import '../l10n/app_localizations.dart';

/// 「我的 → 桌面小组件」：只读模板画廊。
///
/// 预览用原生渲染器绘制当前账本的真实数据（与桌面同一套 RemoteViews）。
/// 页面进入时推一次投影，让预览拿到最新数据；之后不再跟着界面变化重算。
///
/// 布局是**两列瀑布流**：4×2 的收支趋势保留整宽（它是双列宽度的组件），其余
/// 三张按「放入较矮列」排布，添加说明卡补在较矮列的末尾。瀑布流按卡片高度
/// 逐张下排，不再把 2×1 卡片垂直居中到 2×2 卡片旁边。
class WidgetGalleryPage extends StatefulWidget {
  const WidgetGalleryPage({super.key});

  @override
  State<WidgetGalleryPage> createState() => _WidgetGalleryPageState();
}

class _WidgetGalleryPageState extends State<WidgetGalleryPage> {
  bool _pushed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pushed) return;
    _pushed = true;
    unawaited(pushWidgetProjection(VeriFinScope.of(context), force: true));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final bookId = VeriFinScope.of(context).activeBook.id;
    return Scaffold(
      body: SafeArea(
        child: VeriPage(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: <Widget>[
              VeriHeader(
                title: l.widgetGalleryTitle,
                subtitle: l.widgetGallerySubtitle,
                showBack: true,
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  const gutter = 12.0;
                  final columnWidth = (width - gutter) / 2;
                  // 预览按模板真实可见卡片尺寸渲染，再等比放大到展示宽度：
                  // 固定 11sp/48dp 等尺寸不会因为按列宽重排而在大卡片里显得过小。
                  Widget preview(
                    WidgetTemplate template, {
                    required double cardWidth,
                  }) {
                    final sourceWidth = template.defaultWidthDp;
                    final sourceHeight = (sourceWidth / template.aspectRatio)
                        .round();
                    return SizedBox(
                      key: ValueKey<String>('widget_gallery_${template.key}'),
                      width: cardWidth,
                      height: cardWidth / template.aspectRatio,
                      child: FittedBox(
                        fit: BoxFit.fill,
                        child: NativeWidgetPreview(
                          template: template.key,
                          width: sourceWidth,
                          height: sourceHeight,
                          bookId: bookId,
                          semanticLabel: template.name(l),
                        ),
                      ),
                    );
                  }

                  final left = <Widget>[];
                  final right = <Widget>[];
                  var leftHeight = 0.0;
                  var rightHeight = 0.0;
                  // 瀑布流：每张卡片放进当前较矮的一列。卡片高度由比例直接算出，
                  // 不需要额外的布局测量。
                  void place(Widget card, double height) {
                    if (leftHeight <= rightHeight) {
                      left.add(card);
                      leftHeight += height + gutter;
                    } else {
                      right.add(card);
                      rightHeight += height + gutter;
                    }
                  }

                  place(
                    preview(WidgetTemplate.quickEntry, cardWidth: columnWidth),
                    columnWidth / WidgetTemplate.quickEntry.aspectRatio,
                  );
                  place(
                    preview(WidgetTemplate.budget, cardWidth: columnWidth),
                    columnWidth / WidgetTemplate.budget.aspectRatio,
                  );
                  place(
                    preview(WidgetTemplate.netWorth, cardWidth: columnWidth),
                    columnWidth / WidgetTemplate.netWorth.aspectRatio,
                  );
                  // 说明卡没有固定比例，补在较矮列的末尾，不再单独占一整行。
                  (leftHeight <= rightHeight ? left : right).add(
                    const _HowToAddCard(),
                  );

                  Widget column(List<Widget> cards) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (var i = 0; i < cards.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(height: gutter),
                        cards[i],
                      ],
                    ],
                  );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // 4×2 是双列宽度：保留整宽，作为瀑布流上方的独立大卡。
                      preview(WidgetTemplate.trend, cardWidth: width),
                      const SizedBox(height: gutter),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(child: column(left)),
                          const SizedBox(width: gutter),
                          Expanded(child: column(right)),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 收纳添加与配置说明的卡片，作为瀑布流末尾的一块补位内容。
class _HowToAddCard extends StatelessWidget {
  const _HowToAddCard();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return VeriCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l.widgetGalleryShort,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            l.widgetHowToAddDesc,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text(
            l.widgetConfigureHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
