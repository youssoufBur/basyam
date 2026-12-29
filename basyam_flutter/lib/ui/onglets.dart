import 'package:flutter/material.dart';

import '../navigateur.dart';
import 'commun.dart';
import 'theme.dart';

String titreOnglet(Onglet o) => o.affichage == Affichage.accueil
    ? (o.prive ? t('Onglet privé', 'Private tab') : t('Nouvel onglet', 'New tab'))
    : o.affichage == Affichage.alerte
        ? t('Site arrêté', 'Site stopped')
    : o.titre.isNotEmpty
        ? o.titre
        : Uri.tryParse(o.url)?.host ?? o.url;

/// Bande d'onglets du grand écran.
class BandeOnglets extends StatelessWidget {
  const BandeOnglets({super.key});
  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context), prive = nav.actif.prive;
    final encre = prive ? Colors.white : c.encre;
    return Container(
      height: 44,
      color: prive ? Teintes.cadrePrive : c.cadre,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      child: Row(children: [
        Flexible(
          child: LayoutBuilder(builder: (context, k) {
            final l = (k.maxWidth / nav.onglets.length).clamp(96.0, 230.0);
            return ListView(
              scrollDirection: Axis.horizontal,
              shrinkWrap: true,
              children: [
                for (final o in nav.onglets)
                  SizedBox(key: ValueKey(o.id), width: l, child: _Onglet(o: o, actif: o == nav.actif, encre: encre)),
              ],
            );
          }),
        ),
        IconButton(
            tooltip: t('Nouvel onglet', 'New tab'), onPressed: () => nav.nouvelOnglet(prive: prive),
            icon: Icon(Icons.add_rounded, size: 20, color: encre)),
      ]),
    );
  }
}

class _Onglet extends StatelessWidget {
  const _Onglet({required this.o, required this.actif, required this.encre});
  final Onglet o;
  final bool actif;
  final Color encre;
  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context);
    return ListenableBuilder(
      listenable: o,
      builder: (context, _) => Material(
        color: actif ? c.barre : Colors.transparent,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => nav.activer(o),
          child: Row(children: [
            const SizedBox(width: 12),
            if (o.charge)
              SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: actif ? c.accent : encre))
            else if (!o.prive && o.affichage == Affichage.page)
              Pastille(o.url, taille: 20)
            else
              Icon(o.prive ? Icons.visibility_off_rounded : signalSecurite(o, c).$1, size: 15, color: actif ? c.discret : encre),
            const SizedBox(width: 8),
            Expanded(
              child: Text(titreOnglet(o),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: actif ? c.encre : encre)),
            ),
            IconButton(
                tooltip: t('Fermer l’onglet', 'Close tab'), onPressed: () => nav.fermer(o), iconSize: 15,
                visualDensity: VisualDensity.compact, icon: Icon(Icons.close_rounded, color: actif ? c.discret : encre)),
          ]),
        ),
      ),
    );
  }
}

/// Liste des onglets sur téléphone.
class PageOnglets extends StatelessWidget {
  const PageOnglets({super.key});
  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context);
    return Scaffold(
      backgroundColor: c.cadre,
      appBar: AppBar(
        backgroundColor: c.cadre,
        title: Text(t('${nav.onglets.length} onglet${nav.onglets.length > 1 ? 's' : ''}', '${nav.onglets.length} tab${nav.onglets.length > 1 ? 's' : ''}')),
        actions: [
          if (nav.nombrePrives > 0)
            TextButton(onPressed: nav.fermerPrives, child: Text(t('Fermer les privés', 'Close private'))),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
        itemCount: nav.onglets.length,
        itemBuilder: (context, i) {
          final o = nav.onglets[i], actif = o == nav.actif;
          return Padding(
            key: ValueKey(o.id),
            padding: const EdgeInsets.only(bottom: 8),
            child: Dismissible(
              key: ValueKey('glisser-${o.id}'),
              onDismissed: (_) => nav.fermer(o),
              child: ListenableBuilder(
                listenable: o,
                builder: (context, _) => Material(
                color: o.prive ? Teintes.cadrePrive : c.barre,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16), side: actif ? BorderSide(color: c.accent, width: 2) : BorderSide.none),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.only(left: 14, right: 4),
                  leading: Pastille(o.url, icone: o.prive ? Icons.visibility_off_rounded : o.url.isEmpty ? Icons.home_rounded : null),
                  title: Text(titreOnglet(o),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, color: o.prive ? Colors.white : c.encre)),
                  subtitle: o.url.isEmpty
                      ? null
                      : Text(Uri.tryParse(o.url)?.host ?? o.url,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: o.prive ? Colors.white70 : c.discret)),
                  trailing: IconButton(
                      tooltip: t('Fermer l’onglet', 'Close tab'), onPressed: () => nav.fermer(o),
                      icon: Icon(Icons.close_rounded, color: o.prive ? Colors.white : c.discret)),
                  onTap: () {
                    nav.activer(o);
                    Navigator.pop(context);
                  },
                ),
              )),
            ),
          );
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Row(mainAxisSize: MainAxisSize.min, children: [
        FloatingActionButton.extended(
          heroTag: 'prive',
          backgroundColor: Teintes.cadrePrive,
          foregroundColor: Colors.white,
          onPressed: () {
            nav.nouvelOnglet(prive: true);
            Navigator.pop(context);
          },
          icon: const Icon(Icons.visibility_off_rounded),
          label: Text(t('Privé', 'Private')),
        ),
        const SizedBox(width: 12),
        FloatingActionButton.extended(
          heroTag: 'nouveau',
          onPressed: () {
            nav.nouvelOnglet();
            Navigator.pop(context);
          },
          icon: const Icon(Icons.add_rounded),
          label: Text(t('Nouvel onglet', 'New tab')),
        ),
      ]),
    );
  }
}
