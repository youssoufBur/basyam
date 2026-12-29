/// État du navigateur : onglets, historique, favoris, réglages.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'icones.dart';
import 'moteur.dart';
import 'plateforme.dart';
import 'securite/analyseur.dart';
import 'securite/domaines.dart';
import 'securite/garde.dart';
import 'securite/listes.dart';

const moteursRecherche = {
  'Google': 'https://www.google.com/search?q=',
  'DuckDuckGo': 'https://duckduckgo.com/?q=',
  'Qwant': 'https://www.qwant.com/?q=',
  'Bing': 'https://www.bing.com/search?q=',
};

/// Proposés tant que l'usager n'a pas ses propres habitudes.
const sitesProposes = {
  'https://www.youtube.com': 'YouTube',
  'https://www.facebook.com': 'Facebook',
  'https://www.google.com': 'Google',
  'https://mail.google.com': 'Gmail',
  'https://www.tiktok.com': 'TikTok',
  'https://fr.wikipedia.org': 'Wikipédia',
  'https://x.com': 'X',
};

class Raccourci {
  const Raccourci(this.url, this.titre, {this.epingle = false});
  final String url, titre;
  final bool epingle;
}

enum Affichage { accueil, page, alerte, erreur }

class Visite {
  const Visite(this.url, this.titre, this.date);
  final String url, titre;
  final DateTime date;
  Map<String, String> toJson() => {'url': url, 'title': titre, 'ts': date.toIso8601String()};
  static Visite? lire(Object? v) {
    if (v is! Map || v['url'] is! String) return null;
    return Visite(v['url'] as String, '${v['title'] ?? ''}', DateTime.tryParse('${v['ts']}') ?? DateTime(2026));
  }
}

class Erreur {
  const Erreur(this.url, {this.description = '', this.certificat = false, this.http = false});
  final String url, description;
  final bool certificat;

  /// Le site a été demandé en HTTP et ne répond pas en HTTPS.
  final bool http;
}

class Onglet extends ChangeNotifier implements EcouteurMoteur {
  Onglet(this._nav, this.id, {this.prive = false, this.url = '', this.titre = ''})
      : affichage = url.isEmpty ? Affichage.accueil : Affichage.page;

  final Navigateur _nav;
  final int id;
  final bool prive;
  String url, titre;
  Affichage affichage;
  int avancement = 100;
  bool peutReculer = false, peutAvancer = false, bureau = false;
  int zoom = 100;
  Decision? alerte;
  Erreur? erreurPage;
  MoteurWeb? moteur;
  Future<MoteurWeb?>? _creation;
  int _usage = 0;
  bool _detruit = false;
  String? _versHttps;

  /// Dernière adresse demandée : c'est elle qu'une erreur concerne, même si
  /// l'ancienne page est encore affichée.
  String? _demandee;

  bool get charge => avancement < 100;
  bool get estHttp => url.startsWith('http://');
  bool get enVeille => affichage == Affichage.page && moteur == null;

  /// Analyse du site affiché (jamais du texte saisi).
  Analyse? get analyse => affichage == Affichage.page && url.isNotEmpty ? _nav.garde.analyser(url) : null;

  /// Adresse d'origine si la page affichée est une traduction.
  String? get originale => affichage == Affichage.page ? originaleTraduction(url) : null;

  void _maj() {
    if (!_detruit) notifyListeners();
  }

  @override
  void dispose() {
    _detruit = true;
    super.dispose();
  }

  // ---- Événements du moteur ----

  @override
  bool autoriser(String cible, {required bool cadrePrincipal}) {
    final d = _nav.garde.evaluer(cible, cadrePrincipal: cadrePrincipal);
    if (d.action == Mesure.autoriser) {
      if (cadrePrincipal) _demandee = cible;
      return true;
    }
    if (cadrePrincipal) scheduleMicrotask(() => _nav._suivre(this, d));
    return false;
  }

  @override
  void debut(String u) {
    if (u == 'about:blank') return;
    // Second contrôle : certains moteurs ne signalent pas les redirections.
    final d = _nav.garde.evaluer(u);
    if (d.action != Mesure.autoriser) {
      moteur?.arreter();
      _nav._suivre(this, d);
      return;
    }
    if (affichage == Affichage.alerte) return;
    url = u;
    titre = '';
    affichage = Affichage.page;
    erreurPage = null;
    avancement = 5;
    _maj();
  }

  @override
  void progression(int p) {
    if (affichage != Affichage.page || p == avancement) return;
    avancement = p.clamp(5, 100);
    _maj();
  }

  @override
  void fin(String u) {
    avancement = 100;
    if (affichage == Affichage.page && u != 'about:blank') {
      url = u;
      _versHttps = null;
      if (analyse?.verdict == Verdict.fraude) moteur?.gelerFormulaires();
      if (!prive) {
        _nav._visiter(url, titre);
        _prendreLogo();
      }
    }
    _majBoutons();
    _maj();
    _nav._sauverOnglets();
  }

  /// Garde le logo du site ouvert (jamais en navigation privée).
  Future<void> _prendreLogo() async {
    final icones = _nav.icones, page = url;
    if (icones == null || !page.startsWith('https://') || await icones.locale(page) != null) return;
    final entete = await moteur?.enteteLogos();
    if (_detruit || url != page) return;
    if (await icones.obtenir(page, entete: entete ?? '') != null) _maj();
  }

  @override
  void titreChange(String t) {
    if (affichage != Affichage.page || t.isEmpty || t == titre) return;
    titre = t;
    if (!prive) _nav._nommer(url, t);
    _maj();
  }

  @override
  void adresseChange(String u) {
    if (affichage != Affichage.page || u == 'about:blank' || u == url) {
      _majBoutons();
      return;
    }
    if (_nav.garde.evaluer(u).action == Mesure.autoriser) url = u;
    _majBoutons();
    _maj();
  }

  @override
  void erreur(String description, String? u) {
    // Navigation interrompue volontairement (téléchargement, garde).
    if (affichage != Affichage.page || description.contains('ERR_ABORTED')) return;
    final cible = u ?? _demandee ?? url;
    avancement = 100;
    erreurPage = Erreur(cible, description: description, http: _versHttps != null && hoteDe(_versHttps!) == hoteDe(cible));
    affichage = Affichage.erreur;
    _maj();
  }

  @override
  void certificatInvalide(String description) {
    avancement = 100;
    erreurPage = Erreur(_demandee ?? url, certificat: true);
    affichage = Affichage.erreur;
    _maj();
  }

  @override
  void plantage() {
    moteur = null;
    _creation = null;
    avancement = 100;
    erreurPage = Erreur(url, description: 'ERR_RENDERER_GONE');
    affichage = Affichage.erreur;
    _maj();
  }

  @override
  Future<EcouteurMoteur?> nouvelleFenetre(String? u, Future<MoteurWeb?> Function(EcouteurMoteur) creer) async {
    if (u == '') {
      _nav.message(Message.fenetreBloquee);
      return null; // Ouverte sans geste de l'usager : publicité.
    }
    if (u != null && u != 'about:blank') {
      final d = _nav.garde.evaluer(u);
      if (d.action != Mesure.autoriser) {
        final n = _nav.nouvelOnglet(prive: prive);
        _nav._suivre(n, d);
        return null;
      }
    }
    final n = Onglet(_nav, _nav._id++, prive: prive);
    final m = await creer(n);
    if (m == null) return null;
    n
      ..moteur = m
      ..affichage = Affichage.page;
    await _nav._regler(n);
    _nav._inserer(n);
    return n;
  }

  @override
  void fermetureDemandee() => _nav.fermer(this);

  @override
  Future<String?> telechargement(DemandeTelechargement d) async {
    avancement = 100;
    _maj();
    if (!d.url.startsWith('https://') && !(d.url.startsWith('http://') && _nav.garde.evaluer(d.url).action == Mesure.autoriser)) {
      _nav.message(Message.telechargementImpossible);
      return null;
    }
    if (_nav.garde.evaluer(d.url).arrete) {
      _nav.message(Message.telechargementBloque);
      return null;
    }
    return _nav.confirmerTelechargement?.call(this, d);
  }

  @override
  void finTelechargement({required bool reussi}) =>
      _nav.message(reussi ? Message.telechargementFini : Message.telechargementEchoue);

  @override
  void permissionRefusee(String nature) => _nav.message(Message.permissionRefusee, nature);

  Future<void> _majBoutons() async {
    final m = moteur;
    final r = await m?.peutReculer() ?? false, a = await m?.peutAvancer() ?? false;
    if (m != moteur || (r == peutReculer && a == peutAvancer)) return;
    peutReculer = r;
    peutAvancer = a;
    _maj();
  }
}

enum Message {
  fenetreBloquee, telechargementImpossible, telechargementBloque, permissionRefusee, priveIndisponible, lienRefuse,
  telechargementLance, telechargementFini, telechargementEchoue,
}

class Navigateur extends ChangeNotifier {
  Navigateur(this._coffre, this.fabrique, {GestionnaireListes? listes, Icones Function(bool Function(String))? icones}) {
    this.listes = listes ?? GestionnaireListes(_coffre);
    langue = _coffre.lire('basyam_lang') ?? 'fr';
    theme = _coffre.lire('basyam_theme') ?? 'system';
    recherche = _coffre.lire('recherche') ?? 'Google';
    if (!moteursRecherche.containsKey(recherche)) recherche = 'Google';
    bloquerTraceurs = _coffre.lire('traceurs') != 'non';
    barreFavoris = _coffre.lire('barre_favoris') != 'non';
    langueTraduction = _coffre.lire('traduction') ?? langue;
    if (!languesTraduction.containsKey(langueTraduction)) langueTraduction = 'fr';
    garde = Garde(this.listes, modeStrict: _coffre.lire('strict') == 'oui', valides: _liste('valides').whereType<String>().toSet());
    historique.addAll(_liste('basyam_history').map(Visite.lire).nonNulls);
    favoris.addAll(_liste('favoris').map(Visite.lire).nonNulls);
    // Les favoris affichés à l'accueil par la version 2.0 deviennent épinglés.
    epingles.addAll(_coffre.lire('epingles') == null ? favoris.take(8) : _liste('epingles').map(Visite.lire).nonNulls);
    _masques.addAll(_liste('masques').whereType<String>());
    this.icones = icones?.call((u) => garde.evaluer(u).action == Mesure.autoriser);
    for (final o in _liste('onglets')) {
      if (o is Map && garde.evaluer('${o['url']}').action == Mesure.autoriser) {
        onglets.add(Onglet(this, _id++, url: '${o['url']}', titre: '${o['titre'] ?? ''}'));
      }
    }
    if (onglets.isEmpty) onglets.add(Onglet(this, _id++));
    _actif = (int.tryParse(_coffre.lire('actif') ?? '') ?? 0).clamp(0, onglets.length - 1);
  }

  final Coffre _coffre;
  final FabriqueMoteur fabrique;
  late final GestionnaireListes listes;
  late final Garde garde;

  /// Nombre de pages gardées en mémoire ; les autres sont mises en veille.
  static const pagesVivantes = 5;

  final onglets = <Onglet>[];
  final historique = <Visite>[];
  final favoris = <Visite>[];
  final epingles = <Visite>[];
  final _masques = <String>{};
  late final Icones? icones;
  late String langue, theme, recherche, langueTraduction;

  /// Adresses des derniers onglets fermés, le plus récent à la fin. Jamais les
  /// onglets privés, et rien n'est écrit sur le disque.
  final _fermes = <String>[];
  late bool bloquerTraceurs, barreFavoris;
  int _id = 0, _actif = 0, _horloge = 0;
  Timer? _sauvegarde, _synchro;

  /// Branchés par l'interface.
  void Function(Message, String?)? surMessage;
  Future<bool> Function(String url)? confirmerExterne;
  Future<String?> Function(Onglet, DemandeTelechargement)? confirmerTelechargement;

  Onglet get actif => onglets[_actif];
  int get nombrePrives => onglets.where((o) => o.prive).length;

  void message(Message m, [String? detail]) => surMessage?.call(m, detail);

  List<Object?> _liste(String cle) {
    try {
      return jsonDecode(_coffre.lire(cle) ?? '[]') as List;
    } catch (_) {
      return const [];
    }
  }

  // ---- Démarrage ----

  void demarrer() {
    if (actif.enVeille) _reveiller(actif);
    synchroniser();
    _synchro = Timer.periodic(const Duration(hours: 1), (_) => synchroniser());
  }

  Future<void> synchroniser() async {
    if (!listes.serveurConfigure) return;
    await listes.synchroniser();
    garde.rafraichir();
    for (final o in onglets) {
      if (o.moteur != null) await _regler(o);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _synchro?.cancel();
    _sauvegarde?.cancel();
    super.dispose();
  }

  // ---- Navigation ----

  /// Adresse complète si la saisie en est une, sinon recherche.
  String resoudre(String saisie) =>
      adresseSaisie(saisie) ?? '${moteursRecherche[recherche]}${Uri.encodeQueryComponent(saisie.trim())}';

  /// Adresse complète, ou null si la saisie n'en est pas une.
  String? adresseSaisie(String saisie) {
    final s = saisie.trim();
    if (RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(s)) return s;
    if (RegExp(r'^(tel|mailto|sms):\S+$', caseSensitive: false).hasMatch(s)) return s;
    final hote = s.split(RegExp(r'[/?#]')).first;
    final adresse = !s.contains(RegExp(r'\s')) &&
        RegExp(r'^([^\s.@:]+\.)+[^\s.@:\d][^\s.@:]*\.?(:\d+)?$|^(\d{1,3}\.){3}\d{1,3}(:\d+)?$|^localhost(:\d+)?$').hasMatch(hote);
    return adresse ? 'https://$s' : null;
  }

  void aller(String saisie, {Onglet? onglet}) {
    if (saisie.trim().isEmpty) return;
    ouvrir(onglet ?? actif, resoudre(saisie));
  }

  void ouvrir(Onglet o, String url) {
    if (url.startsWith('http://')) o._versHttps = null;
    _suivre(o, garde.evaluer(url));
  }

  void _suivre(Onglet o, Decision d) {
    switch (d.action) {
      case Mesure.autoriser:
        _charger(o, d.adresse);
      case Mesure.securiser:
        if (o._versHttps == d.adresse) {
          // Le site renvoie sans cesse vers HTTP : on laisse l'usager choisir.
          o
            ..erreurPage = Erreur(d.adresse, http: true)
            ..affichage = Affichage.erreur
            ..avancement = 100
            .._maj();
          return;
        }
        o._versHttps = d.adresse;
        _charger(o, d.adresse);
      case Mesure.avertir || Mesure.bloquer || Mesure.nonValide:
        o
          ..alerte = d
          ..affichage = Affichage.alerte
          ..avancement = 100
          .._maj();
      case Mesure.externe:
        confirmerExterne?.call(d.adresse).then((oui) {
          if (oui) Plateforme.ouvrirExterne(d.adresse);
        });
      case Mesure.refuser:
        message(Message.lienRefuse);
    }
  }

  Future<void> _charger(Onglet o, String url) async {
    o
      ..url = url
      ..titre = ''
      ..erreurPage = null
      ..alerte = null
      ..affichage = Affichage.page
      ..avancement = 5
      .._maj();
    final m = await _assurerMoteur(o);
    if (m == null || o._detruit || o.url != url) return;
    o._demandee = url;
    await m.ouvrir(url);
  }

  Future<MoteurWeb?> _assurerMoteur(Onglet o) async {
    o._usage = ++_horloge;
    if (o.moteur != null) return o.moteur;
    final m = await (o._creation ??= _creer(o));
    o._creation = null;
    return m;
  }

  Future<MoteurWeb?> _creer(Onglet o) async {
    try {
      final m = await fabrique.creer(o, prive: o.prive);
      if (o._detruit) {
        await m.fermer();
        return null;
      }
      o.moteur = m;
      await _regler(o);
      o._maj();
      _mettreEnVeille();
      return m;
    } on ModePriveIndisponible {
      message(Message.priveIndisponible);
      fermer(o);
      return null;
    }
  }

  Future<void> _regler(Onglet o) async {
    final m = o.moteur;
    if (m == null) return;
    await m.bloquer(traceurs: bloquerTraceurs, interdits: listes.listeNoire);
    if (o.zoom != 100) await m.zoom(o.zoom);
    if (o.bureau) await m.versionBureau(true);
  }

  void _reveiller(Onglet o) => ouvrir(o, o.url);

  /// Libère la mémoire des pages les moins récemment vues. Les onglets privés
  /// et les pages en cours de chargement sont épargnés.
  void _mettreEnVeille() {
    final vivants = onglets.where((o) => o.moteur != null).toList()..sort((a, b) => a._usage - b._usage);
    var trop = vivants.length - pagesVivantes;
    for (final o in vivants) {
      if (trop <= 0) break;
      if (o == actif || o.prive || o.charge) continue;
      final m = o.moteur!;
      o
        ..moteur = null
        ..peutReculer = false
        ..peutAvancer = false
        .._maj();
      m.fermer();
      trop--;
    }
  }

  void recharger(Onglet o) {
    if (o.charge) {
      o.moteur?.arreter();
      o
        ..avancement = 100
        .._maj();
    } else if (o.affichage == Affichage.erreur) {
      ouvrir(o, o.erreurPage!.url);
    } else if (o.moteur != null) {
      o.moteur!.recharger();
    } else if (o.url.isNotEmpty) {
      _reveiller(o);
    }
  }

  /// Vrai si un retour a eu lieu (sinon, le système peut quitter l'appli).
  bool reculer(Onglet o) {
    if (o.affichage == Affichage.alerte || o.affichage == Affichage.erreur) {
      quitterAlerte(o);
      return true;
    }
    if (o.affichage == Affichage.page && o.peutReculer) {
      o.moteur?.reculer();
      return true;
    }
    if (o.affichage == Affichage.page) {
      accueil(o);
      return true;
    }
    return false;
  }

  void avancer(Onglet o) => o.moteur?.avancer();

  /// Une page privée ou non chiffrée n'est jamais envoyée au traducteur.
  bool peutTraduire(Onglet o) => o.affichage == Affichage.page && !o.prive && o.url.startsWith('https://');

  void traduire(Onglet o, String vers) {
    if (!peutTraduire(o) || !languesTraduction.containsKey(vers)) return;
    _ecrire('traduction', langueTraduction = vers);
    final page = o.originale ?? o.url;
    ouvrir(o, 'https://translate.google.com/translate?sl=auto&tl=$vers&u=${Uri.encodeQueryComponent(page)}');
  }

  void voirOriginal(Onglet o) {
    if (o.originale case final u?) ouvrir(o, u);
  }

  /// Abandonne le site signalé et revient à la page précédente ou à l'accueil.
  void quitterAlerte(Onglet o) {
    final alerteAvantChargement = o.moteur != null &&
        o.url.isNotEmpty &&
        (o.affichage == Affichage.alerte || o.erreurPage?.url != o.url);
    o
      ..alerte = null
      ..erreurPage = null
      ..avancement = 100;
    if (alerteAvantChargement && garde.evaluer(o.url).action == Mesure.autoriser) {
      o
        ..affichage = Affichage.page
        ..titre = o.titre.isNotEmpty ? o.titre : historique.where((v) => v.url == o.url).firstOrNull?.titre ?? ''
        .._maj();
    } else {
      accueil(o);
    }
  }

  void continuerMalgreAlerte(Onglet o) {
    final d = o.alerte;
    if (d == null || d.action != Mesure.avertir) return;
    garde.accepterRisque(d.analyse.hote);
    ouvrir(o, d.adresse);
  }

  void validerSite(Onglet o) {
    final d = o.alerte;
    if (d == null || d.action != Mesure.nonValide) return;
    garde.valides.add(domaineEnregistrable(d.analyse.hote));
    _ecrire('valides', jsonEncode(garde.valides.toList()));
    ouvrir(o, d.adresse);
  }

  void retirerValide(String d) {
    garde.valides.remove(d);
    _ecrire('valides', jsonEncode(garde.valides.toList()));
    notifyListeners();
  }

  void ouvrirEnHttp(Onglet o) {
    final e = o.erreurPage;
    if (e == null || !e.http) return;
    garde.accepterHttp(hoteDe(e.url));
    ouvrir(o, e.url.replaceFirst('https://', 'http://'));
  }

  void accueil(Onglet o) {
    final m = o.moteur;
    o
      ..moteur = null
      ..url = ''
      ..titre = ''
      ..alerte = null
      ..erreurPage = null
      ..peutReculer = false
      ..peutAvancer = false
      ..avancement = 100
      ..affichage = Affichage.accueil
      .._maj();
    m?.fermer();
    _sauverOnglets();
  }

  void basculerBureau(Onglet o) {
    o
      ..bureau = !o.bureau
      .._maj();
    o.moteur?.versionBureau(o.bureau).then((_) => o.moteur?.recharger());
  }

  void zoomer(Onglet o, int pourcent) {
    o
      ..zoom = pourcent.clamp(50, 200)
      .._maj();
    o.moteur?.zoom(o.zoom);
  }

  // ---- Onglets ----

  Onglet nouvelOnglet({bool prive = false, String? url}) {
    final o = Onglet(this, _id++, prive: prive);
    _inserer(o);
    if (url != null) ouvrir(o, url);
    return o;
  }

  void _inserer(Onglet o) {
    onglets.add(o);
    _actif = onglets.length - 1;
    _apresChangement();
  }

  void activer(Onglet o) {
    final i = onglets.indexOf(o);
    if (i < 0) return;
    _actif = i;
    o._usage = ++_horloge;
    if (o.enVeille && o._creation == null) _reveiller(o);
    _apresChangement();
  }

  bool get peutRouvrir => _fermes.isNotEmpty;

  void rouvrir() {
    if (_fermes.isNotEmpty) nouvelOnglet(url: _fermes.removeLast());
  }

  void fermerAutres(Onglet garde) {
    for (final o in onglets.where((o) => o != garde).toList()) {
      fermer(o);
    }
  }

  void fermer(Onglet o) {
    final i = onglets.indexOf(o);
    if (i < 0) return;
    if (!o.prive && o.url.isNotEmpty) {
      _fermes.add(o.url);
      if (_fermes.length > 20) _fermes.removeAt(0);
    }
    onglets.removeAt(i);
    if (onglets.isEmpty) onglets.add(Onglet(this, _id++));
    if (i < _actif || _actif >= onglets.length) _actif = (_actif - 1).clamp(0, onglets.length - 1);
    final fini = o.moteur?.fermer() ?? Future<void>.value();
    o.moteur = null;
    final dernierPrive = o.prive && nombrePrives == 0;
    fini.whenComplete(() {
      if (dernierPrive) fabrique.oublierPrive();
    });
    if (actif.enVeille) _reveiller(actif);
    _apresChangement();
    // Libéré après la mise à jour de l'interface.
    scheduleMicrotask(o.dispose);
  }

  void fermerPrives() {
    for (final o in onglets.where((o) => o.prive).toList()) {
      fermer(o);
    }
  }

  void _apresChangement() {
    Plateforme.ecranPrive(actif.prive);
    notifyListeners();
    _sauverOnglets();
  }

  void _sauverOnglets() {
    _sauvegarde?.cancel();
    _sauvegarde = Timer(const Duration(milliseconds: 800), () {
      final publics = onglets.where((o) => !o.prive && o.url.isNotEmpty).toList();
      _ecrire('onglets', jsonEncode([for (final o in publics) {'url': o.url, 'titre': o.titre}]));
      _ecrire('actif', '${publics.indexOf(actif).clamp(0, 1 << 20)}');
    });
  }

  // ---- Historique et favoris ----

  void _visiter(String url, String titre) {
    if (historique.isNotEmpty && historique.first.url == url) return;
    historique.insert(0, Visite(url, titre, DateTime.now()));
    if (historique.length > 1000) historique.removeRange(1000, historique.length);
    _ecrire('basyam_history', jsonEncode(historique));
  }

  void _nommer(String url, String titre) {
    if (historique.isEmpty || historique.first.url != url || historique.first.titre == titre) return;
    historique[0] = Visite(url, titre, historique.first.date);
    _ecrire('basyam_history', jsonEncode(historique));
  }

  void oublierVisite(Visite v) {
    historique.remove(v);
    _ecrire('basyam_history', jsonEncode(historique));
    notifyListeners();
  }

  bool estFavori(String url) => favoris.any((f) => f.url == url);

  void basculerFavori(String url, String titre) {
    if (url.isEmpty) return;
    estFavori(url) ? favoris.removeWhere((f) => f.url == url) : favoris.insert(0, Visite(url, titre, DateTime.now()));
    _ecrire('favoris', jsonEncode(favoris));
    notifyListeners();
    actif._maj();
  }

  // ---- Raccourcis de l'accueil ----

  static const raccourcisMinimum = 7;

  /// Sites épinglés d'abord, puis les plus visités, puis les sites proposés.
  List<Raccourci> raccourcis() {
    final vus = <String>{for (final e in epingles) hoteDe(e.url)};
    final resultat = [for (final e in epingles) Raccourci(e.url, e.titre, epingle: true)];
    bool prendre(String url) =>
        resultat.length < raccourcisMinimum && !_masques.contains(hoteDe(url)) && !vus.contains(hoteDe(url)) &&
        garde.evaluer(url).action == Mesure.autoriser;

    final visites = <String, int>{};
    for (final v in historique) {
      if (v.url.startsWith('https://')) visites.update(hoteDe(v.url), (n) => n + 1, ifAbsent: () => 1);
    }
    final frequents = visites.entries.where((e) => e.value >= 3).toList()..sort((a, b) => b.value.compareTo(a.value));
    for (final e in frequents) {
      final url = 'https://${Uri.parse(historique.firstWhere((v) => v.url.startsWith('https://') && hoteDe(v.url) == e.key).url).host}';
      if (prendre(url) && vus.add(e.key)) resultat.add(Raccourci(url, _nomDeSite(url)));
    }
    for (final s in sitesProposes.entries) {
      if (prendre(s.key) && vus.add(hoteDe(s.key))) resultat.add(Raccourci(s.key, s.value));
    }
    return resultat;
  }

  String _nomDeSite(String url) {
    final hote = hoteDe(url);
    for (final s in sitesProposes.entries) {
      if (hoteDe(s.key) == hote) return s.value;
    }
    final nom = domaineEnregistrable(hote).split('.').first;
    return nom.isEmpty ? hote : nom[0].toUpperCase() + nom.substring(1);
  }

  bool estEpingle(String url) => epingles.any((e) => e.url == url);

  void epingler(String url, String titre) {
    if (estEpingle(url)) return;
    epingles.add(Visite(url, titre.trim().isEmpty ? _nomDeSite(url) : titre.trim(), DateTime.now()));
    _masques.remove(hoteDe(url));
    _sauverRaccourcis();
  }

  void desepingler(String url) {
    epingles.removeWhere((e) => e.url == url);
    _sauverRaccourcis();
  }

  /// Retire un raccourci, épinglé ou proposé.
  void retirerRaccourci(Raccourci r) {
    epingles.removeWhere((e) => e.url == r.url);
    _masques.add(hoteDe(r.url));
    _sauverRaccourcis();
  }

  void _sauverRaccourcis() {
    _ecrire('epingles', jsonEncode(epingles));
    _ecrire('masques', jsonEncode(_masques.toList()));
    notifyListeners();
  }

  /// Suggestions calculées sur l'appareil : rien n'est envoyé pendant la frappe.
  List<Visite> suggestions(String texte) {
    final mots = sansAccent(texte).split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();
    if (mots.isEmpty) return const [];
    final vus = <String>{};
    bool ok(String s) => mots.every(sansAccent(s).contains);
    return [
      for (final s in listes.services)
        if (ok('${s.domaine} ${s.description} ${s.institution}') && vus.add('https://${s.domaine}'))
          Visite('https://${s.domaine}', s.description.isEmpty ? s.institution : s.description, DateTime(2026)),
      for (final v in [...favoris, ...historique])
        if (ok('${v.url} ${v.titre}') && vus.add(v.url)) v,
    ].take(8).toList();
  }

  Future<void> effacer({required bool historiqueAussi, required bool cookies, required bool cache}) async {
    if (historiqueAussi) {
      historique.clear();
      _ecrire('basyam_history', '[]');
    }
    if (historiqueAussi) _fermes.clear();
    if (historiqueAussi || cache) await icones?.effacer();
    await fabrique.effacer(cookies: cookies, cache: cache);
    notifyListeners();
  }

  // ---- Réglages ----

  void _ecrire(String cle, String valeur) => _coffre.ecrire(cle, valeur);

  void regler({String? langue, String? theme, String? recherche, bool? traceurs, bool? strict, bool? barreFavoris}) {
    if (langue != null) _ecrire('basyam_lang', this.langue = langue);
    if (theme != null) _ecrire('basyam_theme', this.theme = theme);
    if (recherche != null) _ecrire('recherche', this.recherche = recherche);
    if (barreFavoris != null) _ecrire('barre_favoris', (this.barreFavoris = barreFavoris) ? 'oui' : 'non');
    if (strict != null) {
      garde.modeStrict = strict;
      _ecrire('strict', strict ? 'oui' : 'non');
    }
    if (traceurs != null) {
      bloquerTraceurs = traceurs;
      _ecrire('traceurs', traceurs ? 'oui' : 'non');
      for (final o in onglets) {
        _regler(o);
      }
    }
    notifyListeners();
  }
}

String sansAccent(String s) {
  const de = 'àâäáãéèêëîïíôöóõùûüúçñ', vers = 'aaaaaeeeeiiioooouuuucn';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : vers[i]);
  }
  return b.toString();
}

/// Langues proposées pour traduire une page (codes de Google Traduction).
const languesTraduction = {
  'fr': 'Français', 'en': 'English', 'dyu': 'Dioula', 'ff': 'Fulfulde', 'ha': 'Hausa', 'ar': 'العربية',
  'es': 'Español', 'pt': 'Português', 'de': 'Deutsch', 'zh-CN': '中文', 'tr': 'Türkçe', 'ru': 'Русский',
};
