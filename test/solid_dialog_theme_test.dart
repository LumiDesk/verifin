import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solid_dialog/solid_dialog.dart';
import 'package:verifin/app/app_theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('主题将设计令牌桥接给 solid_dialog：$brightness', () {
      final theme = buildVeriFinTheme(brightness);
      final dialogTheme = theme.extension<SolidDialogThemeData>();

      expect(dialogTheme, isNotNull);
      expect(dialogTheme!.surfaceColor, veriContentSurfaceColor(brightness));
      expect(
        dialogTheme.borderColor,
        (brightness == Brightness.dark ? Colors.white : veriInk).withValues(
          alpha: 0.06,
        ),
      );
      expect(dialogTheme.infoColor, theme.colorScheme.primary);
      expect(
        dialogTheme.warningColor,
        veriSemanticFor(brightness, veriWarning),
      );
      expect(dialogTheme.dangerColor, veriSemanticFor(brightness, veriExpense));
      expect(
        dialogTheme.inputFillColor,
        brightness == Brightness.dark ? veriSurfaceDark : veriSurfaceAltLight,
      );
      expect(
        dialogTheme.inputBorderColor,
        brightness == Brightness.dark
            ? Colors.white.withValues(alpha: 0.12)
            : veriLine,
      );
      expect(
        dialogTheme.panelBorderRadius,
        BorderRadius.circular(veriRadiusXl),
      );
      expect(
        dialogTheme.actionBorderRadius,
        BorderRadius.circular(veriRadiusMd),
      );
      expect(
        dialogTheme.inputBorderRadius,
        BorderRadius.circular(veriRadiusMd),
      );
      // Package defaults stay in charge of sizing, motion, and typography.
      expect(dialogTheme.maxWidth, isNull);
      expect(dialogTheme.transitionDuration, isNull);
      expect(theme.extension<SolidDialogThemeData>(), same(dialogTheme));
    });
  }
}
