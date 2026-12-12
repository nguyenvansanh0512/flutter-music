import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTheme {
  static final darkTheme = _theme(Brightness.dark);
  static final lightTheme = _theme(Brightness.light);
  static ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
            seedColor: AppColors.primary, brightness: brightness)
        .copyWith(
            primary: dark ? AppColors.highlight : AppColors.button,
            onPrimary: dark ? AppColors.darkBackground : Colors.white,
            surface: dark ? AppColors.surface : Colors.white,
            onSurface: dark ? AppColors.text : const Color(0xff191824),
            onSurfaceVariant: dark ? AppColors.grey : const Color(0xff626176),
            surfaceContainerHighest:
                dark ? AppColors.elevated : const Color(0xffECEAF4),
            outlineVariant: dark ? AppColors.border : const Color(0xffDEDCE9),
            error: dark ? AppColors.error : const Color(0xffB42336));
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    final theme = ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: scheme,
        primaryColor: AppColors.primary,
        scaffoldBackgroundColor:
            dark ? AppColors.darkBackground : AppColors.lightBackground,
        fontFamily: 'Inter',
        fontFamilyFallback: const ['Segoe UI', 'Arial', 'sans-serif'],
        visualDensity: VisualDensity.standard,
        splashFactory: InkSparkle.splashFactory,
        appBarTheme: AppBarTheme(
            backgroundColor:
                dark ? AppColors.darkBackground : AppColors.lightBackground,
            foregroundColor: scheme.onSurface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            centerTitle: false,
            toolbarHeight: 72,
            titleTextStyle: TextStyle(
                fontFamily: 'Inter',
                color: scheme.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w700)),
        iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),
        iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(
                minimumSize: const Size(48, 48),
                shape: shape,
                foregroundColor: scheme.onSurfaceVariant,
                focusColor: scheme.primary.withValues(alpha: .18))),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.button,
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                shape: shape,
                textStyle: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w600))),
        elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.button,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(48, 48),
                shape: shape)),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                shape: shape,
                side: BorderSide(color: scheme.outlineVariant),
                foregroundColor: scheme.onSurface,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14))),
        textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                shape: shape,
                foregroundColor: scheme.primary)),
        cardTheme: CardThemeData(
            color: scheme.surface,
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: shape,
            surfaceTintColor: Colors.transparent),
        inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: scheme.surfaceContainerHighest,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            hintStyle: TextStyle(color: scheme.onSurfaceVariant),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: scheme.primary, width: 1.5))),
        chipTheme: ChipThemeData(backgroundColor: scheme.surface, selectedColor: scheme.primary.withValues(alpha: .18), side: BorderSide.none, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)), labelStyle: TextStyle(color: scheme.onSurface, fontFamily: 'Inter', fontSize: 13)),
        dialogTheme: DialogThemeData(backgroundColor: scheme.surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
        bottomSheetTheme: BottomSheetThemeData(backgroundColor: scheme.surface, showDragHandle: true, surfaceTintColor: Colors.transparent, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
        popupMenuTheme: PopupMenuThemeData(color: scheme.surfaceContainerHighest, shape: shape, surfaceTintColor: Colors.transparent),
        snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: scheme.surfaceContainerHighest, contentTextStyle: TextStyle(color: scheme.onSurface, fontFamily: 'Inter'), shape: shape),
        sliderTheme: SliderThemeData(activeTrackColor: scheme.primary, inactiveTrackColor: scheme.outlineVariant, thumbColor: scheme.primary, trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5), overlayShape: const RoundSliderOverlayShape(overlayRadius: 16)),
        dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1, thickness: .5),
        listTileTheme: ListTileThemeData(contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), shape: shape, iconColor: scheme.onSurfaceVariant, titleTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 14, color: scheme.onSurface, fontWeight: FontWeight.w600), subtitleTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 12, color: scheme.onSurfaceVariant, height: 1.5)),
        scrollbarTheme: ScrollbarThemeData(radius: const Radius.circular(6), thickness: const WidgetStatePropertyAll(5), thumbColor: WidgetStatePropertyAll(scheme.onSurfaceVariant.withValues(alpha: .25))),
        navigationBarTheme: NavigationBarThemeData(backgroundColor: scheme.surface, indicatorColor: scheme.primary.withValues(alpha: .18), elevation: 0, height: 72, labelTextStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Inter', fontSize: 10, color: scheme.onSurfaceVariant))));
    return theme.copyWith(
        textTheme: theme.textTheme.copyWith(
            displayLarge: TextStyle(
                fontFamily: 'Inter',
                fontSize: 60,
                fontWeight: FontWeight.w800,
                letterSpacing: -2.5,
                height: 1.06,
                color: scheme.onSurface),
            displayMedium: TextStyle(
                fontFamily: 'Inter',
                fontSize: 44,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.5,
                height: 1.12,
                color: scheme.onSurface),
            headlineLarge: TextStyle(
                fontFamily: 'Inter',
                fontSize: 32,
                fontWeight: FontWeight.w700,
                letterSpacing: -.8,
                color: scheme.onSurface),
            headlineSmall: TextStyle(
                fontFamily: 'Inter',
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -.5,
                color: scheme.onSurface),
            titleLarge: TextStyle(
                fontFamily: 'Inter',
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -.4,
                color: scheme.onSurface),
            bodyMedium: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                height: 1.6,
                color: scheme.onSurface),
            bodySmall: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                height: 1.5,
                color: scheme.onSurfaceVariant)));
  }
}
