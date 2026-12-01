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
                  final wide = constraints.maxWidth;
                  // 统一放大倍数：所有模板从真实卡片尺寸等比放大，文字/按钮不会
                  // 像按列宽直接渲染那样显得过小，也不会出现格子外的透明边距。
                  final scale = wide / WidgetTemplate.trend.defaultWidthDp;
                  int widthFor(WidgetTemplate template) =>
                      (template.defaultWidthDp * scale).round();
                  int heightFor(WidgetTemplate template, int width) =>
                      (width / template.aspectRatio).round().clamp(56, 400);
                  Widget preview(WidgetTemplate template, int w) {
                    final height = heightFor(template, w);
                    final sourceWidth = template.defaultWidthDp;
                    final sourceHeight = heightFor(template, sourceWidth);
                    return SizedBox(
                      key: ValueKey('widget_gallery_${template.key}'),
                      width: w.toDouble(),
                      height: height.toDouble(),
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

                  final cardWidth = widthFor(WidgetTemplate.quickEntry);
                  return Column(
                    children: <Widget>[
                      // 整宽的 4×2 在最上面；下面按真实卡片比例排布。
                      preview(WidgetTemplate.trend, wide.round()),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          preview(WidgetTemplate.quickEntry, cardWidth),
                          const SizedBox(width: 12),
                          preview(WidgetTemplate.budget, cardWidth),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          preview(WidgetTemplate.netWorth, cardWidth),
                          const SizedBox(width: 12),
                          const Expanded(child: _HowToAddCard()),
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

/// 收纳添加与配置说明的卡片，同时填补末行右侧的空位。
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
