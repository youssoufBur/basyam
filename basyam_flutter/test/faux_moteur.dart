import 'package:basyam/moteur.dart';
import 'package:basyam/securite/listes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CoffreMemoire implements Coffre {
  CoffreMemoire([Map<String, String>? m]) : m = m ?? {};
  final Map<String, String> m;
  @override
  String? lire(String cle) => m[cle];
  @override
  Future<void> ecrire(String cle, String valeur) async => m[cle] = valeur;
}

/// Imite Chromium : demande l'autorisation, puis charge.
class FauxMoteur implements MoteurWeb {
  FauxMoteur(this.e, this.prive);
  final EcouteurMoteur e;
  final bool prive;
  final charges = <String>[];
  bool ferme = false, gele = false, traceurs = false;
  int position = -1;

  @override
  Widget get vue => Container(key: ValueKey(this), color: Colors.white, alignment: Alignment.topLeft, child: const Text('PAGE WEB'));
  @override
  Future<void> ouvrir(String url) async {
    charges.add(url);
    position++;
    e.debut(url);
    e.titreChange('Titre de ${Uri.parse(url).host}');
    e.fin(url);
  }

  /// Clic sur un lien ou redirection dans la page.
  bool cliquer(String url) {
    final ok = e.autoriser(url, cadrePrincipal: true);
    if (ok) ouvrir(url);
    return ok;
  }

  @override
  Future<void> fermer() async => ferme = true;
  @override
  Future<bool> peutReculer() async => position > 0;
  @override
  Future<bool> peutAvancer() async => false;
  int captures = 0;
  @override
  Future<Uint8List?> capture() async {
    captures++;
    return null;
  }

  @override
  Future<String?> enteteLogos() async => '<link rel="icon" sizes="192x192" href="logo.png">';
  @override
  Future<void> gelerFormulaires() async => gele = true;
  int impressions = 0;
  @override
  Future<void> imprimer() async => impressions++;
  @override
  Future<void> bloquer({required bool traceurs, required Iterable<String> interdits}) async => this.traceurs = traceurs;
  @override
  Future<int?> chercher(String texte, {bool suivant = true}) async => 3;
  @override
  Future<void> reculer() async => position--;
  @override
  Future<void> arreter() async {}
  @override
  Future<void> avancer() async {}
  @override
  Future<void> recharger() async {}
  @override
  Future<void> finRecherche() async {}
  @override
  Future<void> versionBureau(bool active) async {}
  @override
  Future<void> zoom(int pourcent) async {}
}

class FausseFabrique implements FabriqueMoteur {
  final moteurs = <FauxMoteur>[];
  bool priveDisponible = true;
  int oublis = 0;
  @override
  Future<MoteurWeb> creer(EcouteurMoteur ecouteur, {required bool prive}) async {
    if (prive && !priveDisponible) throw const ModePriveIndisponible();
    final m = FauxMoteur(ecouteur, prive);
    moteurs.add(m);
    return m;
  }

  @override
  Future<void> oublierPrive() async => oublis++;
  @override
  Future<void> effacer({required bool cookies, required bool cache}) async {}
}
