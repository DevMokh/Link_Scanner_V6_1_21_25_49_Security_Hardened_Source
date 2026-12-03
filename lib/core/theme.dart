import 'package:flutter/material.dart';

import 'models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Link Scanner V5 — Cyber-Glass & Precision Intelligence design system.
/// All legacy aliases stay available so existing screens and services remain compatible.
class C {
  C._();

  // Analytical dark palette: quiet surfaces, one clear accent, semantic verdict colors.
  static const Color backgroundPrimary = Color(0xFF080C14);
  static const Color backgroundSecondary = Color(0xFF111827);
  static const Color surfaceGlass = Color(0xFF111827);
  static const Color surfaceRaised = Color(0xFF192234);
  static const Color surfaceInset = Color(0xFF080C14);
  static const Color borderGlass = Color(0xFF1E293B);
  static const Color accentPrimary = Color(0xFF00E5C3);
  static const Color statusCyan = Color(0xFF00E5C3);
  static const Color statusSafe = Color(0xFF10E5A5);
  static const Color statusWarning = Color(0xFFFBBF24);
  static const Color statusDanger = Color(0xFFFF4D6D);
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);

  // Backwards-compatible aliases used throughout the existing application.
  static const Color bg = backgroundPrimary;
  static const Color surface = surfaceGlass;
  static const Color surface2 = backgroundSecondary;
  static const Color line = borderGlass;
  static const Color accent = accentPrimary;
  static const Color accentDeep = Color(0xFF5968E8);
  static const Color secondary = statusCyan;
  static const Color green = statusSafe;
  static const Color amber = statusWarning;
  static const Color orange = Color(0xFFF97316);
  static const Color red = statusDanger;
  static const Color text = textPrimary;
  static const Color muted = textSecondary;
  static const Color onAccent = Color(0xFFFFFFFF);
}

/// Shared geometry and spacing scale for the analytical Bento layout.
class UiSpace {
  UiSpace._();

  static const double xxs = 4;
  static const double xs = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double section = 28;
}

class UiRadius {
  UiRadius._();

  static const double micro = 8;
  static const double badge = 10;
  static const double control = 16;
  static const double tile = 20;
  static const double card = 20;
  static const double panel = 20;
  static const double hero = 24;
}

class UiIconSize {
  UiIconSize._();

  static const double small = 16;
  static const double medium = 20;
  static const double large = 24;
  static const double feature = 28;
}

Color alpha(Color c, double o) => c.withAlpha((o.clamp(0, 1) * 255).round());

List<BoxShadow> glow(
  Color c, {
  double opacity = 0.18,
  double blur = 18,
  double spread = 0,
}) => <BoxShadow>[
  BoxShadow(
    color: alpha(c, opacity * 0.55),
    blurRadius: blur,
    spreadRadius: spread,
  ),
];

BoxDecoration glassDecoration({
  Color? border,
  double radius = 18,
  bool glowing = false,
}) {
  final edge = border ?? alpha(C.borderGlass, 0.72);
  return BoxDecoration(
    color: alpha(C.surfaceGlass, 0.78),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: edge, width: 1),
    boxShadow: glowing
        ? glow(border ?? C.accent, opacity: 0.14, blur: 22)
        : null,
  );
}

Color riskColorForScore(num score) {
  final value = score.clamp(0, 100).toDouble();
  if (value <= 45) {
    return Color.lerp(C.statusCyan, C.statusWarning, value / 45)!;
  }
  return Color.lerp(C.statusWarning, C.statusDanger, (value - 45) / 55)!;
}

Color levelColor(RiskLevel l) {
  switch (l) {
    case RiskLevel.low:
      return C.green;
    case RiskLevel.medium:
      return C.amber;
    case RiskLevel.high:
      return C.orange;
    case RiskLevel.critical:
      return C.red;
  }
}

Color severityColor(Severity s) {
  switch (s) {
    case Severity.good:
      return C.green;
    case Severity.info:
      return C.muted;
    case Severity.warn:
      return C.amber;
    case Severity.danger:
      return C.red;
  }
}

IconData severityIcon(Severity s) {
  switch (s) {
    case Severity.good:
      return Icons.check_circle_rounded;
    case Severity.info:
      return Icons.info_rounded;
    case Severity.warn:
      return Icons.warning_amber_rounded;
    case Severity.danger:
      return Icons.dangerous_rounded;
  }
}

String fmtTime(DateTime t) {
  String two(int n) => n < 10 ? '0$n' : '$n';
  return '${t.day}/${t.month}  ${two(t.hour)}:${two(t.minute)}';
}

ThemeData buildTheme() {
  final base = ColorScheme.fromSeed(
    seedColor: C.accentPrimary,
    brightness: Brightness.dark,
  );
  final scheme = base.copyWith(
    primary: C.accentPrimary,
    onPrimary: C.onAccent,
    secondary: C.statusCyan,
    surface: C.backgroundSecondary,
    onSurface: C.textPrimary,
    error: C.statusDanger,
    surfaceContainerLowest: C.backgroundPrimary,
    surfaceContainerLow: C.backgroundSecondary,
    surfaceContainer: C.backgroundSecondary,
    surfaceContainerHigh: C.surfaceGlass,
    surfaceContainerHighest: C.surfaceRaised,
    outline: C.borderGlass,
    outlineVariant: alpha(C.borderGlass, 0.72),
  );

  // Cairo is bundled as a local variable font through pubspec.yaml, so Arabic
  // typography remains consistent offline and across supported devices.
  final textTheme = ThemeData.dark().textTheme.apply(
    bodyColor: C.textPrimary,
    displayColor: C.textPrimary,
    fontFamily: 'Cairo',
  );

  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(UiRadius.control),
  );
  final panelShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(UiRadius.card),
    side: BorderSide(color: alpha(C.borderGlass, 0.82), width: 0.8),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: C.backgroundPrimary,
    visualDensity: VisualDensity.standard,
    fontFamily: 'Cairo',
    textTheme: textTheme,
    iconTheme: const IconThemeData(color: C.textSecondary, size: 20),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.backgroundPrimary,
      foregroundColor: C.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: C.textPrimary,
        fontSize: 17,
        fontWeight: FontWeight.w800,
        fontFamily: 'Cairo',
      ),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: C.backgroundSecondary,
      surfaceTintColor: Colors.transparent,
      width: 316,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.horizontal(
          end: Radius.circular(24),
        ),
      ),
    ),
    cardTheme: CardThemeData(
      color: C.surfaceGlass,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: panelShape,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: C.textSecondary,
      textColor: C.textPrimary,
      minLeadingWidth: 36,
      horizontalTitleGap: 12,
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 3),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.backgroundSecondary,
      indicatorColor: alpha(C.accentPrimary, 0.16),
      surfaceTintColor: Colors.transparent,
      height: 70,
      elevation: 0,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? C.accentPrimary : C.textSecondary,
          size: 21,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          color: selected ? C.accentPrimary : C.textSecondary,
          fontFamily: 'Cairo',
          fontSize: 10.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        );
      }),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surfaceInset,
      isDense: false,
      hintStyle: const TextStyle(
        color: C.textSecondary,
        fontFamily: 'Cairo',
        fontSize: 12.5,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(UiRadius.control),
        borderSide: BorderSide(color: alpha(C.borderGlass, 0.85)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: alpha(C.borderGlass, 0.85)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.accentPrimary, width: 1.25),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.statusDanger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.statusDanger, width: 1.25),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.accentPrimary,
        foregroundColor: C.onAccent,
        elevation: 0,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: controlShape,
        textStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.textPrimary,
        minimumSize: const Size(44, 44),
        side: BorderSide(color: alpha(C.borderGlass, 0.92)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: controlShape,
        textStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: C.accentPrimary,
        textStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: C.textSecondary,
        minimumSize: const Size(42, 42),
        padding: const EdgeInsets.all(10),
        shape: controlShape,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: C.surfaceRaised,
      selectedColor: alpha(C.accentPrimary, 0.18),
      disabledColor: alpha(C.surfaceRaised, 0.55),
      side: BorderSide(color: alpha(C.borderGlass, 0.78)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: const TextStyle(
        color: C.textPrimary,
        fontFamily: 'Cairo',
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
      secondaryLabelStyle: const TextStyle(
        color: C.accentPrimary,
        fontFamily: 'Cairo',
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: C.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: alpha(C.borderGlass, 0.88)),
      ),
      titleTextStyle: const TextStyle(
        color: C.textPrimary,
        fontFamily: 'Cairo',
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
      contentTextStyle: const TextStyle(
        color: C.textSecondary,
        fontFamily: 'Cairo',
        fontSize: 13,
        height: 1.55,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: C.borderGlass,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color>(
        (states) => states.contains(WidgetState.selected)
            ? Colors.white
            : C.textSecondary,
      ),
      trackColor: WidgetStateProperty.resolveWith<Color>(
        (states) => states.contains(WidgetState.selected)
            ? C.accentPrimary
            : C.surfaceInset,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith<Color>(
        (states) => states.contains(WidgetState.selected)
            ? C.accentPrimary
            : C.borderGlass,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: C.accentPrimary,
      inactiveTrackColor: C.borderGlass,
      thumbColor: C.accentPrimary,
      overlayColor: alpha(C.accentPrimary, 0.14),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: C.accentPrimary,
      linearTrackColor: C.surfaceRaised,
      circularTrackColor: C.surfaceRaised,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: C.accentPrimary,
      selectionHandleColor: C.accentPrimary,
      selectionColor: alpha(C.accentPrimary, 0.26),
    ),
    dividerTheme: DividerThemeData(
      color: alpha(C.borderGlass, 0.62),
      thickness: 0.7,
      space: 1,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.surfaceRaised,
      contentTextStyle: TextStyle(
        color: C.textPrimary,
        fontFamily: 'Cairo',
        fontSize: 12.5,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
    ),
  );
}


/// Persists the user's preferred appearance. Dark mode remains the default.
class UiThemeController extends ChangeNotifier {
  UiThemeController._();

  static final UiThemeController instance = UiThemeController._();
  static const String _key = 'ui_dark_mode';
  bool _isDark = true;

  bool get isDark => _isDark;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    _isDark = preferences.getBool(_key) ?? true;
  }

  Future<void> setDarkMode(bool enabled) async {
    if (_isDark == enabled) return;
    _isDark = enabled;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_key, enabled);
  }

  Future<void> toggle() => setDarkMode(!_isDark);
}

/// Clean light surfaces use a darker teal CTA for contrast and accessibility.
ThemeData buildLightTheme() {
  const background = Color(0xFFF6F8FC);
  const surface = Color(0xFFFFFFFF);
  const border = Color(0xFFE2E8F0);
  const primary = Color(0xFF0D9488);
  const text = Color(0xFF0F172A);
  const muted = Color(0xFF475569);

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: 'Cairo',
    scaffoldBackgroundColor: background,
    canvasColor: background,
    cardColor: surface,
    dividerColor: border,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: primary,
      onPrimary: Colors.white,
      secondary: const Color(0xFF818CF8),
      surface: surface,
      onSurface: text,
      error: const Color(0xFFFF4D6D),
    ),
    textTheme: buildTheme().textTheme.apply(
      bodyColor: text,
      displayColor: text,
    ),
    iconTheme: const IconThemeData(color: muted),
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      foregroundColor: text,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      hintStyle: const TextStyle(color: muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: primary, width: 1.5),
      ),
    ),
  );
}
