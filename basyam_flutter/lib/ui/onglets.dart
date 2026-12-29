import 'package:flutter/gestures.dart';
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
    final liste = nav.onglets;
    return Container(
      height: 42,
      color: prive ? Teintes.cadrePrive : c.cadre,
      padding: const EdgeInsets.only(top: 6),
      child: Row(children: [
        Flexible(
          child: LayoutBuilder(builder: (context, k) {
            final l = ((k.maxWidth - 2 * _FormeOnglet.pied) / liste.length).clamp(88.0, 240.0);
            return ListView(
              scrollDirection: Axis.horizontal,
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: _FormeOnglet.pied),
              children: [
                for (final (i, o) in liste.indexed)
                  SizedBox(
                    key: ValueKey(o.id),
                    width: l,
                    child: _Onglet(
                      o: o,
                      actif: o == nav.actif,
                      // Comme dans Chrome : pas de trait au bord de l'onglet actif.
                      trait: o != nav.actif && (i + 1 == liste.length || liste[i + 1] != nav.actif),
                    ),
                  ),
              ],
            );
          }),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 6, right: 8),
          child: IconButton(
              tooltip: t('Nouvel onglet (Ctrl+T)', 'New tab (Ctrl+T)'),
              onPressed: () => nav.nouvelOnglet(prive: prive),
              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              icon: Icon(Icons.add_rounded, size: 20, color: c.encre)),
        ),
      ]),
    );
  }
}

/// Onglet actif : coins arrondis en haut, pieds évasés qui rejoignent la barre.
class _FormeOnglet extends CustomPainter {
  const _FormeOnglet(this.couleur);
  final Color couleur;
  static const pied = 9.0, coin = Radius.circular(10), base = Radius.circular(pied);

  @override
  void paint(Canvas canvas, Size s) {
    final l = s.width, h = s.height;
    canvas.drawPath(
        Path()
          ..moveTo(-pied, h)
          ..arcToPoint(Offset(0, h - pied), radius: base, clockwise: false)
          ..lineTo(0, 10)
          ..arcToPoint(const Offset(10, 0), radius: coin)
          ..lineTo(l - 10, 0)
          ..arcToPoint(Offset(l, 10), radius: coin)
          ..lineTo(l, h - pied)
          ..arcToPoint(Offset(l + pied, h), radius: base, clockwise: false)
          ..close(),
        Paint()..color = couleur);
  }

  @override
  bool shouldRepaint(_FormeOnglet a) => a.couleur != couleur;
}

class _Onglet extends StatelessWidget {
  const _Onglet({required this.o, required this.actif, required this.trait});
  final Onglet o;
  final bool actif, trait;
  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context);
    return ListenableBuilder(
      listenable: o,
      builder: (context, _) => Listener(
        // Clic du milieu : fermer l'onglet.
        onPointerDown: (e) {
          if (e.buttons == kMiddleMouseButton) nav.fermer(o);
        },
        child: CustomPaint(
          painter: actif ? _FormeOnglet(c.barre) : null,
          child: Stack(fit: StackFit.expand, children: [
            if (trait) Positioned(right: 0, top: 8, bottom: 14, child: Container(width: 1, color: c.discret.withValues(alpha: .45))),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
              child: Material(
                type: MaterialType.transparency,
                child: Tooltip(
                  message: titreOnglet(o),
                  waitDuration: const Duration(milliseconds: 700),
                  child: InkWell(
                    onTap: () => nav.activer(o),
                    onSecondaryTapUp: (d) => _menu(context, nav, d.globalPosition),
                    borderRadius: BorderRadius.circular(8),
                    hoverColor: actif ? Colors.transparent : c.encre.withValues(alpha: .08),
                    child: Row(children: [
                      const SizedBox(width: 10),
                      SizedBox.square(dimension: 16, child: _signe(c)),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(titreOnglet(o),
                            maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontSize: 12.5, color: c.encre)),
                      ),
                      IconButton(
                          tooltip: t('Fermer l’onglet', 'Close tab'),
                          onPressed: () => nav.fermer(o),
                          constraints: const BoxConstraints.tightFor(width: 22, height: 22),
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                          icon: Icon(Icons.close_rounded, size: 15, color: c.discret)),
                      const SizedBox(width: 5),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context, Navigateur nav, Offset p) async {
    final zone = Overlay.of(context).context.size!;
    PopupMenuItem<VoidCallback> ligne(String l, VoidCallback f, {bool actif = true}) =>
        PopupMenuItem(value: f, enabled: actif, height: 36, child: Text(l, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w400)));
    final f = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(p.dx, p.dy, zone.width - p.dx, zone.height - p.dy),
      items: [
        ligne(t('Nouvel onglet', 'New tab'), () => nav.nouvelOnglet(prive: o.prive)),
        ligne(t('Dupliquer', 'Duplicate'), () => nav.nouvelOnglet(url: o.url, prive: o.prive), actif: o.url.isNotEmpty),
        ligne(t('Rouvrir l’onglet fermé', 'Reopen closed tab'), nav.rouvrir, actif: nav.peutRouvrir),
        const PopupMenuDivider(),
        ligne(t('Fermer', 'Close'), () => nav.fermer(o)),
        ligne(t('Fermer les autres onglets', 'Close other tabs'), () => nav.fermerAutres(o), actif: nav.onglets.length > 1),
      ],
    );
    f?.call();
  }

  Widget _signe(Teintes c) {
    if (o.charge) return Padding(padding: const EdgeInsets.all(1), child: CircularProgressIndicator(strokeWidth: 2, color: c.accent));
    if (o.affichage == Affichage.page && !o.prive) return Pastille(o.url, taille: 16, nue: true);
    if (o.affichage == Affichage.accueil && !o.prive) return Image.asset('assets/logo_fox.png', filterQuality: FilterQuality.medium);
    final (icone, couleur, _) = signalSecurite(o, c);
    return Icon(o.prive ? Icons.visibility_off_rounded : icone, size: 16, color: o.prive ? c.discret : couleur);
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
