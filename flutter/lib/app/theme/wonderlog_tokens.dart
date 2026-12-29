import 'package:flutter/material.dart';

abstract final class WonderlogSpacing {
  static const double xSmall = 8;
  static const double small = 12;
  static const double medium = 16;
  static const double large = 24;
  static const double xLarge = 32;
}

abstract final class WonderlogRadii {
  static const double small = 12;
  static const double card = 20;
  static const double container = 28;
}

abstract final class WonderlogLayout {
  static const double minInteractiveSize = 48;
  static const double maxContentWidth = 1180;
  static const double railBreakpoint = 840;
}

/// Editorial journal accents are scoped to Home; other screens keep their
/// existing Material palette. Each paper/ink pair also has a dark variant.
abstract final class WonderlogJournalStyle {
  static Color paper(BuildContext context) => _dark(context)
      ? const Color(0xFF202D2C)
      : const Color(0xFFF9F2E3);

  static Color ink(BuildContext context) => _dark(context)
      ? const Color(0xFFD4EEE6)
      : const Color(0xFF174E4B);

  static Color accent(BuildContext context) => _dark(context)
      ? const Color(0xFFFFB4A7)
      : const Color(0xFF99352E);

  static Color onAccent(BuildContext context) => _dark(context)
      ? const Color(0xFF4F100C)
      : Colors.white;

  static TextStyle? heading(BuildContext context, TextStyle? base) =>
      base?.copyWith(
        color: ink(context),
        fontFamily: 'serif',
        fontWeight: FontWeight.w700,
      );

  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
}

abstract final class WonderlogColors {
  static const seed = Color(0xFFE85D75);
  static const accent = Color(0xFF7C5CE5);
}
