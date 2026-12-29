import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../moteur.dart';
import '../navigateur.dart';
import '../plateforme.dart';
import '../securite/analyseur.dart';
import '../securite/domaines.dart';
import 'accueil.dart';
import 'alerte.dart';
import 'commun.dart';
import 'onglets.dart';
import 'panneaux.dart';
import 'saisie.dart';
import 'theme.dart';

class PageNavigateur extends StatefulWidget {
  const PageNavigateur({super.key, required this.superpositions});
  final ValueNotifier<int> superpositions;
  @override
  State<PageNavigateur> createState() => _PageNavigateurState();
}

class _PageNavigateurState extends State<PageNavigateur> {
  late Navigateur nav;
  bool _branche = false;
  Onglet? _rechercheDans;
  int? _resultats;
  final _champRecherche = TextEditingController();
  String? _annonce;
  Timer? _finAnnonce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    nav = PorteeNav.de(context);
    if (_branche) return;
    _branche = true;
    nav
      ..surMessage = _message
      ..confirmerExterne = _confirmerExterne
      ..confirmerTelechargement = _confirmerTelechargement;
  }

  @override
  void dispose() {
    _champRecherche.dispose();
    _finAnnonce?.cancel();
    super.dispose();
  }

  // ---- Messages et confirmations ----

  void _message(Message m, String? detail) {
    if (!mounted) return;
    final texte = switch (m) {
      Message.fenetreBloquee => t('Fenêtre publicitaire bloquée', 'Pop-up blocked'),
      Message.telechargementImpossible => t('Ce type de téléchargement n’est pas pris en charge', 'This kind of download is not supported'),
      Message.telechargementBloque => t('Téléchargement bloqué : site signalé', 'Download blocked: flagged site'),
      Message.permissionRefusee => t('Demande d’accès refusée (caméra, micro ou position)', 'Access request denied (camera, microphone or location)'),
      Message.priveIndisponible => t('Navigation privée indisponible : mettez à jour « Android System WebView »', 'Private browsing unavailable: update “Android System WebView”'),
      Message.lienRefuse => t('Ce lien n’est pas une page web : ouverture refusée', 'This link is not a web page: not opened'),
      Message.telechargementFini => t('Téléchargement terminé', 'Download complete'),
      Message.telechargementEchoue => t('Le téléchargement a échoué', 'Download failed'),
      Message.telechargementLance => detail ?? t('Téléchargement lancé', 'Download started'),
    };
    if (Plateforme.pageAuDessus) {
      // Une bulle flottante serait cachée par la page.
      _finAnnonce?.cancel();
      _finAnnonce = Timer(const Duration(seconds: 4), () => setState(() => _annonce = null));
      setState(() => _annonce = texte);
      return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(texte)));
  }

  Future<bool> _confirmerExterne(String url) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('Quitter Basyam ?', 'Leave Basyam?')),
          content: Text(t('Cette page veut ouvrir une autre application :\n$url', 'This page wants to open another app:\n$url')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Annuler', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('Ouvrir', 'Open'))),
          ],
        ),
      ) ??
      false;

  Future<String?> _confirmerTelechargement(Onglet o, DemandeTelechargement d) async {
    final c = Teintes.de(context);
    final oui = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(d.executable ? Icons.warning_amber_rounded : Icons.download_rounded, color: d.executable ? c.danger : c.accent),
        title: Text(d.executable ? t('Fichier potentiellement dangereux', 'Potentially dangerous file') : t('Télécharger ce fichier ?', 'Download this file?')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.nom, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${tailleLisible(d.taille)} · ${hoteDe(d.url)}', style: TextStyle(color: c.discret)),
          if (d.executable)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(t('Ce fichier peut installer un programme. Ne continuez que si vous l’attendiez.', 'This file can install a program. Continue only if you expected it.')),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Annuler', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('Télécharger', 'Download'))),
        ],
      ),
    );
    if (oui != true) return null;
    _message(Message.telechargementLance, null);
    if (Plateforme.gereNavigateurParDefaut) return '';
    return Plateforme.cheminTelechargement(d.nom);
  }

  // ---- Commandes ----

  void _saisir([Onglet? cible]) {
    final o = cible ?? nav.actif;
    final initial = switch (o.affichage) {
      Affichage.page => o.url,
      Affichage.erreur => o.erreurPage!.url,
      _ => '',
    };
    ouvrirSaisie(context, nav, o, initial: initial, ancre: _bureau ? _placeOmnibox : null);
  }

  void _chercherDansPage() => setState(() {
        _rechercheDans = nav.actif;
        _resultats = null;
        _champRecherche.clear();
      });

  Future<void> _chercher({bool suivant = true}) async {
    final n = await _rechercheDans?.moteur?.chercher(_champRecherche.text, suivant: suivant);
    if (mounted) setState(() => _resultats = n);
  }

  void _finRecherche() {
    _rechercheDans?.moteur?.finRecherche();
    setState(() => _rechercheDans = null);
  }

  void _imprimer() {
    final o = nav.actif;
    if (o.affichage == Affichage.page) o.moteur?.imprimer();
  }

  Future<void> _traduire() async {
    final o = nav.actif, c = Teintes.de(context);
    if (!nav.peutTraduire(o)) return;
    final vers = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(t('Traduire cette page', 'Translate this page')),
        content: SizedBox(
          width: 420,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in languesTraduction.entries)
                ChoiceChip(
                  label: Text(e.value), selected: e.key == nav.langueTraduction, showCheckmark: false,
                  onSelected: (_) => Navigator.pop(context, e.key),
                ),
            ]),
            const SizedBox(height: 16),
            Text(
                t('L’adresse de la page est envoyée à Google, qui la traduit. Une page qui demande votre compte ne pourra pas être traduite.',
                    'The page address is sent to Google, which translates it. A page that needs your account cannot be translated.'),
                style: TextStyle(fontSize: 13, height: 1.45, color: c.discret)),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t('Annuler', 'Cancel')))],
      ),
    );
    if (vers != null) nav.traduire(o, vers);
  }

  void _basculerBarre() => nav.regler(barreFavoris: !nav.barreFavoris);

  void _zoomer(int Function(int) f) {
    final o = nav.actif;
    if (o.affichage == Affichage.page) nav.zoomer(o, f(o.zoom).clamp(50, 200));
  }

  void _decaler(int d) => nav.activer(nav.onglets[(nav.onglets.indexOf(nav.actif) + d) % nav.onglets.length]);

  Future<void> _telechargements() async {
    if (!await Plateforme.voirTelechargements() && mounted) {
      _message(Message.telechargementLance, t('Ouvrez le dossier Téléchargements de votre appareil', 'Open your device’s Downloads folder'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = nav.actif;
    if (_rechercheDans != null && _rechercheDans != o) _rechercheDans = null;
    final sombre = Theme.of(context).brightness == Brightness.dark || o.prive;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (fait, _) {
        if (fait) return;
        if (_rechercheDans != null) return _finRecherche();
        if (!nav.reculer(o)) SystemNavigator.pop();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (sombre ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent),
        child: CallbackShortcuts(
          bindings: _raccourcis(),
          child: Focus(
            autofocus: true,
            child: LayoutBuilder(builder: (context, k) => k.maxWidth > 700 ? _large(o) : _etroit(o)),
          ),
        ),
      ),
    );
  }

  Map<ShortcutActivator, VoidCallback> _raccourcis() => {
        const SingleActivator(LogicalKeyboardKey.keyT, control: true): nav.nouvelOnglet,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true, shift: true): () => nav.nouvelOnglet(prive: true),
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () => nav.fermer(nav.actif),
        const SingleActivator(LogicalKeyboardKey.keyL, control: true): _saisir,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          if (nav.actif.affichage == Affichage.page) _chercherDansPage();
        },
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): () => nav.recharger(nav.actif),
        const SingleActivator(LogicalKeyboardKey.f5): () => nav.recharger(nav.actif),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () => nav.reculer(nav.actif),
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () => nav.avancer(nav.actif),
        const SingleActivator(LogicalKeyboardKey.tab, control: true): () => _decaler(1),
        const SingleActivator(LogicalKeyboardKey.tab, control: true, shift: true): () => _decaler(-1),
        const SingleActivator(LogicalKeyboardKey.keyT, control: true, shift: true): nav.rouvrir,
        if (Plateforme.estBureau) const SingleActivator(LogicalKeyboardKey.keyP, control: true): _imprimer,
        // Ctrl+1 à 8 : cet onglet ; Ctrl+9 : le dernier. Lu sur la position des
        // touches, pour marcher aussi sur un clavier AZERTY.
        for (final (i, k) in const [
          PhysicalKeyboardKey.digit1, PhysicalKeyboardKey.digit2, PhysicalKeyboardKey.digit3, PhysicalKeyboardKey.digit4,
          PhysicalKeyboardKey.digit5, PhysicalKeyboardKey.digit6, PhysicalKeyboardKey.digit7, PhysicalKeyboardKey.digit8,
          PhysicalKeyboardKey.digit9,
        ].indexed)
          _TouchePhysique(k): () {
            final n = nav.onglets.length;
            if (i == 8 || i < n) nav.activer(nav.onglets[i == 8 ? n - 1 : i]);
          },
        const SingleActivator(LogicalKeyboardKey.keyD, control: true): () {
          final o = nav.actif;
          if (o.affichage == Affichage.page) nav.basculerFavori(o.url, o.titre);
        },
        const SingleActivator(LogicalKeyboardKey.keyH, control: true): () => ouvrirPanneau(context, Panneau.historique),
        const SingleActivator(LogicalKeyboardKey.keyJ, control: true): _telechargements,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true, shift: true): _basculerBarre,
        const CharacterActivator('+', control: true): () => _zoomer((z) => z + 10),
        const CharacterActivator('-', control: true): () => _zoomer((z) => z - 10),
        const SingleActivator(LogicalKeyboardKey.numpadAdd, control: true): () => _zoomer((z) => z + 10),
        const SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true): () => _zoomer((z) => z - 10),
        const SingleActivator(LogicalKeyboardKey.digit0, control: true): () => _zoomer((_) => 100),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_rechercheDans != null) _finRecherche();
        },
      };

  // ---- Grand écran ----

  static final _themePrive = themeBasyam(Brightness.dark);
  final _cleOmnibox = GlobalKey();

  bool get _bureau => MediaQuery.sizeOf(context).width > 700;

  /// Sur grand écran, la barre d'un onglet privé est sombre dans les deux thèmes.
  Teintes _teintes(Onglet o) => o.prive && _bureau ? Teintes.sombre : Teintes.de(context);

  /// Place de la barre d'adresse : la saisie et la bulle du site s'y accrochent.
  Rect? get _placeOmnibox {
    final b = _cleOmnibox.currentContext?.findRenderObject();
    return b is RenderBox && b.hasSize ? b.localToGlobal(Offset.zero) & b.size : null;
  }

  Widget _large(Onglet o) {
    final c = _teintes(o);
    final fenetre = Scaffold(
      body: SafeArea(
        child: Column(children: [
          const BandeOnglets(),
          ListenableBuilder(
            listenable: o,
            builder: (context, _) => Container(
              color: c.barre,
              padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
              child: Row(children: [
                _bouton(Icons.arrow_back_rounded, t('Précédent (Alt+←)', 'Back (Alt+←)'), o.affichage == Affichage.accueil ? null : () => nav.reculer(o)),
                _bouton(Icons.arrow_forward_rounded, t('Suivant (Alt+→)', 'Forward (Alt+→)'), o.peutAvancer ? () => nav.avancer(o) : null),
                _bouton(o.charge ? Icons.close_rounded : Icons.refresh_rounded, o.charge ? t('Arrêter', 'Stop') : t('Actualiser (Ctrl+R)', 'Reload (Ctrl+R)'),
                    o.affichage == Affichage.accueil ? null : () => nav.recharger(o)),
                _bouton(Icons.home_outlined, t('Accueil', 'Home'), () => nav.accueil(o)),
                const SizedBox(width: 6),
                Expanded(child: KeyedSubtree(key: _cleOmnibox, child: _omnibox(o))),
                const SizedBox(width: 6),
                _menu(o),
              ]),
            ),
          ),
          if (nav.barreFavoris && nav.favoris.isNotEmpty) _barreFavoris(o, c),
          _Avancement(o, bureau: true),
          _Bandeau(o, bureau: true),
          if (_rechercheDans == o) _barreRecherche(),
          Expanded(child: _contenu()),
          if (_annonce case final a?) _bandeAnnonce(a),
        ]),
      ),
    );
    return o.prive ? Theme(data: _themePrive, child: fenetre) : fenetre;
  }

  Widget _barreFavoris(Onglet o, Teintes c) => Container(
        height: 32,
        color: c.barre,
        padding: const EdgeInsets.only(bottom: 4),
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          children: [
            for (final f in nav.favoris)
              Listener(
                key: ValueKey('favori-${f.url}'),
                onPointerDown: (e) {
                  if (e.buttons == kMiddleMouseButton) nav.nouvelOnglet(url: f.url, prive: o.prive);
                },
                child: Material(
                  type: MaterialType.transparency,
                  child: Tooltip(
                    message: f.url,
                    waitDuration: const Duration(milliseconds: 700),
                    child: InkWell(
                      onTap: () => nav.ouvrir(o, f.url),
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        child: Row(children: [
                          Pastille(f.url, taille: 16, nue: true, nom: f.titre),
                          const SizedBox(width: 7),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 150),
                            child: Text(f.titre.isEmpty ? hoteDe(f.url) : f.titre,
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.encre)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  // ---- Téléphone ----

  Widget _etroit(Onglet o) {
    final c = Teintes.de(context), prive = o.prive;
    return Scaffold(
      backgroundColor: prive ? Teintes.cadrePrive : c.barre,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          if (o.affichage != Affichage.accueil || prive)
            Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 6), child: _omnibox(o))
          else
            ListenableBuilder(
                listenable: o,
                builder: (context, _) => o.affichage == Affichage.accueil
                    ? const SizedBox.shrink()
                    : Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 6), child: _omnibox(o))),
          _Avancement(o),
          _Bandeau(o),
          if (_rechercheDans == o) _barreRecherche(),
          Expanded(child: _contenu()),
          if (_annonce case final a?) _bandeAnnonce(a),
          _barreBas(o),
        ]),
      ),
    );
  }

  Widget _barreBas(Onglet o) {
    final c = Teintes.de(context), couleur = o.prive ? Colors.white : c.encre;
    return ListenableBuilder(
      listenable: o,
      builder: (context, _) => Container(
        decoration: BoxDecoration(
            color: o.prive ? Teintes.cadrePrive : c.barre, border: Border(top: BorderSide(color: o.prive ? Colors.transparent : c.trait))),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 54,
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _bouton(Icons.arrow_back_rounded, t('Précédent', 'Back'), o.affichage == Affichage.accueil ? null : () => nav.reculer(o), couleur: couleur),
              _bouton(Icons.arrow_forward_rounded, t('Suivant', 'Forward'), o.peutAvancer ? () => nav.avancer(o) : null, couleur: couleur),
              _bouton(Icons.search_rounded, t('Rechercher', 'Search'), _saisir, couleur: couleur),
              Semantics(
                button: true,
                label: t('Onglets ouverts : ${nav.onglets.length}', 'Open tabs: ${nav.onglets.length}'),
                excludeSemantics: true,
                child: InkResponse(
                  key: const Key('compteur-onglets'),
                  onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PageOnglets())),
                  child: SizedBox.square(
                    dimension: 48,
                    child: Center(
                      child: Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(border: Border.all(color: couleur, width: 2), borderRadius: BorderRadius.circular(7)),
                        child: Text(nav.onglets.length > 99 ? '99' : '${nav.onglets.length}',
                            style: TextStyle(fontSize: 12, height: 1, fontWeight: FontWeight.w700, color: couleur)),
                      ),
                    ),
                  ),
                ),
              ),
              _menu(o, couleur: couleur),
            ]),
          ),
        ),
      ),
    );
  }

  // ---- Éléments partagés ----

  Widget _bouton(IconData i, String aide, VoidCallback? f, {Color? couleur}) {
    final c = couleur ?? _teintes(nav.actif).encre, icone = Icon(i, size: _bureau ? 20 : 22, color: f == null ? c.withValues(alpha: .35) : c);
    if (!_bureau) return IconButton(tooltip: aide, onPressed: f, icon: icone);
    return IconButton(
        tooltip: aide, onPressed: f, icon: icone, padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap));
  }

  Widget _omnibox(Onglet o) {
    final c = _teintes(o), bureau = _bureau, haut = bureau ? 36.0 : 44.0;
    return ListenableBuilder(
      listenable: o,
      builder: (context, _) {
        final (icone, couleur, libelle) = signalSecurite(o, c);
        final adresse = switch (o.affichage) {
          Affichage.accueil => '',
          Affichage.alerte => o.alerte!.adresse,
          Affichage.erreur => o.erreurPage!.url,
          Affichage.page => o.url,
        };
        final page = o.affichage == Affichage.page;
        final appuye = page && (couleur != c.discret);
        return Material(
          color: c.champ,
          borderRadius: BorderRadius.circular(haut / 2),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: haut,
            child: Row(children: [
              Semantics(
                button: page,
                label: libelle,
                excludeSemantics: true,
                child: InkWell(
                  key: const Key('icone-securite'),
                  onTap: page ? () => feuilleSite(context, nav, o, ancre: bureau ? _placeOmnibox : null) : _saisir,
                  child: SizedBox(
                    height: haut,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14, right: 8),
                      child: Row(children: [
                        Icon(icone, size: bureau ? 17 : 19, color: couleur),
                        if (appuye && bureau) ...[
                          const SizedBox(width: 6),
                          Text(libelle, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: couleur)),
                          const SizedBox(width: 4),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  key: const Key('omnibox'),
                  onTap: _saisir,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: adresse.isEmpty
                        ? Text(t('Rechercher ou saisir une adresse', 'Search or type an address'),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: bureau ? 14 : 15, color: c.discret))
                        : AdresseLisible(adresse, taille: bureau ? 14 : 15),
                  ),
                ),
              ),
              if (page) ...[
                IconButton(
                  key: const Key('etoile'),
                  visualDensity: bureau ? VisualDensity.compact : null,
                  tooltip: nav.estFavori(o.url) ? t('Retirer des favoris', 'Remove bookmark') : t('Ajouter aux favoris', 'Bookmark'),
                  onPressed: () => nav.basculerFavori(o.url, o.titre),
                  icon: Icon(nav.estFavori(o.url) ? Icons.star_rounded : Icons.star_outline_rounded, size: bureau ? 19 : 21, color: nav.estFavori(o.url) ? c.accent : c.discret),
                ),
                if (!bureau)
                  IconButton(
                    tooltip: o.charge ? t('Arrêter', 'Stop') : t('Actualiser', 'Reload'),
                    onPressed: () => nav.recharger(o),
                    icon: Icon(o.charge ? Icons.close_rounded : Icons.refresh_rounded, size: 21, color: c.discret),
                  ),
              ],
            ]),
          ),
        );
      },
    );
  }

  Widget _bandeAnnonce(String texte) => Semantics(
        liveRegion: true,
        child: Container(
          width: double.infinity,
          color: const Color(0xFF2A2C3A),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          child: Text(texte, style: const TextStyle(color: Colors.white, fontSize: 14)),
        ),
      );

  Widget _barreRecherche() {
    final c = _teintes(nav.actif);
    return Container(
      color: c.barre,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _champRecherche,
            autofocus: true,
            onChanged: (_) => _chercher(),
            onSubmitted: (_) => _chercher(),
            decoration: InputDecoration(border: InputBorder.none, hintText: t('Rechercher dans la page', 'Find in page')),
          ),
        ),
        if (_resultats != null && _champRecherche.text.isNotEmpty)
          Text(t('$_resultats résultat${_resultats! > 1 ? 's' : ''}', '$_resultats match${_resultats! > 1 ? 'es' : ''}'), style: TextStyle(color: c.discret)),
        _bouton(Icons.keyboard_arrow_up_rounded, t('Précédent', 'Previous'), () => _chercher(suivant: false)),
        _bouton(Icons.keyboard_arrow_down_rounded, t('Suivant', 'Next'), _chercher),
        _bouton(Icons.close_rounded, t('Fermer', 'Close'), _finRecherche),
      ]),
    );
  }

  Widget _menu(Onglet o, {Color? couleur}) {
    final c = _teintes(o), bureau = _bureau;
    PopupMenuItem<VoidCallback> ligne(IconData i, String l, VoidCallback f, {Widget? fin, String? touches}) => PopupMenuItem(
          value: f,
          height: bureau ? 36 : kMinInteractiveDimension,
          child: Row(children: [
            Icon(i, size: bureau ? 18 : 21, color: c.discret),
            const SizedBox(width: 14),
            Expanded(child: Text(l, style: bureau ? TextStyle(fontSize: 13.5, fontWeight: FontWeight.w400, color: c.encre) : null)),
            if (bureau && touches != null) Text(touches, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: c.discret)),
            ?fin,
          ]),
        );
    return PopupMenuButton<VoidCallback>(
      key: const Key('menu'),
      tooltip: t('Menu', 'Menu'),
      icon: Icon(Icons.more_vert_rounded, size: bureau ? 20 : 22, color: couleur ?? c.encre),
      position: bureau ? PopupMenuPosition.under : null,
      padding: bureau ? EdgeInsets.zero : const EdgeInsets.all(8),
      shape: bureau ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: c.trait)) : null,
      constraints: BoxConstraints(minWidth: bureau ? 320 : 280),
      onSelected: (f) => f(),
      itemBuilder: (_) {
        final page = o.affichage == Affichage.page;
        return [
          ligne(Icons.add_rounded, t('Nouvel onglet', 'New tab'), nav.nouvelOnglet, touches: 'Ctrl+T'),
          ligne(Icons.visibility_off_rounded, t('Nouvel onglet privé', 'New private tab'), () => nav.nouvelOnglet(prive: true), touches: t('Ctrl+Maj+N', 'Ctrl+Shift+N')),
          if (nav.peutRouvrir)
            ligne(Icons.restore_page_outlined, t('Rouvrir l’onglet fermé', 'Reopen closed tab'), nav.rouvrir, touches: t('Ctrl+Maj+T', 'Ctrl+Shift+T')),
          const PopupMenuDivider(),
          if (page) ...[
            ligne(Icons.find_in_page_rounded, t('Rechercher dans la page', 'Find in page'), _chercherDansPage, touches: 'Ctrl+F'),
            if (nav.peutTraduire(o)) ligne(Icons.translate_rounded, t('Traduire la page', 'Translate page'), _traduire),
            ligne(nav.estEpingle(o.url) ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                nav.estEpingle(o.url) ? t('Retirer de l’accueil', 'Remove from home') : t('Épingler à l’accueil', 'Pin to home'),
                () => nav.estEpingle(o.url) ? nav.desepingler(o.url) : nav.epingler(o.url, o.titre)),
            ligne(Icons.share_rounded, t('Partager', 'Share'), () async {
              if (!await Plateforme.partager(o.url)) _message(Message.telechargementLance, t('Adresse copiée', 'Address copied'));
            }),
            if (Plateforme.estBureau) ligne(Icons.print_outlined, t('Imprimer ou enregistrer en PDF', 'Print or save as PDF'), _imprimer, touches: 'Ctrl+P'),
            PopupMenuItem(
              enabled: false,
              height: bureau ? 40 : kMinInteractiveDimension,
              child: ListenableBuilder(
                listenable: o,
                builder: (context, _) => Row(children: [
                  Icon(Icons.zoom_in_rounded, size: bureau ? 18 : 21, color: c.discret),
                  const SizedBox(width: 14),
                  Expanded(child: Text('Zoom', maxLines: 1, overflow: TextOverflow.ellipsis, style: bureau ? TextStyle(fontSize: 13.5, fontWeight: FontWeight.w400, color: c.encre) : TextStyle(color: c.encre))),
                  _bouton(Icons.remove_rounded, t('Réduire', 'Zoom out'), o.zoom > 50 ? () => nav.zoomer(o, o.zoom - 10) : null),
                  Text('${o.zoom} %', style: TextStyle(fontSize: bureau ? 13 : null, color: c.encre)),
                  _bouton(Icons.add_rounded, t('Agrandir', 'Zoom in'), o.zoom < 200 ? () => nav.zoomer(o, o.zoom + 10) : null),
                ]),
              ),
            ),
            if (Plateforme.gereNavigateurParDefaut)
              ligne(Icons.desktop_windows_rounded, t('Version ordinateur', 'Desktop site'), () => nav.basculerBureau(o),
                  fin: o.bureau ? Icon(Icons.check_rounded, size: 20, color: c.accent) : null),
            const PopupMenuDivider(),
          ],
          ligne(Icons.account_balance_rounded, t('Services de l’État', 'Government services'), () => ouvrirPanneau(context, Panneau.services)),
          ligne(Icons.star_rounded, t('Favoris', 'Bookmarks'), () => ouvrirPanneau(context, Panneau.favoris)),
          if (bureau)
            ligne(Icons.bookmarks_outlined, t('Barre de favoris', 'Bookmarks bar'), _basculerBarre,
                touches: t('Ctrl+Maj+B', 'Ctrl+Shift+B'), fin: nav.barreFavoris ? Padding(padding: const EdgeInsets.only(left: 8), child: Icon(Icons.check_rounded, size: 16, color: c.accent)) : null),
          ligne(Icons.history_rounded, t('Historique', 'History'), () => ouvrirPanneau(context, Panneau.historique), touches: 'Ctrl+H'),
          ligne(Icons.download_rounded, t('Téléchargements', 'Downloads'), _telechargements, touches: 'Ctrl+J'),
          ligne(Icons.shield_rounded, t('État de la protection', 'Protection status'), () => ouvrirPanneau(context, Panneau.securite)),
          ligne(Icons.settings_rounded, t('Réglages', 'Settings'), () => ouvrirPanneau(context, Panneau.reglages)),
        ];
      },
    );
  }

  /// Seul l'onglet actif est dessiné ; les autres gardent leur moteur hors écran.
  Widget _contenu() => IndexedStack(
        index: nav.onglets.indexOf(nav.actif),
        sizing: StackFit.expand,
        children: [
          for (final o in nav.onglets)
            KeyedSubtree(
              key: ValueKey(o.id),
              child: ListenableBuilder(
                listenable: o,
                builder: (context, _) {
                  final vue = o.moteur?.vue;
                  return Stack(fit: StackFit.expand, children: [
                    if (vue != null) Offstage(offstage: o.affichage != Affichage.page, child: Plateforme.pageAuDessus ? VuePage(key: ObjectKey(o.moteur), moteur: o.moteur!, superpositions: widget.superpositions) : vue),
                    switch (o.affichage) {
                      Affichage.accueil => PageAccueil(onglet: o, surRecherche: () => _saisir(o)),
                      Affichage.alerte => PageAlerte(onglet: o),
                      Affichage.erreur => PageErreur(onglet: o),
                      Affichage.page => vue == null ? ColoredBox(color: Teintes.de(context).page) : const SizedBox.shrink(),
                    },
                  ]);
                },
              ),
            ),
        ],
      );
}

class _Avancement extends StatelessWidget {
  const _Avancement(this.o, {this.bureau = false});
  final Onglet o;
  final bool bureau;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: o,
        builder: (context, _) => SizedBox(
          height: bureau ? 2 : 3,
          child: o.charge
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedFractionallySizedBox(
                    duration: const Duration(milliseconds: 200),
                    widthFactor: o.avancement / 100,
                    child: const DecoratedBox(decoration: BoxDecoration(gradient: Teintes.signature), child: SizedBox.expand()),
                  ),
                )
              : bureau
                  ? DecoratedBox(
                      decoration: BoxDecoration(color: Teintes.de(context).barre, border: Border(bottom: BorderSide(color: Teintes.de(context).trait))))
                  : ColoredBox(color: o.prive ? Teintes.cadrePrive : Teintes.de(context).barre),
        ),
      );
}

/// Bandeau hors de la page : service officiel, ou site ouvert malgré l'alerte.
class _Bandeau extends StatelessWidget {
  const _Bandeau(this.o, {this.bureau = false});
  final Onglet o;

  /// Sur grand écran, la barre d'adresse dit déjà « Service officiel ».
  final bool bureau;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: o,
        builder: (context, _) {
          final nav = PorteeNav.de(context), c = Teintes.de(context), a = o.analyse;
          if (a == null) return const SizedBox.shrink();
          final risque = a.verdict == Verdict.fraude || a.verdict == Verdict.suspect;
          final service = !bureau && a.verdict == Verdict.officiel && !o.estHttp ? nav.garde.service(a.officiel) : null;
          if (!risque && o.originale != null) return _BandeTraduction(o);
          if (!risque && service == null) return const SizedBox.shrink();
          final couleur = risque ? c.danger : c.sur;
          return Material(
            color: Color.alphaBlend(couleur.withValues(alpha: .13), c.barre),
            child: InkWell(
              onTap: () => feuilleSite(context, nav, o),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: Row(children: [
                  Icon(risque ? Icons.gpp_maybe_rounded : Icons.verified_rounded, size: 18, color: couleur),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        risque
                            ? t('Site à risque : ne saisissez aucune information', 'Risky site: do not enter any information')
                            : t('Service officiel de l’État · ${service!.institution}', 'Official government service · ${service.institution}'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: couleur)),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: couleur),
                ]),
              ),
            ),
          );
        },
      );
}

class _BandeTraduction extends StatelessWidget {
  const _BandeTraduction(this.o);
  final Onglet o;
  @override
  Widget build(BuildContext context) {
    final c = Teintes.de(context);
    return Container(
      color: Color.alphaBlend(c.accent.withValues(alpha: .1), c.barre),
      padding: const EdgeInsets.only(left: 16, right: 8),
      child: Row(children: [
        Icon(Icons.translate_rounded, size: 18, color: c.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Text(t('Traduite par Google : n’y saisissez pas de mot de passe', 'Translated by Google: do not type passwords here'),
              maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.encre)),
        ),
        TextButton(onPressed: () => PorteeNav.de(context).voirOriginal(o), child: Text(t('Voir l’original', 'Show original'))),
      ]),
    );
  }
}

/// Ctrl + une touche désignée par sa place sur le clavier.
class _TouchePhysique extends ShortcutActivator {
  const _TouchePhysique(this.touche);
  final PhysicalKeyboardKey touche;

  @override
  bool accepts(KeyEvent e, HardwareKeyboard k) =>
      e is KeyDownEvent && e.physicalKey == touche && k.isControlPressed && !k.isShiftPressed && !k.isAltPressed;
  @override
  String debugDescribeKeys() => 'Ctrl + ${touche.debugName}';
}
