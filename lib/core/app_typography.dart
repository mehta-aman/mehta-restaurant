import 'package:flutter/material.dart';

abstract final class AppTypography {
  static const body = 'Hind';
  static const display = 'Tiro Hindi';

  static const section = TextStyle(
    fontFamily: display,
    fontSize: 17,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
    height: 1.35,
  );

  static TextStyle page(bool compact) =>
      section.copyWith(fontSize: compact ? 19 : 22);

  static TextStyle _body(double size, [FontWeight weight = FontWeight.w400]) =>
      TextStyle(
        fontFamily: body,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: 0,
        height: 1.4,
      );

  static final theme = TextTheme(
    displayLarge: section.copyWith(fontSize: 32),
    displayMedium: section.copyWith(fontSize: 28),
    displaySmall: section.copyWith(fontSize: 26),
    headlineLarge: section.copyWith(fontSize: 24),
    headlineMedium: page(false),
    headlineSmall: page(true),
    titleLarge: section,
    titleMedium: _body(15, FontWeight.w600),
    titleSmall: _body(14, FontWeight.w500),
    bodyLarge: _body(14),
    bodyMedium: _body(13),
    bodySmall: _body(12),
    labelLarge: _body(13, FontWeight.w600),
    labelMedium: _body(12, FontWeight.w500),
    labelSmall: _body(11, FontWeight.w500),
  );
}
