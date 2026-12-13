import 'package:material_ui/material_ui.dart';

/// Design tokens: docs/ui/panel_architecture.md §4 and docs/ui/design_system.md.
abstract final class AppColors {
  // Crimson brand. Green (`success`) is reserved for small receivable/positive indicators only.
  static const primary = Color(0xFFC8102E);
  static const primaryDark = Color(0xFF990B22);
  static const primaryDeep = Color(0xFF7F091C);
  static const primaryLight = Color(0xFFFFF1F2);
  static const due = Color(0xFFDC2626);
  static const warning = Color(0xFFD97706);
  static const success = Color(0xFF16A34A);
  static const info = Color(0xFF0284C7);
  static const background = Color(0xFFF8FAFC);
  static const surface = Colors.white;
  static const surfaceAlt = Color(0xFFF1F5F9);
  static const outline = Color(0xFFE2E8F0);
  static const text = Color(0xFF0F172A);
  static const textMuted = Color(0xFF64748B);
}

abstract final class AppSpacing {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class AppRadius {
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const header = 28.0;
}

abstract final class AppElevation {
  static const none = 0.0;
  static const low = 1.0;
  static const medium = 3.0;
  static const high = 6.0;
}

/// Soft elevation shadows used only for primary summary cards and floating controls.
abstract final class AppShadows {
  static const soft = [
    BoxShadow(color: Color(0x140F172A), blurRadius: 24, offset: Offset(0, 10)),
  ];
}

/// Type helpers. Money uses tabular figures so amounts line up in lists and cards.
abstract final class AppTypography {
  static const tabular = [FontFeature.tabularFigures()];

  static TextStyle? money(TextStyle? base) =>
      base?.copyWith(fontFeatures: tabular, fontWeight: FontWeight.w700);
}

abstract final class AppIconSize {
  static const s = 18.0;
  static const m = 24.0;
  static const l = 32.0;
  static const xl = 56.0;
}

/// Motion tokens: micro-interactions 150–250 ms, larger transitions 250–400 ms.
abstract final class AppMotion {
  static const fast = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 350);
  static const stagger = Duration(milliseconds: 40);
  static const standard = Curves.easeOutCubic;
  static const emphasized = Curves.easeInOutCubic;

  /// True when the platform asks for reduced motion; animations then jump to their end state.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Width breakpoints (Material 3 window size classes).
abstract final class AppBreakpoints {
  static const medium = 600.0;
  static const expanded = 840.0;
  static const large = 1200.0;
  static const maxContentWidth = 1080.0;
}

const _bangla = ['Noto Sans Bengali'];

/// Fade + slight upward slide for every pushed route (replaces the platform default).
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (AppMotion.reduced(context)) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: AppMotion.standard,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.03),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

ThemeData buildAppTheme() {
  final radius = BorderRadius.circular(14);
  final cardRadius = BorderRadius.circular(AppRadius.l);
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    primary: AppColors.primary,
    error: AppColors.due,
    surface: AppColors.surface,
    // Pin neutral containers so the seed never tints surfaces.
    surfaceContainerLowest: AppColors.surface,
    surfaceContainerLow: AppColors.background,
    surfaceContainer: AppColors.surfaceAlt,
    surfaceContainerHigh: AppColors.surfaceAlt,
    surfaceContainerHighest: AppColors.outline,
    primaryContainer: AppColors.primaryLight,
    onPrimaryContainer: AppColors.primaryDark,
    outline: AppColors.outline,
    outlineVariant: AppColors.outline,
  );
  const buttonText = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    fontFamilyFallback: _bangla,
  );
  return ThemeData(
    // Bundled (pubspec fonts); Latin text still uses the platform font, Bangla glyphs fall back to Noto.
    fontFamilyFallback: _bangla,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    hoverColor: AppColors.primary.withValues(alpha: 0.04),
    splashColor: AppColors.primary.withValues(alpha: 0.08),
    highlightColor: AppColors.primary.withValues(alpha: 0.06),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: AppPageTransitionsBuilder(),
        TargetPlatform.iOS: AppPageTransitionsBuilder(),
        TargetPlatform.linux: AppPageTransitionsBuilder(),
        TargetPlatform.macOS: AppPageTransitionsBuilder(),
        TargetPlatform.windows: AppPageTransitionsBuilder(),
        TargetPlatform.fuchsia: AppPageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: AppElevation.none,
      scrolledUnderElevation: AppElevation.medium,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: Colors.white,
        fontFamilyFallback: _bangla,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.primaryLight,
      surfaceTintColor: Colors.transparent,
      elevation: AppElevation.medium,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontFamilyFallback: _bangla,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? AppColors.primaryDark
              : AppColors.textMuted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? AppColors.primaryDark
              : AppColors.textMuted,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.primaryLight,
      selectedIconTheme: const IconThemeData(color: AppColors.primaryDark),
      unselectedIconTheme: const IconThemeData(color: AppColors.textMuted),
      selectedLabelTextStyle: const TextStyle(
        color: AppColors.primaryDark,
        fontWeight: FontWeight.w700,
        fontFamilyFallback: _bangla,
      ),
      unselectedLabelTextStyle: const TextStyle(
        color: AppColors.textMuted,
        fontFamilyFallback: _bangla,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(borderRadius: radius),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: AppColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: const BorderSide(color: AppColors.outline),
        textStyle: buttonText.copyWith(fontWeight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(fontFamilyFallback: _bangla),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      extendedTextStyle: buttonText,
    ),
    cardTheme: CardThemeData(
      elevation: AppElevation.none,
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      shape: RoundedRectangleBorder(
        borderRadius: cardRadius,
        side: const BorderSide(color: AppColors.outline),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: AppColors.primary,
      contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.l),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      side: const BorderSide(color: AppColors.outline),
      // M3 chips use this style as-is (no merge), so it must carry colour and size.
      labelStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppColors.text,
        fontFamilyFallback: _bangla,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.outline, space: 1),
  );
}
