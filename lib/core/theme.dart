import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_typography.dart';

class AppConstants {
  static const String appName = 'Mehta Restaurant';
  static const String brandSince = 'Since 1955';
  static const String brandTagline = 'Since 1955 • Pure Veg Restaurant & Sweets';
  static const String logoAssetPath = 'assets/images/Mehta_restaurant-logo-2.png';
  static const String currencySymbol = '₹';
  static const String defaultFloor = 'Ground Floor • Main Hall';
  static const int totalTables = 10;
  static const int tableCapacity = 6;
}

class AppColors {
  // Extracted Logo & Heritage Brand Primitives
  static const Color maroon = Color(0xFF7B1B1A); // Primary Maroon (Theme & Header)
  static const Color richMaroon = Color(0xFF7D1C1A);
  static const Color roastedUmber = Color(0xFF702B1F);
  static const Color maroonLogo = Color(0xFF7C1F1C); // Extracted Logo Primary Maroon
  static const Color maroonDeep = Color(0xFF4E1212); // Deep Tandoor Maroon / Pressed & Dark Sidebar
  static const Color maroonShadow = Color(0xFF6F1717); // Deep Maroon Shadow
  static const Color bronzeGold = Color(0xFFC68949); // Burnished Bronze Gold (Logo)
  static const Color gold = Color(0xFFF2C14E); // Turmeric Gold (Accent Light / Primary Dark)
  static const Color goldHighlight = Color(0xFFEECE85); // Highlight Light Gold (Logo)
  static const Color terracotta = Color(0xFFBA4E2A); // Secondary Light
  static const Color terracottaDark = Color(0xFFDE8A4E); // Secondary Dark
  static const Color spicedCopper = Color(0xFFAD5C2F); // Terracotta / Spiced Copper (Logo)
  static const Color warmRust = Color(0xFF893323); // Warm Brick / Rust
  static const Color warmUmber = Color(0xFF755034); // Warm Umber
  static const Color espressoBorder = Color(0xFF4B3625); // Dark Espresso Border / Ink
  static const Color cream = Color(0xFFFAF6EE); // Heritage Cream Background
  static const Color sand = Color(0xFFE8DFCF); // Sand Border
  static const Color ink = Color(0xFF2E2A27); // Warm Ink Text
  static const Color warmGray = Color(0xFF5F564E); // Warm Gray Secondary Text
  static const Color night = Color(0xFF1C0F0E); // Dark Mode Background
  static const Color nightSurface = Color(0xFF2A1715); // Dark Mode Surface
  static const Color nightElevated = Color(0xFF351E1B); // Dark Mode Elevated Surface
  static const Color parchment = Color(0xFFF5ECE0); // Dark Mode Primary Text
  static const Color parchmentSecondary = Color(0xFFCDBFAE); // Dark Mode Secondary Text

  // Primary & Secondary Semantic Aliases
  static const Color primary = maroon;
  static const Color primaryDark = maroonDeep;
  static const Color primaryLight = Color(0xFFF9ECEB); // Soft Maroon Wash
  static const Color secondary = terracotta;
  static const Color secondaryDark = maroonDeep;
  static const Color accent = gold;
  static const Color accentLight = Color(0xFFFFF8E6);

  // Main Backgrounds & Surfaces
  static const Color background = cream;
  static const Color surface = Color(0xFFFFFDF8); // Warm Parchment Surface
  static const Color surfaceCard = Color(0xFFFFFDF8);
  static const Color surfaceSecondary = Color(0xFFF3ECE0); // Warm Sand Tint

  // Navigation (Heritage Tandoor Maroon Sidebar)
  static const Color navBg = Color(0xFF402624);
  static const Color navBgDarker = Color(0xFF311D1C);
  static const Color navActiveBg = Color(0xFFA33F2D);

  // Text
  static const Color textPrimary = ink;
  static const Color textSecondary = warmGray;
  static const Color textMuted = Color(0xFF8C8177);
  static const Color textOnDark = parchment;

  // Borders
  static const Color border = sand;
  static const Color borderStrong = Color(0xFFD6C8B2);
  static const Color borderSubtle = Color(0xFFF2ECE1);

  // Financial & Semantic Status Colors
  static const Color income = Color(0xFF1F7A4D);
  static const Color incomeDark = Color(0xFF4CC38A);
  static const Color expense = Color(0xFFB3261E);
  static const Color expenseDark = Color(0xFFF28B82);

  // Payment Method Colors
  static const Color paymentCash = Color(0xFF9A6B00);
  static const Color paymentCashDark = gold;
  static const Color paymentUpi = Color(0xFF0F766E);
  static const Color paymentUpiDark = Color(0xFF3BD1C0);
  static const Color paymentCard = Color(0xFF2A6FA8);
  static const Color paymentCardDark = Color(0xFF7FB5E6);
  static const Color paymentBank = Color(0xFF5B4B8A);
  static const Color paymentBankDark = Color(0xFFB7A4F2);

  // Semantic Status Colors (Consistent Across Floor, Orders, Ledger & Payroll)
  static const Color statusAvailable = income;
  static const Color statusAvailableBg = Color(0xFFE8F5EE);
  static const Color statusOccupied = expense;
  static const Color statusOccupiedBg = Color(0xFFFCECEC);
  static const Color statusBilling = Color(0xFF9A6B00);
  static const Color statusBillingBg = Color(0xFFFFF8E6);
  static const Color statusCleaning = paymentCard;
  static const Color statusCleaningBg = Color(0xFFECF4FB);
  static const Color statusKOT = paymentCard;
  static const Color statusKOTBg = Color(0xFFECF4FB);

  // Dark Mode Palette
  static const Color darkBackground = night;
  static const Color darkCard = nightSurface;
  static const Color darkSurface = nightElevated;
  static const Color darkBorder = maroonDeep;
  static const Color darkBorderStrong = maroon;
  static const Color darkBorderSubtle = Color(0xFF361D1A);
  static const Color darkTextPrimary = parchment;
  static const Color darkTextSecondary = parchmentSecondary;

  // Context-Aware Dynamic Colors
  static bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;
  static Color dynamicBg(BuildContext context) => isDark(context) ? darkBackground : background;
  static Color dynamicCard(BuildContext context) => isDark(context) ? darkCard : surfaceCard;
  static Color dynamicBorder(BuildContext context) => isDark(context) ? darkBorder : border;
  static Color dynamicText(BuildContext context) => isDark(context) ? darkTextPrimary : textPrimary;
  static Color dynamicTextMuted(BuildContext context) => isDark(context) ? darkTextSecondary : textSecondary;
  static Color dynamicPrimary(BuildContext context) => isDark(context) ? gold : maroon;
  static Color dynamicSecondary(BuildContext context) => isDark(context) ? terracottaDark : terracotta;
  static Color dynamicIncome(BuildContext context) => isDark(context) ? incomeDark : income;
  static Color dynamicExpense(BuildContext context) => isDark(context) ? expenseDark : expense;
  static Color dynamicStatusAvailBg(BuildContext context) => isDark(context) ? const Color(0xFF143624) : statusAvailableBg;
  static Color dynamicStatusOccBg(BuildContext context) => isDark(context) ? const Color(0xFF441816) : statusOccupiedBg;
  static Color dynamicStatusBillBg(BuildContext context) => isDark(context) ? const Color(0xFF3E2B07) : statusBillingBg;
  static Color dynamicStatusCleanBg(BuildContext context) => isDark(context) ? const Color(0xFF132D45) : statusCleaningBg;
}

// --- RIVERPOD THEME MODE STATE NOTIFIER ---
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.light;

  void toggleTheme() {
    state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
  }

  void setTheme(ThemeMode mode) {
    state = mode;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class AppTheme {
  // LIGHT HERITAGE THEME (Cream + Tandoor Maroon + Burnished Gold)
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      fontFamily: AppTypography.body,
      textTheme: AppTypography.theme,
      primaryTextTheme: AppTypography.theme,
      focusColor: AppColors.gold.withValues(alpha: 0.22),
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.maroon,
        primary: AppColors.maroon,
        onPrimary: Colors.white,
        secondary: AppColors.terracotta,
        onSecondary: Colors.white,
        tertiary: AppColors.bronzeGold,
        surface: AppColors.surface,
        onSurface: AppColors.ink,
        error: AppColors.expense,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: AppColors.background,
      cardColor: AppColors.surfaceCard,
      dividerColor: AppColors.border,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.maroon,
        foregroundColor: AppColors.parchment,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 1,
        iconTheme: IconThemeData(color: AppColors.parchment),
        titleTextStyle: TextStyle(
          color: AppColors.parchment,
          fontFamily: AppTypography.display,
          fontSize: 17,
          fontWeight: FontWeight.normal,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surfaceCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.maroon,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.maroon,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          side: const BorderSide(color: AppColors.borderStrong, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surfaceSecondary,
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.gold, width: 2),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: AppColors.surface,
        selectedIconTheme: const IconThemeData(color: Colors.white),
        unselectedIconTheme: const IconThemeData(color: AppColors.warmGray),
        indicatorColor: AppColors.maroon,
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        selectedLabelTextStyle: const TextStyle(color: AppColors.maroon, fontWeight: FontWeight.bold, fontSize: 13),
        unselectedLabelTextStyle: const TextStyle(color: AppColors.warmGray, fontWeight: FontWeight.w500, fontSize: 13),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primaryLight,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AppColors.maroon);
          }
          return const IconThemeData(color: AppColors.warmGray);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(color: AppColors.maroon, fontWeight: FontWeight.bold, fontSize: 12);
          }
          return const TextStyle(color: AppColors.warmGray, fontWeight: FontWeight.w500, fontSize: 12);
        }),
      ),
    );
  }

  // DARK HERITAGE THEME (Deep Espresso Night + Turmeric Gold + Maroon Accent)
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      fontFamily: AppTypography.body,
      textTheme: AppTypography.theme,
      primaryTextTheme: AppTypography.theme,
      focusColor: AppColors.gold.withValues(alpha: 0.22),
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.gold,
        primary: AppColors.gold,
        onPrimary: AppColors.night,
        secondary: AppColors.terracottaDark,
        onSecondary: AppColors.night,
        tertiary: AppColors.bronzeGold,
        surface: AppColors.darkCard,
        onSurface: AppColors.parchment,
        error: AppColors.expenseDark,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: AppColors.darkBackground,
      cardColor: AppColors.darkCard,
      dividerColor: AppColors.darkBorder,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.maroonDeep,
        foregroundColor: AppColors.parchment,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 1,
        iconTheme: IconThemeData(color: AppColors.parchment),
        titleTextStyle: TextStyle(
          color: AppColors.parchment,
          fontFamily: AppTypography.display,
          fontSize: 17,
          fontWeight: FontWeight.normal,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.darkBorder, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.gold,
          foregroundColor: AppColors.night,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.gold,
          foregroundColor: AppColors.night,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.parchment,
          side: const BorderSide(color: AppColors.darkBorder, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.nightElevated,
        side: const BorderSide(color: AppColors.darkBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.parchment),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.nightElevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.gold, width: 2),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: AppColors.darkCard,
        selectedIconTheme: const IconThemeData(color: AppColors.night),
        unselectedIconTheme: const IconThemeData(color: AppColors.parchmentSecondary),
        indicatorColor: AppColors.gold,
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        selectedLabelTextStyle: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.bold, fontSize: 13),
        unselectedLabelTextStyle: const TextStyle(color: AppColors.parchmentSecondary, fontWeight: FontWeight.w500, fontSize: 13),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.darkCard,
        indicatorColor: AppColors.maroonDeep,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AppColors.gold);
          }
          return const IconThemeData(color: AppColors.parchmentSecondary);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(color: AppColors.gold, fontWeight: FontWeight.bold, fontSize: 12);
          }
          return const TextStyle(color: AppColors.parchmentSecondary, fontWeight: FontWeight.w500, fontSize: 12);
        }),
      ),
    );
  }
}
