/// Décide, avant tout chargement, si une adresse peut s'ouvrir.
library;

import 'analyseur.dart';
import 'domaines.dart';
import 'listes.dart';
import 'registre.dart';

enum Mesure {
  /// Ouvrir.
  autoriser,

  /// Ouvrir en HTTPS à la place (voir [Decision.adresse]).
  securiser,

  /// Imitation probable : page d'alerte, l'usager peut passer outre.
  avertir,

  /// Liste noire : page de blocage, sans contournement.
  bloquer,

  /// Mode « sites validés » : site absent de la liste.
  nonValide,

  /// tel:, mailto:… : à confier au système après accord.
  externe,

  /// Schéma dangereux ou inconnu : ignoré.
  refuser,
}

class Decision {
  const Decision(this.action, this.adresse, {this.analyse = const Analyse('', Verdict.inconnu)});
  final Mesure action;
  final String adresse;
  final Analyse analyse;
  bool get arrete => action.index >= Mesure.avertir.index;
}

class Garde {
  Garde(this.listes, {this.modeStrict = false, Set<String>? valides})
      : valides = valides ?? {},
        _analyseur = Analyseur(listes.services.map((s) => s.domaine));

  final GestionnaireListes listes;
  Analyseur _analyseur;

  /// Seuls les sites officiels ou validés s'ouvrent.
  bool modeStrict;

  /// Sites validés par l'usager (mode strict).
  final Set<String> valides;

  /// Exceptions acceptées, oubliées à la fermeture de l'application.
  final _risquesAcceptes = <String>{};
  final _httpAcceptes = <String>{};

  void rafraichir() => _analyseur = Analyseur(listes.services.map((s) => s.domaine));

  Analyse analyser(String adresse) {
    final origine = originaleTraduction(adresse);
    if (origine == null) return _analyseur.analyser(hoteDe(adresse));
    // Une traduction hérite du risque du site, jamais de sa mention officielle.
    final a = _analyseur.analyser(hoteDe(origine));
    return a.verdict == Verdict.fraude || a.verdict == Verdict.suspect ? a : Analyse(hoteDe(adresse), Verdict.inconnu);
  }

  ServiceOfficiel? service(String? domaine) =>
      listes.services.where((s) => normaliserHote(s.domaine) == domaine).firstOrNull;

  void accepterRisque(String hote) => _risquesAcceptes.add(hote);
  void accepterHttp(String hote) => _httpAcceptes.add(hote);
  bool risqueAccepte(String hote) => _risquesAcceptes.contains(hote);

  Decision evaluer(String adresse, {bool cadrePrincipal = true}) {
    if (adresse == 'about:blank' || adresse.isEmpty) return Decision(Mesure.autoriser, adresse);
    final deuxPoints = adresse.indexOf(':');
    switch (deuxPoints < 0 ? '' : adresse.substring(0, deuxPoints).toLowerCase()) {
      case 'https' || 'http':
        break;
      case 'about' || 'data' when !cadrePrincipal:
        return Decision(Mesure.autoriser, adresse);
      case 'blob':
        return Decision(Mesure.autoriser, adresse);
      case 'tel' || 'mailto' || 'sms' || 'geo':
        return Decision(cadrePrincipal ? Mesure.externe : Mesure.refuser, adresse);
      default:
        return Decision(Mesure.refuser, adresse); // file:, javascript:, content:, intent:…
    }
    final uri = Uri.tryParse(adresse);
    if (uri == null) return Decision(Mesure.refuser, adresse);

    if (originaleTraduction(adresse) case final origine?) {
      final d = evaluer(origine, cadrePrincipal: cadrePrincipal);
      if (d.arrete) return d;
      return uri.scheme == 'https'
          ? Decision(Mesure.autoriser, adresse, analyse: analyser(adresse))
          : Decision(Mesure.securiser, _enHttps(uri), analyse: analyser(adresse));
    }

    final analyse = _analyseur.analyser(uri.host);
    if (analyse.hote.isEmpty) return Decision(Mesure.refuser, adresse);

    // Le registre prime sur la liste noire : une erreur de saisie ne doit
    // pas couper un service public.
    if (analyse.verdict != Verdict.officiel && listes.estInterdit(analyse.hote)) {
      return Decision(Mesure.bloquer, adresse, analyse: analyse);
    }
    if (!cadrePrincipal) return Decision(Mesure.autoriser, adresse, analyse: analyse);

    final sur = analyse.verdict == Verdict.officiel || analyse.verdict == Verdict.gouvernemental;
    if (!sur && analyse.verdict != Verdict.inconnu && !_risquesAcceptes.contains(analyse.hote)) {
      return Decision(Mesure.avertir, adresse, analyse: analyse);
    }
    if (modeStrict && !sur && !valides.any((v) => estSousDomaine(analyse.hote, v))) {
      return Decision(Mesure.nonValide, adresse, analyse: analyse);
    }
    if (uri.scheme == 'http' && !_httpAcceptes.contains(analyse.hote)) {
      return Decision(Mesure.securiser, _enHttps(uri), analyse: analyse);
    }
    return Decision(Mesure.autoriser, adresse, analyse: analyse);
  }

  static String _enHttps(Uri u) =>
      (u.hasPort && u.port != 80 ? u.replace(scheme: 'https') : Uri.parse('https${u.toString().substring(4)}')).toString();
}
