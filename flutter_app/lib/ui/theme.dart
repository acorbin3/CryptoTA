import 'package:flutter/material.dart';

import '../chart/painters.dart';

/// The app's colours. Neutral dark surfaces and one calm accent; green and
/// red are kept for price direction only.
const appBackground = Color(0xFF0B0E13);
const appSurface = Color(0xFF151A21);
const appSurfaceHigh = Color(0xFF1D232D);
const appBorder = Color(0xFF2A313C);
const appText = Color(0xFFE8ECF1);
const appTextSecondary = Color(0xFF9AA4B2);
const appAccent = Color(0xFF4C8DFF);

/// Digits of equal width, so a ticking price does not shift sideways.
const tabularFigures = [FontFeature.tabularFigures()];

/// Layouts at least this wide show the market list beside the chart.
const twoPaneMinWidth = 700.0;

/// Below this height (a phone on its side) bars are merged to save room.
const compactMaxHeight = 500.0;

ThemeData buildAppTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: appAccent,
        brightness: Brightness.dark,
      ).copyWith(
        primary: appAccent,
        onPrimary: Colors.white,
        secondary: appAccent,
        surface: appSurface,
        onSurface: appText,
        onSurfaceVariant: appTextSecondary,
        surfaceContainerLowest: appBackground,
        surfaceContainerLow: appSurface,
        surfaceContainer: appSurface,
        surfaceContainerHigh: appSurfaceHigh,
        surfaceContainerHighest: appSurfaceHigh,
        surfaceTint: Colors.transparent,
        outline: appBorder,
        outlineVariant: appBorder,
        error: downColor,
      );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: appBackground,
    dividerColor: appBorder,
    dialogTheme: const DialogThemeData(
      backgroundColor: appSurfaceHigh,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: appSurface,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: appSurfaceHigh,
      surfaceTintColor: Colors.transparent,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: appSurface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: appAccent.withValues(alpha: 0.18),
      height: 60,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected)
              ? appText
              : appTextSecondary,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? appAccent
              : appTextSecondary,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: appSurface,
      indicatorColor: appAccent.withValues(alpha: 0.18),
      selectedIconTheme: const IconThemeData(color: appAccent),
      unselectedIconTheme: const IconThemeData(color: appTextSecondary),
      selectedLabelTextStyle: const TextStyle(
        color: appText,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: const TextStyle(
        color: appTextSecondary,
        fontSize: 12,
      ),
    ),
    // Floating, and lifted clear of the bars at the bottom: a snackbar must
    // not cover (and swallow taps on) the buttons there.
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(0xFFE8ECF1),
      contentTextStyle: TextStyle(color: Color(0xFF12161C), fontSize: 14),
      actionTextColor: Color(0xFF1F5FD1),
      insetPadding: EdgeInsets.fromLTRB(12, 5, 12, 62),
    ),
  );
}

/// A signed percentage on a tinted pill, green or red by its sign.
class ChangeChip extends StatelessWidget {
  final double percent;
  final String? suffix;
  final double fontSize;
  const ChangeChip({
    super.key,
    required this.percent,
    this.suffix,
    this.fontSize = 12.5,
  });

  @override
  Widget build(BuildContext context) {
    final color = percent < 0 ? downColor : upColor;
    final sign = percent >= 0 ? '+' : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$sign${percent.toStringAsFixed(2)}%${suffix == null ? '' : ' $suffix'}',
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          fontFeatures: tabularFigures,
        ),
      ),
    );
  }
}

/// A coin's logo, or its first letter on a disc while there is no image.
class CoinAvatar extends StatelessWidget {
  final String symbol;
  final String? image;
  final double size;
  const CoinAvatar({
    super.key,
    required this.symbol,
    required this.image,
    this.size = 32,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: appSurfaceHigh,
        shape: BoxShape.circle,
      ),
      child: Text(
        symbol.isEmpty ? '?' : symbol[0].toUpperCase(),
        style: TextStyle(
          color: appTextSecondary,
          fontSize: size * 0.45,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final url = image;
    if (url == null) return fallback;
    return Image.network(
      url,
      width: size,
      height: size,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

/// Large amounts in short form: $1.22T, $35.4B, 20.1M.
String formatCompact(double v) {
  final a = v.abs();
  String f(double x, String unit) {
    final s = x >= 100
        ? x.toStringAsFixed(0)
        : (x >= 10 ? x.toStringAsFixed(1) : x.toStringAsFixed(2));
    return '$s$unit';
  }

  if (a >= 1e12) return f(v / 1e12, 'T');
  if (a >= 1e9) return f(v / 1e9, 'B');
  if (a >= 1e6) return f(v / 1e6, 'M');
  if (a >= 1e3) return f(v / 1e3, 'K');
  return v.toStringAsFixed(a >= 1 ? 0 : 2);
}
