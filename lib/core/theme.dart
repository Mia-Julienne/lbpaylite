import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

abstract final class AppTheme {
  static final ThemeData light = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppTokens.primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppTokens.primary,
      onPrimary: AppTokens.background,
      secondary: AppTokens.accent,
      onSecondary: AppTokens.background,
      surface: AppTokens.background,
      onSurface: AppTokens.text,
    ),
    scaffoldBackgroundColor: AppTokens.background,
    canvasColor: AppTokens.background,
    textTheme: const TextTheme(
      displayLarge: AppTokens.t32bold,
      displayMedium: AppTokens.t28bold,
      displaySmall: AppTokens.t24bold,
      headlineLarge: AppTokens.t24bold,
      headlineMedium: AppTokens.t22bold,
      headlineSmall: AppTokens.t20bold,
      titleLarge: AppTokens.t20bold,
      titleMedium: AppTokens.t18bold,
      titleSmall: AppTokens.t16medium,
      bodyLarge: AppTokens.body,
      bodyMedium: AppTokens.t14,
      bodySmall: AppTokens.t12,
      labelLarge: AppTokens.action,
      labelMedium: AppTokens.t12bold,
      labelSmall: AppTokens.t12,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppTokens.background,
      foregroundColor: AppTokens.text,
      titleTextStyle: AppTokens.t20bold,
    ),
  );
}
