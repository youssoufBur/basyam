import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'icones.dart';
import 'moteur_webview.dart';
import 'navigateur.dart';
import 'plateforme.dart';
import 'securite/listes.dart';
import 'ui/commun.dart';
import 'ui/page.dart';
import 'ui/theme.dart' as ui;

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  final coffre = CoffrePreferences(await SharedPreferences.getInstance());
  await coffre.migrer();
  final fabrique = FabriqueWebView();
  unawaited(fabrique.nettoyerRestes());
  final nav = Navigateur(coffre, fabrique, icones: (autoriser) => Icones(autoriser: autoriser));
  if (arguments.contains('--private-window')) nav.nouvelOnglet(prive: true);
  Plateforme.ecouterLiens((u) => nav.nouvelOnglet(url: u), nouvelOnglet: (prive) => nav.nouvelOnglet(prive: prive));
  runApp(ApplicationBasyam(nav: nav));

  final lien = arguments.where((a) => a.startsWith('http://') || a.startsWith('https://')).firstOrNull ?? await Plateforme.lienInitial();
  if (lien != null) {
    nav.nouvelOnglet(url: lien);
  }
  nav.demarrer();
}

class CoffrePreferences implements Coffre {
  CoffrePreferences(this._p);
  final SharedPreferences _p;

  /// Reprend les favoris enregistrés par les versions 1.x.
  Future<void> migrer() async {
    final anciens = _p.getStringList('basyam_favorites');
    if (anciens == null) return;
    await ecrire('favoris', jsonEncode([for (final u in anciens) Visite(u, '', DateTime.now())]));
    await _p.remove('basyam_favorites');
  }

  @override
  String? lire(String cle) {
    final v = _p.get(cle);
    return v is String ? v : null;
  }

  @override
  Future<void> ecrire(String cle, String valeur) => _p.setString(cle, valeur);
}

class ApplicationBasyam extends StatelessWidget {
  ApplicationBasyam({super.key, required this.nav});
  final Navigateur nav;
  final _suivi = SuiviSuperpositions();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: nav,
        builder: (context, _) {
          ui.langue = nav.langue;
          return PorteeNav(
            nav: nav,
            child: MaterialApp(
              title: 'Basyam',
              debugShowCheckedModeBanner: false,
              navigatorObservers: [_suivi],
              theme: ui.themeBasyam(Brightness.light),
              darkTheme: ui.themeBasyam(Brightness.dark),
              themeMode: switch (nav.theme) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system },
              home: PageNavigateur(key: ValueKey(nav.langue), superpositions: _suivi.ouvertes),
            ),
          );
        },
      );
}
