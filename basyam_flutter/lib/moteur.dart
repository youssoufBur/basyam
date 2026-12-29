/// Contrat entre l'interface et le moteur de rendu.
/// Permet de tester tout le navigateur sans moteur réel.
library;

import 'dart:typed_data';

import 'package:flutter/widgets.dart';

class DemandeTelechargement {
  const DemandeTelechargement(this.url, this.nom, {this.taille, this.mime});
  final String url, nom;
  final int? taille;
  final String? mime;

  /// Fichiers capables d'exécuter du code sur l'appareil.
  bool get executable => RegExp(r'\.(apk|apks|xapk|exe|msi|bat|cmd|scr|js|jar|vbs|ps1|sh|deb|rpm|appimage|dmg|lnk|iso)$',
      caseSensitive: false).hasMatch(nom);
}

/// Appelé par le moteur ; implémenté par le navigateur.
abstract interface class EcouteurMoteur {
  /// Faux = navigation arrêtée avant le premier octet.
  bool autoriser(String url, {required bool cadrePrincipal});
  void debut(String url);
  void progression(int pourcent);
  void fin(String url);
  void titreChange(String titre);
  void adresseChange(String url);
  void erreur(String description, String? url);
  void certificatInvalide(String description);
  void plantage();
  Future<EcouteurMoteur?> nouvelleFenetre(String? url, Future<MoteurWeb?> Function(EcouteurMoteur) creer);
  void fermetureDemandee();

  /// Retourne le chemin de destination, une chaîne vide si le système s'en
  /// charge, ou null pour annuler.
  Future<String?> telechargement(DemandeTelechargement demande);
  void finTelechargement({required bool reussi});
  void permissionRefusee(String nature);
}

abstract interface class MoteurWeb {
  Widget get vue;
  Future<void> ouvrir(String url);
  Future<void> recharger();
  Future<void> arreter();
  Future<void> reculer();
  Future<void> avancer();
  Future<bool> peutReculer();
  Future<bool> peutAvancer();

  /// Retourne le nombre de résultats, ou null si inconnu.
  Future<int?> chercher(String texte, {bool suivant = true});
  Future<void> finRecherche();
  Future<void> versionBureau(bool active);
  Future<void> zoom(int pourcent);
  Future<void> bloquer({required bool traceurs, required Iterable<String> interdits});
  Future<void> gelerFormulaires();

  /// Fenêtre d'impression du système (papier ou PDF).
  Future<void> imprimer();

  /// Image de la page affichée, ou null.
  Future<Uint8List?> capture();

  /// Balises `<link>` de la page qui déclarent son logo.
  Future<String?> enteteLogos();
  Future<void> fermer();
}

abstract interface class FabriqueMoteur {
  /// Lève [ModePriveIndisponible] plutôt que d'ouvrir un onglet privé
  /// qui partagerait les cookies ordinaires.
  Future<MoteurWeb> creer(EcouteurMoteur ecouteur, {required bool prive});

  /// Détruit les données de la session privée.
  Future<void> oublierPrive();
  Future<void> effacer({required bool cookies, required bool cache});
}

class ModePriveIndisponible implements Exception {
  const ModePriveIndisponible();
}
