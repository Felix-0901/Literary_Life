import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'fonts.dart';
import 'tokens.dart';
import 'typography.dart';

abstract final class AppTheme {
  static final day = _build(Palette.day, Brightness.light);
  static final night = _build(Palette.night, Brightness.dark);

  static ThemeData _build(Palette colors, Brightness brightness) {
    final type = AppType(colors);
    final isDay = brightness == Brightness.light;
    // 日間的主要按鈕是墨色；夜間改用金色，才不會變成一塊刺眼的白。
    final primary = isDay ? colors.ink : colors.panelGold;
    final onPrimary = isDay ? colors.paper : const Color(0xFF17120E);

    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
      borderRadius: Radii.control,
      borderSide: BorderSide(color: color, width: width),
    );
    final buttonShape = WidgetStatePropertyAll<OutlinedBorder>(
      const RoundedRectangleBorder(borderRadius: Radii.control),
    );
    const buttonSize = WidgetStatePropertyAll(Size(64, minTapTarget));
    const buttonPadding = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Space.x5));

    return ThemeData(
      brightness: brightness,
      fontFamily: sansFamily,
      // 桌面瀏覽器預設會縮小按鈕；維持一致的觸控尺寸。
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      scaffoldBackgroundColor: colors.paper,
      extensions: [colors],
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: colors.wash,
        onPrimaryContainer: colors.ink,
        secondary: colors.goldInk,
        onSecondary: colors.paper,
        secondaryContainer: colors.wash,
        onSecondaryContainer: colors.ink,
        tertiary: colors.gold,
        onTertiary: colors.paper,
        error: colors.seal,
        onError: colors.paper,
        surface: colors.paper,
        onSurface: colors.ink,
        onSurfaceVariant: colors.inkMuted,
        surfaceContainerLowest: colors.paper,
        surfaceContainerLow: colors.surface,
        surfaceContainer: colors.surface,
        surfaceContainerHigh: colors.surface,
        surfaceContainerHighest: colors.wash,
        outline: colors.rule,
        outlineVariant: colors.rule,
        surfaceTint: Colors.transparent,
        inverseSurface: colors.panel,
        onInverseSurface: colors.onPanel,
        inversePrimary: colors.panelGold,
      ),
      textTheme: TextTheme(
        displaySmall: type.display,
        headlineMedium: type.title,
        titleLarge: type.heading,
        titleMedium: type.section,
        bodyLarge: type.body,
        bodyMedium: type.body,
        bodySmall: type.caption,
        labelLarge: type.label,
        labelMedium: type.captionStrong,
        labelSmall: type.kicker,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.paper,
        foregroundColor: colors.ink,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: 56,
        titleTextStyle: type.section,
        iconTheme: IconThemeData(color: colors.ink, size: 22),
        actionsIconTheme: IconThemeData(color: colors.ink, size: 22),
        systemOverlayStyle: (isDay ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
            .copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: colors.paper),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: WidgetStatePropertyAll(type.label),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: WidgetStatePropertyAll(type.label),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled) ? colors.inkFaint : colors.ink,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: colors.rule)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: buttonSize,
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Space.x3)),
          shape: buttonShape,
          textStyle: WidgetStatePropertyAll(type.label),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled) ? colors.inkFaint : colors.goldInk,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size.square(minTapTarget)),
          iconSize: const WidgetStatePropertyAll(22),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colors.surface,
        alignLabelWithHint: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.x4, vertical: Space.x3),
        border: border(colors.rule),
        enabledBorder: border(colors.rule),
        focusedBorder: border(colors.goldInk, 1.5),
        errorBorder: border(colors.seal),
        focusedErrorBorder: border(colors.seal, 1.5),
        hintStyle: type.body.copyWith(color: colors.inkFaint),
        labelStyle: type.body.copyWith(color: colors.inkMuted),
        floatingLabelStyle: type.captionStrong,
        helperStyle: type.caption,
        errorStyle: type.caption.copyWith(color: colors.seal),
        errorMaxLines: 2,
        prefixIconColor: colors.inkFaint,
        suffixIconColor: colors.inkFaint,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.goldInk,
        selectionColor: colors.gold.withValues(alpha: 0.28),
        selectionHandleColor: colors.goldInk,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surface,
        selectedColor: colors.wash,
        side: BorderSide(color: colors.rule),
        shape: const RoundedRectangleBorder(borderRadius: Radii.control),
        labelStyle: type.captionStrong,
        padding: const EdgeInsets.symmetric(horizontal: Space.x2, vertical: Space.x2),
        showCheckmark: false,
        deleteIconColor: colors.inkFaint,
      ),
      dividerTheme: DividerThemeData(color: colors.rule, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        shape: const RoundedRectangleBorder(borderRadius: Radii.panel),
        titleTextStyle: type.section,
        contentTextStyle: type.bodyMuted,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.paper,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radii.sheet)),
        clipBehavior: Clip.antiAlias,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.panel,
        contentTextStyle: type.body.copyWith(color: colors.onPanel, height: 1.5),
        actionTextColor: colors.panelGold,
        shape: const RoundedRectangleBorder(borderRadius: Radii.control),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 600),
        decoration: BoxDecoration(color: colors.panel, borderRadius: Radii.control),
        textStyle: type.caption.copyWith(color: colors.onPanel),
        padding: const EdgeInsets.symmetric(horizontal: Space.x2, vertical: Space.x1),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.gold,
        linearTrackColor: colors.rule,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: colors.ink,
        unselectedLabelColor: colors.inkFaint,
        labelStyle: type.label,
        unselectedLabelStyle: type.label.copyWith(fontWeight: FontWeight.w400),
        indicatorColor: colors.gold,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        dividerColor: colors.rule,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.inkMuted,
        titleTextStyle: type.body,
        subtitleTextStyle: type.caption,
      ),
      popupMenuTheme: PopupMenuThemeData(
        iconColor: colors.inkMuted,
        iconSize: 22,
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.panel,
          side: BorderSide(color: colors.rule),
        ),
        textStyle: type.body,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, minTapTarget)),
          shape: buttonShape,
          side: WidgetStatePropertyAll(BorderSide(color: colors.rule)),
          textStyle: WidgetStatePropertyAll(type.label),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? colors.ink : colors.inkFaint,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? colors.wash : Colors.transparent,
          ),
        ),
      ),
      // 清單列沒有自己的底色，滑過與聚焦時只用很淡的墨色提示。
      hoverColor: colors.ink.withValues(alpha: 0.03),
      focusColor: colors.gold.withValues(alpha: 0.12),
      highlightColor: colors.ink.withValues(alpha: 0.04),
      splashColor: colors.ink.withValues(alpha: 0.05),
    );
  }
}
