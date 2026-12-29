import 'dart:async';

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
    ouvrirSaisie(context, nav, o, initial: initial);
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
        const SingleActivator(LogicalKeyboardKey.tab, control: true): () =>
            nav.activer(nav.onglets[(nav.onglets.indexOf(nav.actif) + 1) % nav.onglets.length]),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_rechercheDans != null) _finRecherche();
        },
      };

  // ---- Grand écran ----

  Widget _large(Onglet o) {
    final c = Teintes.de(context);
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          const BandeOnglets(),
          ListenableBuilder(
            listenable: o,
            builder: (context, _) => Container(
              color: c.barre,
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: Row(children: [
                _bouton(Icons.arrow_back_rounded, t('Précédent', 'Back'), o.affichage == Affichage.accueil ? null : () => nav.reculer(o)),
                _bouton(Icons.arrow_forward_rounded, t('Suivant', 'Forward'), o.peutAvancer ? () => nav.avancer(o) : null),
                _bouton(o.charge ? Icons.close_rounded : Icons.refresh_rounded, o.charge ? t('Arrêter', 'Stop') : t('Actualiser', 'Reload'),
                    o.affichage == Affichage.accueil ? null : () => nav.recharger(o)),
                const SizedBox(width: 6),
                Expanded(child: _omnibox(o)),
                const SizedBox(width: 6),
                _menu(o),
              ]),
            ),
          ),
          _Avancement(o),
          Expanded(
            child: Row(children: [
              _rail(o),
              Expanded(child: Column(children: [_Bandeau(o), if (_rechercheDans == o) _barreRecherche(), Expanded(child: _contenu()), if (_annonce case final a?) _bandeAnnonce(a)])),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _rail(Onglet o) {
    final c = Teintes.de(context);
    Widget bouton(IconData i, String l, VoidCallback f, {bool actif = false}) => Tooltip(
          message: l,
          child: InkWell(
            onTap: f,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 76,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(color: actif ? c.accent.withValues(alpha: .14) : null, borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                Icon(i, size: 22, color: actif ? c.accent : c.discret),
                const SizedBox(height: 4),
                Text(l, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: actif ? c.accent : c.discret)),
              ]),
            ),
          ),
        );
    return Container(
      width: 92,
      decoration: BoxDecoration(color: c.barre, border: Border(right: BorderSide(color: c.trait))),
      child: ListView(padding: const EdgeInsets.all(8), children: [
        bouton(Icons.home_rounded, t('Accueil', 'Home'), () => nav.accueil(o), actif: o.affichage == Affichage.accueil),
        bouton(Icons.account_balance_rounded, 'Services', () => ouvrirPanneau(context, Panneau.services)),
        bouton(Icons.shield_rounded, t('Sécurité', 'Security'), () => ouvrirPanneau(context, Panneau.securite)),
        bouton(Icons.star_rounded, t('Favoris', 'Bookmarks'), () => ouvrirPanneau(context, Panneau.favoris)),
        bouton(Icons.history_rounded, t('Historique', 'History'), () => ouvrirPanneau(context, Panneau.historique)),
        bouton(Icons.download_rounded, t('Fichiers', 'Files'), _telechargements),
        bouton(Icons.settings_rounded, t('Réglages', 'Settings'), () => ouvrirPanneau(context, Panneau.reglages)),
      ]),
    );
  }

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
    final c = couleur ?? Teintes.de(context).encre;
    return IconButton(tooltip: aide, onPressed: f, icon: Icon(i, size: 22, color: f == null ? c.withValues(alpha: .35) : c));
  }

  Widget _omnibox(Onglet o) {
    final c = Teintes.de(context);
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
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: 44,
            child: Row(children: [
              Semantics(
                button: page,
                label: libelle,
                excludeSemantics: true,
                child: InkWell(
                  key: const Key('icone-securite'),
                  onTap: page ? () => feuilleSite(context, nav, o) : _saisir,
                  child: SizedBox(
                    height: 44,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14, right: 8),
                      child: Row(children: [
                        Icon(icone, size: 19, color: couleur),
                        if (appuye && MediaQuery.sizeOf(context).width > 700) ...[
                          const SizedBox(width: 6),
                          Text(libelle, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: couleur)),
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
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: c.discret))
                        : AdresseLisible(adresse),
                  ),
                ),
              ),
              if (page) ...[
                IconButton(
                  tooltip: nav.estFavori(o.url) ? t('Retirer des favoris', 'Remove bookmark') : t('Ajouter aux favoris', 'Bookmark'),
                  onPressed: () => nav.basculerFavori(o.url, o.titre),
                  icon: Icon(nav.estFavori(o.url) ? Icons.star_rounded : Icons.star_outline_rounded, size: 21, color: nav.estFavori(o.url) ? c.accent : c.discret),
                ),
                if (MediaQuery.sizeOf(context).width <= 700)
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
    final c = Teintes.de(context);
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
    final c = Teintes.de(context);
    PopupMenuItem<VoidCallback> ligne(IconData i, String l, VoidCallback f, {Widget? fin}) => PopupMenuItem(
          value: f,
          child: Row(children: [Icon(i, size: 21, color: c.discret), const SizedBox(width: 14), Expanded(child: Text(l)), ?fin]),
        );
    return PopupMenuButton<VoidCallback>(
      key: const Key('menu'),
      tooltip: t('Menu', 'Menu'),
      icon: Icon(Icons.more_vert_rounded, size: 22, color: couleur ?? c.encre),
      constraints: const BoxConstraints(minWidth: 280),
      onSelected: (f) => f(),
      itemBuilder: (_) {
        final page = o.affichage == Affichage.page;
        return [
          ligne(Icons.add_rounded, t('Nouvel onglet', 'New tab'), nav.nouvelOnglet),
          ligne(Icons.visibility_off_rounded, t('Nouvel onglet privé', 'New private tab'), () => nav.nouvelOnglet(prive: true)),
          const PopupMenuDivider(),
          if (page) ...[
            ligne(Icons.find_in_page_rounded, t('Rechercher dans la page', 'Find in page'), _chercherDansPage),
            ligne(nav.estEpingle(o.url) ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                nav.estEpingle(o.url) ? t('Retirer de l’accueil', 'Remove from home') : t('Épingler à l’accueil', 'Pin to home'),
                () => nav.estEpingle(o.url) ? nav.desepingler(o.url) : nav.epingler(o.url, o.titre)),
            ligne(Icons.share_rounded, t('Partager', 'Share'), () async {
              if (!await Plateforme.partager(o.url)) _message(Message.telechargementLance, t('Adresse copiée', 'Address copied'));
            }),
            PopupMenuItem(
              enabled: false,
              child: ListenableBuilder(
                listenable: o,
                builder: (context, _) => Row(children: [
                  Icon(Icons.zoom_in_rounded, size: 21, color: c.discret),
                  const SizedBox(width: 14),
                  Expanded(child: Text('Zoom', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.encre))),
                  _bouton(Icons.remove_rounded, t('Réduire', 'Zoom out'), o.zoom > 50 ? () => nav.zoomer(o, o.zoom - 10) : null),
                  Text('${o.zoom} %', style: TextStyle(color: c.encre)),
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
          ligne(Icons.history_rounded, t('Historique', 'History'), () => ouvrirPanneau(context, Panneau.historique)),
          ligne(Icons.download_rounded, t('Téléchargements', 'Downloads'), _telechargements),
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
  const _Avancement(this.o);
  final Onglet o;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: o,
        builder: (context, _) => SizedBox(
          height: 3,
          child: o.charge
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedFractionallySizedBox(
                    duration: const Duration(milliseconds: 200),
                    widthFactor: o.avancement / 100,
                    child: const DecoratedBox(decoration: BoxDecoration(gradient: Teintes.signature), child: SizedBox.expand()),
                  ),
                )
              : ColoredBox(color: o.prive ? Teintes.cadrePrive : Teintes.de(context).barre),
        ),
      );
}

/// Bandeau hors de la page : service officiel, ou site ouvert malgré l'alerte.
class _Bandeau extends StatelessWidget {
  const _Bandeau(this.o);
  final Onglet o;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: o,
        builder: (context, _) {
          final nav = PorteeNav.de(context), c = Teintes.de(context), a = o.analyse;
          if (a == null) return const SizedBox.shrink();
          final risque = a.verdict == Verdict.fraude || a.verdict == Verdict.suspect;
          final service = a.verdict == Verdict.officiel && !o.estHttp ? nav.garde.service(a.officiel) : null;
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
