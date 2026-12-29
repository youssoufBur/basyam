import 'package:flutter/material.dart';

import '../navigateur.dart';
import '../plateforme.dart';
import '../securite/analyseur.dart';
import '../securite/domaines.dart';
import '../securite/registre.dart';
import 'commun.dart';
import 'theme.dart';

enum Panneau { services, favoris, historique, reglages, securite }

void ouvrirPanneau(BuildContext context, Panneau p) => Navigator.push(
    context,
    MaterialPageRoute<void>(
        builder: (_) => switch (p) {
              Panneau.services => const PageServices(),
              Panneau.favoris => const PageVisites(favoris: true),
              Panneau.historique => const PageVisites(favoris: false),
              Panneau.reglages => const PageReglages(),
              Panneau.securite => const PageSecurite(),
            }));

class _Cadre extends StatelessWidget {
  const _Cadre({required this.titre, required this.child, this.actions});
  final String titre;
  final Widget child;
  final List<Widget>? actions;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(titre), actions: actions),
        body: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: child)),
      );
}

/// Annuaire des services officiels : recherche et classement par institution.
class PageServices extends StatefulWidget {
  const PageServices({super.key});
  @override
  State<PageServices> createState() => _PageServicesState();
}

class _PageServicesState extends State<PageServices> {
  String _filtre = '';
  List<ServiceOfficiel>? _source;

  /// Services triés, avec leur texte de recherche calculé une seule fois.
  List<(ServiceOfficiel, String)> _tries = const [];

  void _preparer(List<ServiceOfficiel> services) {
    if (identical(services, _source)) return;
    _source = services;
    final cles = {for (final s in services) s: '${sansAccent(s.institution)}|${sansAccent(s.description)}|${s.domaine}'};
    _tries = [
      for (final s in services.toList()..sort((a, b) => cles[a]!.compareTo(cles[b]!)))
        (s, sansAccent('${s.description} ${s.domaine} ${s.institution}')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context);
    _preparer(nav.listes.services);
    final mots = sansAccent(_filtre).split(RegExp(r'\s+')).where((m) => m.isNotEmpty);
    // Lignes affichées : un nom d'institution (String) ou un service.
    final lignes = <Object>[];
    String? institution;
    for (final (s, texte) in _tries) {
      if (!mots.every(texte.contains)) continue;
      if (s.institution != institution) {
        institution = s.institution;
        lignes.add(s.institution.isEmpty ? t('Autres services', 'Other services') : s.institution);
      }
      lignes.add(s);
    }
    return _Cadre(
      titre: t('Services de l’État', 'Government services'),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            key: const Key('filtre-services'),
            onChanged: (v) => setState(() => _filtre = v),
            decoration: InputDecoration(
              hintText: t('Impôts, passeport, ministère…', 'Taxes, passport, ministry…'),
              prefixIcon: const Icon(Icons.search_rounded), filled: true, fillColor: c.champ, isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
            ),
          ),
        ),
        Expanded(
          child: lignes.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                        t('Aucun service vérifié pour « $_filtre ». Un site absent de cette liste n’est pas forcément frauduleux.',
                            'No verified service for “$_filtre”. A site missing from this list is not necessarily fraudulent.'),
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.5, color: c.discret)),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: lignes.length,
                  itemBuilder: (context, i) {
                    final l = lignes[i];
                    if (l is! ServiceOfficiel) return _Section('$l');
                    final url = 'https://${l.domaine}', titre = l.description.isEmpty ? l.domaine : l.description;
                    final epingle = nav.estEpingle(url);
                    return ListTile(
                      leading: Pastille(url, nom: titre, demander: true),
                      title: Text(titre, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: l.description.isEmpty ? null : Text(l.domaine),
                      trailing: IconButton(
                        tooltip: epingle ? t('Retirer de l’accueil', 'Remove from home') : t('Épingler à l’accueil', 'Pin to home'),
                        icon: Icon(epingle ? Icons.push_pin_rounded : Icons.push_pin_outlined, color: epingle ? c.accent : c.discret),
                        onPressed: () => epingle ? nav.desepingler(url) : nav.epingler(url, titre),
                      ),
                      onTap: () {
                        Navigator.popUntil(context, (r) => r.isFirst);
                        nav.ouvrir(nav.actif, url);
                      },
                    );
                  }),
        ),
      ]),
    );
  }
}

class PageVisites extends StatefulWidget {
  const PageVisites({super.key, required this.favoris});
  final bool favoris;
  @override
  State<PageVisites> createState() => _PageVisitesState();
}

class _PageVisitesState extends State<PageVisites> {
  String _filtre = '';
  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context);
    final f = sansAccent(_filtre);
    final liste = (widget.favoris ? nav.favoris : nav.historique).where((v) => sansAccent('${v.titre} ${v.url}').contains(f)).toList();
    return _Cadre(
      titre: widget.favoris ? t('Favoris', 'Bookmarks') : t('Historique', 'History'),
      actions: [
        if (!widget.favoris)
          TextButton(onPressed: () => dialogueEffacer(context, nav), child: Text(t('Effacer', 'Clear'))),
        const SizedBox(width: 8),
      ],
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _filtre = v),
            decoration: InputDecoration(
              hintText: t('Filtrer', 'Filter'), prefixIcon: const Icon(Icons.search_rounded), filled: true, fillColor: c.champ, isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
            ),
          ),
        ),
        Expanded(
          child: liste.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                        _filtre.isNotEmpty
                            ? t('Aucun résultat pour « $_filtre ».', 'No match for “$_filtre”.')
                            : widget.favoris
                                ? t('Touchez l’étoile d’une page pour la retrouver ici.', 'Tap the star on a page to find it here.')
                                : t('Les pages visitées apparaîtront ici.', 'Pages you visit will appear here.'),
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: c.discret)),
                  ),
                )
              : ListView.builder(
                  itemCount: liste.length,
                  itemBuilder: (context, i) {
                    final v = liste[i];
                    return ListTile(
                      leading: Pastille(v.url, demander: true),
                      title: Text(v.titre.isEmpty ? v.url : v.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(widget.favoris ? hoteDe(v.url) : '${hoteDe(v.url)} · ${ilYA(v.date)}', maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: IconButton(
                          tooltip: t('Retirer', 'Remove'), icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => widget.favoris ? nav.basculerFavori(v.url, v.titre) : nav.oublierVisite(v)),
                      onTap: () {
                        Navigator.pop(context);
                        nav.ouvrir(nav.actif, v.url);
                      },
                    );
                  }),
        ),
      ]),
    );
  }
}

Future<void> dialogueEffacer(BuildContext context, Navigateur nav) async {
  var historique = true, cookies = false, cache = true;
  final oui = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, maj) => AlertDialog(
        title: Text(t('Effacer les données', 'Clear data')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: historique, onChanged: (v) => maj(() => historique = v!), title: Text(t('Historique', 'History'))),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: cache, onChanged: (v) => maj(() => cache = v!), title: Text(t('Fichiers en cache', 'Cached files'))),
          CheckboxListTile(
              contentPadding: EdgeInsets.zero, value: cookies, onChanged: (v) => maj(() => cookies = v!), title: const Text('Cookies'),
              subtitle: Text(t('Vous serez déconnecté des sites.', 'You will be signed out of sites.'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Annuler', 'Cancel'))),
          FilledButton(onPressed: historique || cookies || cache ? () => Navigator.pop(context, true) : null, child: Text(t('Effacer', 'Clear'))),
        ],
      ),
    ),
  );
  if (oui != true) return;
  await nav.effacer(historiqueAussi: historique, cookies: cookies, cache: cache);
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('Données effacées', 'Data cleared'))));
}

class _Section extends StatelessWidget {
  const _Section(this.titre);
  final String titre;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 6),
        child: Text(titre, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Teintes.de(context).accent)),
      );
}

class PageReglages extends StatelessWidget {
  const PageReglages({super.key});
  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context);
    return _Cadre(
      titre: t('Réglages', 'Settings'),
      child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        _Section(t('Apparence', 'Appearance')),
        _choix(context, t('Thème', 'Theme'), nav.theme,
            {'system': t('Comme l’appareil', 'Same as device'), 'light': t('Clair', 'Light'), 'dark': t('Sombre', 'Dark')}, (v) => nav.regler(theme: v)),
        _choix(context, t('Langue', 'Language'), nav.langue, const {'fr': 'Français', 'en': 'English'}, (v) => nav.regler(langue: v)),
        if (MediaQuery.sizeOf(context).width > 700)
          SwitchListTile(
            value: nav.barreFavoris,
            onChanged: (v) => nav.regler(barreFavoris: v),
            title: Text(t('Afficher la barre de favoris', 'Show bookmarks bar')),
          ),
        _Section(t('Recherche', 'Search')),
        _choix(context, t('Moteur de recherche', 'Search engine'), nav.recherche, {for (final m in moteursRecherche.keys) m: m},
            (v) => nav.regler(recherche: v)),
        _Section(t('Protection', 'Protection')),
        SwitchListTile(
          value: nav.bloquerTraceurs,
          onChanged: (v) => nav.regler(traceurs: v),
          title: Text(t('Bloquer les traceurs', 'Block trackers')),
          subtitle: Text(t('Désactivez si un site s’affiche mal.', 'Turn off if a site looks broken.')),
        ),
        SwitchListTile(
          value: nav.garde.modeStrict,
          onChanged: (v) => nav.regler(strict: v),
          title: Text(t('N’ouvrir que les sites validés', 'Open approved sites only')),
          subtitle: Text(t('Services de l’État et sites que vous validez. Les moteurs de recherche sont aussi concernés.',
              'Government services and sites you approve. This includes search engines.')),
        ),
        for (final d in nav.garde.valides.toList()..sort())
          ListTile(
            contentPadding: const EdgeInsets.only(left: 32, right: 8),
            title: Text(d),
            trailing: IconButton(tooltip: t('Retirer', 'Remove'), icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => nav.retirerValide(d)),
          ),
        ListTile(title: Text(t('État de la protection', 'Protection status')), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => ouvrirPanneau(context, Panneau.securite)),
        _Section(t('Données', 'Data')),
        ListTile(title: Text(t('Effacer les données de navigation', 'Clear browsing data')), onTap: () => dialogueEffacer(context, nav)),
        if (Plateforme.gereNavigateurParDefaut)
          ListTile(title: Text(t('Choisir Basyam comme navigateur par défaut', 'Set Basyam as default browser')), onTap: Plateforme.navigateurParDefaut),
      ]),
    );
  }

  Widget _choix(BuildContext context, String titre, String valeur, Map<String, String> options, void Function(String) surChoix) => ListTile(
        title: Text(titre),
        subtitle: Text(options[valeur] ?? valeur),
        onTap: () async {
          final v = await showDialog<String>(
            context: context,
            builder: (context) => SimpleDialog(title: Text(titre), children: [
              for (final e in options.entries)
                ListTile(
                    title: Text(e.value), trailing: e.key == valeur ? Icon(Icons.check_rounded, color: Teintes.de(context).accent) : null,
                    onTap: () => Navigator.pop(context, e.key)),
            ]),
          );
          if (v != null) surChoix(v);
        },
      );
}

class PageSecurite extends StatelessWidget {
  const PageSecurite({super.key});
  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context), l = nav.listes;
    final numero = l.numero('officielle');
    return _Cadre(
      titre: t('État de la protection', 'Protection status'),
      child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        _Section(t('Registre national', 'National registry')),
        ListTile(
          leading: Icon(numero > 0 && !l.perimee ? Icons.verified_user_rounded : Icons.inventory_2_rounded, color: numero > 0 ? c.sur : c.discret),
          title: Text(numero > 0 ? t('Liste signée n° $numero', 'Signed list #$numero') : t('Liste livrée avec l’application', 'List shipped with the app')),
          subtitle: Text([
            t('${l.services.length} services officiels, ${l.listeNoire.length} sites bloqués', '${l.services.length} official services, ${l.listeNoire.length} blocked sites'),
            if (!l.serveurConfigure) t('Aucun serveur de listes n’est configuré dans cette version.', 'No list server is configured in this build.'),
            if (l.derniereVerification case final d?) t('Vérifiée ${ilYA(d)}', 'Checked ${ilYA(d)}'),
            if (l.derniereErreur case final e?) t('Dernière mise à jour refusée : $e', 'Last update rejected: $e'),
            if (l.perimee) t('Liste périmée : mise à jour nécessaire.', 'List expired: update needed.'),
          ].join('\n')),
          isThreeLine: true,
          trailing: l.serveurConfigure
              ? IconButton(tooltip: t('Mettre à jour', 'Update'), onPressed: nav.synchroniser, icon: const Icon(Icons.sync_rounded))
              : null,
        ),
        ListTile(
          leading: const Icon(Icons.account_balance_rounded),
          title: Text(t('Voir les services reconnus', 'See recognised services')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => ouvrirPanneau(context, Panneau.services),
        ),
      ]),
    );
  }
}

/// Détails du site, ouverts depuis l'icône de sécurité.
/// Sur grand écran, bulle placée sous la barre d'adresse ([ancre]).
void feuilleSite(BuildContext context, Navigateur nav, Onglet o, {Rect? ancre}) {
  final c = Teintes.de(context), a = o.analyse;
  final (icone, couleur, libelle) = signalSecurite(o, c);
  final service = a?.verdict == Verdict.officiel ? nav.garde.service(a?.officiel) : null;
  final hote = hoteDe(o.url), uni = enUnicode(hote);
  Widget details(BuildContext context) => SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, ancre == null ? 0 : 20, 20, ancre == null ? 20 : 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Icon(icone, size: 32, color: couleur),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(libelle, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c.encre)),
                Text(uni == hote ? hote : '$uni ($hote)', style: TextStyle(color: c.discret)),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          Text(
              service != null
                  ? t('Inscrit au registre national. Institution : ${service.institution}.', 'Listed in the national registry. Institution: ${service.institution}.')
                  : a?.verdict == Verdict.gouvernemental
                      ? t('Adresse de la zone .gov.bf, mais ce service n’est pas encore inscrit au registre.', 'Address in the .gov.bf zone, but this service is not in the registry yet.')
                      : o.estHttp
                          ? t('La connexion n’est pas chiffrée : n’entrez aucune information personnelle.', 'The connection is not encrypted: do not enter personal information.')
                          : t('La connexion est chiffrée. Cela ne garantit pas que le site soit honnête.', 'The connection is encrypted. This does not mean the site is honest.'),
              style: TextStyle(fontSize: 15, height: 1.5, color: c.encre)),
          for (final r in a?.verdict == Verdict.fraude || a?.verdict == Verdict.suspect ? a!.raisons : const <String>[])
            Padding(padding: const EdgeInsets.only(top: 8), child: Text('• $r', style: TextStyle(color: c.danger))),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.outlined_flag_rounded),
            title: Text(t('Signaler ce site', 'Report this site')),
            subtitle: Text(t('Prépare un message à envoyer au CIRT ou à vos proches.', 'Prepares a message to send to the CIRT or to people you know.')),
            onTap: () async {
              Navigator.pop(context);
              final partage = await Plateforme.partager(t(
                  'Site suspect signalé depuis Basyam : $hote\nAdresse : ${o.url.replaceFirst('http', 'hxxp')}\nRisque estimé : ${a?.score ?? 0}/100',
                  'Suspicious site reported from Basyam: $hote\nAddress: ${o.url.replaceFirst('http', 'hxxp')}\nEstimated risk: ${a?.score ?? 0}/100'));
              if (!partage) nav.surMessage?.call(Message.telechargementLance, t('Signalement copié dans le presse-papiers', 'Report copied to clipboard'));
            },
          ),
        ]),
      ),
    );
  if (ancre == null) {
    showModalBottomSheet<void>(
        context: context, isScrollControlled: true, constraints: const BoxConstraints(maxWidth: 560), builder: details);
    return;
  }
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: t('Fermer', 'Close'),
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 80),
    transitionBuilder: (_, a, _, enfant) => FadeTransition(opacity: a, child: enfant),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.fromLTRB(ancre.left, ancre.bottom + 6, 16, 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Material(
              color: c.barre, elevation: 8, borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias, child: details(context)),
        ),
      ),
    ),
  );
}
