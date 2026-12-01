import 'package:flutter/material.dart';

import '../app/common_widgets.dart';
import '../app/haptics.dart';
import '../l10n/app_localizations.dart';

/// 期间筛选栏：可点的范围胶囊 + 左右步进。
///
/// 交易明细与账户报告共用，保证两页的期间标签、步进触感和禁用状态一致。
/// [showNavigation] 为 false 时（「全部时间」）只显示胶囊；[onPrevious] /
/// [onNext] 为 null 时对应箭头禁用。
class TransactionPeriodBar extends StatelessWidget {
  const TransactionPeriodBar({
    super.key,
    required this.label,
    required this.showNavigation,
    required this.onTap,
    this.onPrevious,
    this.onNext,
  });

  final String label;
  final bool showNavigation;
  final VoidCallback onTap;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pill = FilterPill(label: label, onTap: onTap);
    if (!showNavigation) {
      return pill;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          tooltip: l10n.prevRange,
          onPressed: onPrevious == null
              ? null
              : () {
                  VeriHaptics.tick();
                  onPrevious!();
                },
          icon: const Icon(Icons.chevron_left, size: 18),
        ),
        pill,
        IconButton(
          tooltip: l10n.nextRange,
          onPressed: onNext == null
              ? null
              : () {
                  VeriHaptics.tick();
                  onNext!();
                },
          icon: const Icon(Icons.chevron_right, size: 18),
        ),
      ],
    );
  }
}
