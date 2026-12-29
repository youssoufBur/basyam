import 'package:flutter/material.dart';

import '../navigateur.dart';
import '../securite/garde.dart';
import 'commun.dart';
import 'panneaux.dart';
import 'theme.dart';

class PageAccueil extends StatelessWidget {
  const PageAccueil({super.key, required this.onglet, required this.surRecherche});
  final Onglet onglet;
  final VoidCallback surRecherche;

  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context);
    if (onglet.prive) return _Prive(surRecherche: surRecherche);
    return DecoratedBox(
      decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: c.ciel)),
      child: LayoutBuilder(builder: (context, k) {
        final large = k.maxWidth > 700;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, large ? 56 : 28, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _Marque(large: large),
                SizedBox(height: large ? 32 : 24),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: CadreRecherche(
                      hauteur: 58,
                      child: Semantics(
                        button: true,
                        child: InkWell(
                          key: const Key('recherche-accueil'),
                          onTap: surRecherche,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Row(children: [
                              Icon(Icons.search_rounded, color: c.accent),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(t('Rechercher ou saisir une adresse', 'Search or type an address'),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, color: c.discret)),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: _Raccourcis(onglet: onglet))),
                const SizedBox(height: 20),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: _AccesAnnuaire(nombre: nav.listes.services.length),
                  ),
                ),
                const SizedBox(height: 28),
                _EtatProtection(nav: nav),
              ]),
            ),
          ),
        );
      }),
    );
  }
}

class _Marque extends StatelessWidget {
  const _Marque({required this.large});
  final bool large;
  @override
  Widget build(BuildContext context) {
    final c = Teintes.de(context);
    final nom = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      FittedBox(
          child: Text('Basyam',
              style: TextStyle(fontSize: large ? 48 : 36, height: 1.05, fontWeight: FontWeight.w800, letterSpacing: -1.2, color: c.encre))),
      Text(t('Naviguez, explorez, protégez', 'Browse, explore, stay safe'),
          style: TextStyle(fontSize: large ? 16 : 14, color: c.discret)),
    ]);
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Image.asset('assets/logo_fox.png', width: large ? 104 : 76, height: large ? 104 : 76, filterQuality: FilterQuality.medium),
      SizedBox(width: large ? 20 : 14),
      Flexible(child: nom),
    ]);
  }
}

/// Entrée unique vers l'annuaire : l'accueil reste léger quel que soit le
/// nombre de services inscrits.
class _AccesAnnuaire extends StatelessWidget {
  const _AccesAnnuaire({required this.nombre});
  final int nombre;
  @override
  Widget build(BuildContext context) {
    final c = Teintes.de(context);
    return Material(
      color: c.barre,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: c.trait)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('acces-annuaire'),
        onTap: () => ouvrirPanneau(context, Panneau.services),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
          child: Row(children: [
            Icon(Icons.account_balance_rounded, color: c.sur),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t('Services de l’État', 'Government services'),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.encre)),
                const SizedBox(height: 2),
                Text(t('$nombre sites vérifiés, classés par institution', '$nombre verified sites, by institution'),
                    style: TextStyle(fontSize: 13, color: c.discret)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: c.discret),
          ]),
        ),
      ),
    );
  }
}

/// Grille de l'accueil : épinglés, puis plus visités, puis sites proposés.
class _Raccourcis extends StatelessWidget {
  const _Raccourcis({required this.onglet});
  final Onglet onglet;

  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context);
    return LayoutBuilder(builder: (context, k) {
      final echelle = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
      final colonnes = (k.maxWidth / (76 * echelle)).floor().clamp(3, k.maxWidth > 560 ? 8 : 4);
      final largeur = k.maxWidth / colonnes;
      return Wrap(children: [
        for (final r in nav.raccourcis())
          SizedBox(
            width: largeur,
            child: _Case(
              key: ValueKey('raccourci-${r.url}'),
              image: Stack(clipBehavior: Clip.none, children: [
                Pastille(r.url, taille: 54, demander: true, nom: r.titre),
                if (r.epingle)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(color: c.barre, shape: BoxShape.circle),
                      child: Icon(Icons.push_pin_rounded, size: 12, color: c.accent),
                    ),
                  ),
              ]),
              texte: r.titre,
              surTouche: () => nav.ouvrir(onglet, r.url),
              surAppuiLong: () => _options(context, nav, r),
            ),
          ),
        SizedBox(
          width: largeur,
          child: _Case(
            key: const Key('ajouter-raccourci'),
            image: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.champ),
              child: Icon(Icons.add_rounded, color: c.accent),
            ),
            texte: t('Ajouter', 'Add'),
            surTouche: () => _ajouter(context, nav),
          ),
        ),
      ]);
    });
  }

  void _options(BuildContext context, Navigateur nav, Raccourci r) => showModalBottomSheet<void>(
        context: context,
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (context) {
          void faire(VoidCallback f) {
            Navigator.pop(context);
            f();
          }

          return SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(leading: Pastille(r.url, nom: r.titre), title: Text(r.titre), subtitle: Text(Uri.parse(r.url).host)),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.push_pin_outlined),
                title: Text(r.epingle ? t('Ne plus épingler', 'Unpin') : t('Épingler', 'Pin')),
                onTap: () => faire(() => r.epingle ? nav.desepingler(r.url) : nav.epingler(r.url, r.titre)),
              ),
              ListTile(
                leading: const Icon(Icons.add_rounded),
                title: Text(t('Ouvrir dans un nouvel onglet', 'Open in new tab')),
                onTap: () => faire(() => nav.nouvelOnglet(url: r.url)),
              ),
              ListTile(
                leading: const Icon(Icons.close_rounded),
                title: Text(t('Retirer de l’accueil', 'Remove from home')),
                onTap: () => faire(() => nav.retirerRaccourci(r)),
              ),
            ]),
          );
        },
      );

  Future<void> _ajouter(BuildContext context, Navigateur nav) =>
      showDialog<void>(context: context, builder: (_) => _DialogueAjout(nav: nav));
}

class _DialogueAjout extends StatefulWidget {
  const _DialogueAjout({required this.nav});
  final Navigateur nav;
  @override
  State<_DialogueAjout> createState() => _DialogueAjoutState();
}

class _DialogueAjoutState extends State<_DialogueAjout> {
  final _adresse = TextEditingController(), _nom = TextEditingController();
  String? _erreur;

  @override
  void dispose() {
    _adresse.dispose();
    _nom.dispose();
    super.dispose();
  }

  void _valider() {
    final url = widget.nav.adresseSaisie(_adresse.text);
    final d = url == null ? null : widget.nav.garde.evaluer(url);
    final erreur = d == null || d.action == Mesure.refuser || d.action == Mesure.externe
        ? t('Saisissez une adresse, par exemple lefaso.net', 'Enter an address, for example lefaso.net')
        : d.action == Mesure.nonValide
            ? t('Ce site n’est pas dans vos sites validés', 'This site is not on your approved list')
            : d.arrete
                ? t('Ce site est signalé comme trompeur', 'This site is flagged as deceptive')
                : null;
    if (erreur != null) return setState(() => _erreur = erreur);
    widget.nav.epingler(d!.adresse, _nom.text);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(t('Ajouter un raccourci', 'Add a shortcut')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            key: const Key('raccourci-adresse'),
            controller: _adresse,
            autofocus: true,
            autocorrect: false,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: t('Adresse', 'Address'), hintText: 'lefaso.net', errorText: _erreur, errorMaxLines: 3),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nom,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _valider(),
            decoration: InputDecoration(labelText: t('Nom (facultatif)', 'Name (optional)')),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('Annuler', 'Cancel'))),
          FilledButton(onPressed: _valider, child: Text(t('Ajouter', 'Add'))),
        ],
      );
}

class _Case extends StatelessWidget {
  const _Case({super.key, required this.image, required this.texte, required this.surTouche, this.surAppuiLong});
  final Widget image;
  final String texte;
  final VoidCallback surTouche;
  final VoidCallback? surAppuiLong;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: surTouche,
        onLongPress: surAppuiLong,
        onSecondaryTap: surAppuiLong,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(children: [
            image,
            const SizedBox(height: 8),
            Text(texte, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Teintes.de(context).encre)),
          ]),
        ),
      );
}

/// Dit exactement ce qui est actif, sans promesse.
class _EtatProtection extends StatelessWidget {
  const _EtatProtection({required this.nav});
  final Navigateur nav;
  @override
  Widget build(BuildContext context) {
    final c = Teintes.de(context), l = nav.listes;
    final lignes = [
      (true, t('Imitations de sites officiels arrêtées avant chargement', 'Fake official sites stopped before loading')),
      (true, t('HTTPS demandé en priorité sur chaque site', 'HTTPS requested first on every site')),
      (nav.bloquerTraceurs, nav.bloquerTraceurs
          ? t('Traceurs et régies publicitaires connus bloqués', 'Known trackers and ad networks blocked')
          : t('Blocage des traceurs désactivé', 'Tracker blocking is off')),
      (l.numero('officielle') > 0 && !l.perimee, l.numero('officielle') > 0
          ? t('Registre national n° ${l.numero('officielle')}, ${l.services.length} services', 'National registry #${l.numero('officielle')}, ${l.services.length} services')
          : t('Registre livré avec l’application (${l.services.length} services), non synchronisé', 'Registry shipped with the app (${l.services.length} services), not synced')),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (actif, texte) in lignes)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(actif ? Icons.check_rounded : Icons.info_outline_rounded, size: 18, color: actif ? c.sur : c.discret),
            const SizedBox(width: 10),
            Expanded(child: Text(texte, style: TextStyle(fontSize: 13, height: 1.4, color: c.discret))),
          ]),
        ),
    ]);
  }
}

class _Prive extends StatelessWidget {
  const _Prive({required this.surRecherche});
  final VoidCallback surRecherche;
  @override
  Widget build(BuildContext context) {
    const doux = Color(0xFFD9CCF5);
    return ColoredBox(
      color: const Color(0xFF241640),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.visibility_off_rounded, size: 44, color: doux),
              const SizedBox(height: 16),
              Text(t('Navigation privée', 'Private browsing'),
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 12),
              Text(
                  t('L’historique n’est pas enregistré. Les cookies et données des sites restent séparés, puis sont supprimés à la fermeture du dernier onglet privé.',
                      'History is not saved. Cookies and site data are kept separate, then deleted when the last private tab closes.'),
                  style: const TextStyle(fontSize: 15, height: 1.5, color: doux)),
              const SizedBox(height: 10),
              Text(
                  t('Votre opérateur, votre employeur et les sites visités peuvent toujours voir votre activité. Les fichiers téléchargés sont conservés.',
                      'Your operator, your employer and the sites you visit can still see your activity. Downloaded files are kept.'),
                  style: const TextStyle(fontSize: 15, height: 1.5, color: doux)),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: surRecherche,
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD9CCF5), foregroundColor: const Color(0xFF241640),
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16)),
                icon: const Icon(Icons.search_rounded),
                label: Text(t('Rechercher en privé', 'Search privately')),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
