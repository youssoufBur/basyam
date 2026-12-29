import 'package:flutter/material.dart';

/// Couleurs de Basyam, reprises de la maquette de référence.
class Teintes extends ThemeExtension<Teintes> {
  const Teintes({
    required this.cadre, required this.barre, required this.page, required this.champ, required this.encre,
    required this.discret, required this.trait, required this.accent, required this.sur, required this.etat,
    required this.attention, required this.danger, required this.ciel,
  });
  final Color cadre, barre, page, champ, encre, discret, trait, accent, sur, etat, attention, danger;

  /// Dégradé très léger du fond de la page d'accueil.
  final List<Color> ciel;

  static const clair = Teintes(
    cadre: Color(0xFFDFE3F2), barre: Color(0xFFFFFFFF), page: Color(0xFFFFFFFF), champ: Color(0xFFEEF0F8),
    encre: Color(0xFF1C2033), discret: Color(0xFF5E6479), trait: Color(0xFFE1E4EF), accent: Color(0xFF4B4DDB),
    sur: Color(0xFF14724A), etat: Color(0xFF2458B8), attention: Color(0xFF8F5200), danger: Color(0xFFB3261E),
    ciel: [Color(0xFFE6E9FF), Color(0xFFF7F6FF), Color(0xFFFFFFFF)],
  );
  static const sombre = Teintes(
    cadre: Color(0xFF15161D), barre: Color(0xFF242631), page: Color(0xFF1B1C24), champ: Color(0xFF16171E),
    encre: Color(0xFFECEDF4), discret: Color(0xFFA9ADC0), trait: Color(0xFF363846), accent: Color(0xFFA5A7FF),
    sur: Color(0xFF6FD3A0), etat: Color(0xFF8FB8FF), attention: Color(0xFFFFC069), danger: Color(0xFFFF9D95),
    ciel: [Color(0xFF26264A), Color(0xFF1D1E2B), Color(0xFF1B1C24)],
  );

  /// Cadre des onglets privés, identique dans les deux thèmes.
  static const cadrePrive = Color(0xFF3B2566);
  static const signature = LinearGradient(colors: [Color(0xFFC92BF0), Color(0xFF5B4BE8), Color(0xFF14BFE6)]);

  static Teintes de(BuildContext c) => Theme.of(c).extension<Teintes>()!;

  @override
  Teintes copyWith() => this;
  @override
  Teintes lerp(Teintes? autre, double t) => t < .5 ? this : autre ?? this;
}

ThemeData themeBasyam(Brightness l) {
  final t = l == Brightness.dark ? Teintes.sombre : Teintes.clair;
  final titres = Typography.material2021(platform: TargetPlatform.android).black.titleLarge!;
  final schema = ColorScheme.fromSeed(seedColor: const Color(0xFF4B4DDB), brightness: l)
      .copyWith(primary: t.accent, surface: t.page, onSurface: t.encre, onSurfaceVariant: t.discret, error: t.danger, outlineVariant: t.trait);
  return ThemeData(
    useMaterial3: true,
    colorScheme: schema,
    scaffoldBackgroundColor: t.page,
    extensions: [t],
    dividerTheme: DividerThemeData(color: t.trait, space: 1, thickness: 1),
    appBarTheme: AppBarTheme(
        backgroundColor: t.page, foregroundColor: t.encre, elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
        titleTextStyle: titres.copyWith(fontSize: 20, fontWeight: FontWeight.w600, color: t.encre)),
    popupMenuTheme: PopupMenuThemeData(
        color: t.barre, elevation: 8, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    dialogTheme: DialogThemeData(backgroundColor: t.barre, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.barre, showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
    snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating, backgroundColor: const Color(0xFF2A2C3A),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    listTileTheme: ListTileThemeData(iconColor: t.discret, textColor: t.encre),
  );
}

/// Langue de l'interface, mise à jour par l'application.
String langue = 'fr';
String t(String fr, String en) => langue == 'en' ? en : fr;
