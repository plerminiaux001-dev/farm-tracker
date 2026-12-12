import 'package:material_ui/material_ui.dart';

import '../widgets/lov_barn_quilt.dart';

class LovTheme {
  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: LovColors.brightLeaf,
      onPrimary: Color(0xFF052E16),
      primaryContainer: LovColors.forestGreen,
      onPrimaryContainer: Color(0xFFDCFCE7),
      secondary: LovColors.harvestGold,
      onSecondary: Color(0xFF271700),
      surface: LovColors.darkCard,
      onSurface: Color(0xFFF3F6F4),
      outline: LovColors.darkBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: LovColors.darkBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: LovColors.darkBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: LovColors.darkCard,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: LovColors.darkBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: LovColors.darkCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: LovColors.darkBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: LovColors.darkInput,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: LovColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: LovColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: LovColors.brightLeaf, width: 1.5),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: LovColors.darkCard,
        indicatorColor: LovColors.forestGreen,
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: LovColors.darkBg,
        indicatorColor: LovColors.forestGreen,
      ),
      dividerTheme: const DividerThemeData(color: LovColors.darkBorder),
    );
  }

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: LovColors.forestGreen,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFD4EFE0),
      onPrimaryContainer: Color(0xFF073B1E),
      secondary: LovColors.harvestGold,
      onSecondary: Color(0xFF271700),
      secondaryContainer: Color(0xFFFEF0D1),
      onSecondaryContainer: Color(0xFF4A2B00),
      surface: LovColors.lightCard,
      onSurface: Color(0xFF142119),
      surfaceContainerHighest: Color(0xFFE8E3D6),
      outline: LovColors.lightBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: LovColors.lightBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: LovColors.lightBg,
        foregroundColor: Color(0xFF142119),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: LovColors.lightCard,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: LovColors.lightBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: LovColors.lightCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: LovColors.lightBorder),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: LovColors.forestGreen,
        foregroundColor: Colors.white,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: LovColors.lightInput,
        selectedColor: const Color(0xFFD4EFE0),
        side: const BorderSide(color: LovColors.lightBorder),
        labelStyle: const TextStyle(color: Color(0xFF142119)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: LovColors.lightInput,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: LovColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: LovColors.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: LovColors.forestGreen, width: 1.5),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: LovColors.lightCard,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Color(0xFFD4EFE0),
        iconTheme: WidgetStatePropertyAll(
          IconThemeData(color: Color(0xFF142119)),
        ),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: LovColors.lightBg,
        indicatorColor: Color(0xFFD4EFE0),
        selectedIconTheme: IconThemeData(color: LovColors.forestGreen),
        unselectedIconTheme: IconThemeData(color: Color(0xFF4F6156)),
        selectedLabelTextStyle: TextStyle(
          color: LovColors.forestGreen,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: Color(0xFF4F6156),
          fontSize: 12,
        ),
      ),
      dividerTheme: const DividerThemeData(color: LovColors.lightBorder),
    );
  }
}
