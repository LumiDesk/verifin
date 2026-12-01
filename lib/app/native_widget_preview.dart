import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'platform_bridge.dart';
import 'widgets/widget_catalog.dart';
import '../l10n/app_localizations.dart';

/// Displays the actual Glance composition. Draft changes only render pixels;
/// they never write the widget instance preferences.
class NativeWidgetPreview extends StatefulWidget {
  const NativeWidgetPreview({
    super.key,
    required this.template,
    required this.width,
    required this.height,
    this.widgetId = 0,
    this.bookId = '',
    this.appearance = WidgetAppearance.system,
    this.surface = 'default',
    this.opacity = 100,
    this.accent = 'royal',
    this.hideAmounts = false,
    this.trendDays = 30,
    this.budgetMetric = 'remaining',
    this.backgroundImage = '',
    this.sample = false,
    required this.semanticLabel,
  });
  final String template;
  final int width;
  final int height;
  final int widgetId;
  final String bookId;
  final WidgetAppearance appearance;
  final String surface;
  final int opacity;
  final String accent;
  final bool hideAmounts;
  final int trendDays;
  final String budgetMetric;
  final String backgroundImage;
  final bool sample;
  final String semanticLabel;
  @override
  State<NativeWidgetPreview> createState() => _NativeWidgetPreviewState();
}

class _NativeWidgetPreviewState extends State<NativeWidgetPreview> {
  Uint8List? _bytes;
  Object? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(NativeWidgetPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.template != widget.template ||
        oldWidget.widgetId != widget.widgetId ||
        oldWidget.width != widget.width ||
        oldWidget.height != widget.height ||
        oldWidget.bookId != widget.bookId ||
        oldWidget.appearance != widget.appearance ||
        oldWidget.surface != widget.surface ||
        oldWidget.opacity != widget.opacity ||
        oldWidget.accent != widget.accent ||
        oldWidget.hideAmounts != widget.hideAmounts ||
        oldWidget.trendDays != widget.trendDays ||
        oldWidget.budgetMetric != widget.budgetMetric ||
        oldWidget.backgroundImage != widget.backgroundImage ||
        oldWidget.sample != widget.sample) {
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final bytes = await AppWidgetBridge.renderPreview(
        template: widget.template,
        widthDp: widget.width,
        heightDp: widget.height,
        widgetId: widget.widgetId,
        bookId: widget.bookId,
        appearance: widget.appearance.key,
        surface: widget.surface,
        opacity: widget.opacity,
        accent: widget.accent,
        hideAmounts: widget.hideAmounts,
        trendDays: widget.trendDays,
        budgetMetric: widget.budgetMetric,
        backgroundImage: widget.backgroundImage,
        sample: widget.sample,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _bytes = bytes;
        _error = bytes == null ? StateError('preview unavailable') : null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width.toDouble(),
    height: widget.height.toDouble(),
    child: Semantics(
      label: widget.semanticLabel,
      image: true,
      child: _bytes != null
          ? Image.memory(
              _bytes!,
              key: ValueKey('native_widget_preview_${widget.template}'),
              width: widget.width.toDouble(),
              height: widget.height.toDouble(),
              filterQuality: FilterQuality.high,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            )
          : _error != null
          ? Center(
              child: Text(AppLocalizations.of(context).widgetPreviewFailed),
            )
          : const Center(child: CircularProgressIndicator()),
    ),
  );
}
