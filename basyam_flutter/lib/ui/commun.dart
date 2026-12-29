import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../moteur.dart';
import '../navigateur.dart';
import '../securite/analyseur.dart';
import '../securite/domaines.dart';
import 'theme.dart';

/// Compte les menus, fenêtres et panneaux ouverts par-dessus le navigateur.
class SuiviSuperpositions extends NavigatorObserver {
  final ouvertes = ValueNotifier(0);
  void _changer(int d) => WidgetsBinding.instance.addPostFrameCallback((_) => ouvertes.value += d);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) _changer(1);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _changer(-1);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _changer(-1);
}

/// Vue de la page, remplacée par son image tant qu'un menu est ouvert.
class VuePage extends StatefulWidget {
  const VuePage({super.key, required this.moteur, required this.superpositions});
  final MoteurWeb moteur;
  final ValueNotifier<int> superpositions;
  @override
  State<VuePage> createState() => _VuePageState();
}

class _VuePageState extends State<VuePage> {
  bool _ecartee = false;
  Uint8List? _image;

  @override
  void initState() {
    super.initState();
    widget.superpositions.addListener(_adapter);
    _adapter();
  }

  @override
  void dispose() {
    widget.superpositions.removeListener(_adapter);
    super.dispose();
  }

  Future<void> _adapter() async {
    final ouvert = widget.superpositions.value > 0;
    if (ouvert == _ecartee) return;
    if (!ouvert) {
      setState(() {
        _ecartee = false;
        _image = null;
      });
      return;
    }
    final image = await widget.moteur.capture();
    if (!mounted || widget.superpositions.value == 0) return;
    setState(() {
      _ecartee = true;
      _image = image;
    });
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        Offstage(offstage: _ecartee, child: widget.moteur.vue),
        if (_ecartee)
          _image == null
              ? ColoredBox(color: Teintes.de(context).page)
              : Image.memory(_image!, fit: BoxFit.fill, gaplessPlayback: true),
      ]);
}

class PorteeNav extends InheritedNotifier<Navigateur> {
  const PorteeNav({super.key, required Navigateur nav, required super.child}) : super(notifier: nav);
  static Navigateur de(BuildContext c) => c.dependOnInheritedWidgetOfExactType<PorteeNav>()!.notifier!;
}

/// Logo d'un site, ou son initiale s'il n'est pas disponible.
///
/// Par défaut, seul un logo déjà présent sur l'appareil est utilisé. Avec
/// [demander], il est demandé une fois au site (raccourcis de l'accueil).
class Pastille extends StatelessWidget {
  const Pastille(this.url, {super.key, this.taille = 40, this.icone, this.nom = '', this.demander = false, this.nue = false});
  final String url;
  final double taille;
  final IconData? icone;

  /// Nom affiché : son initiale remplace un logo absent.
  final String nom;
  final bool demander;

  /// Logo seul, sans rond blanc : onglets et barre de favoris.
  final bool nue;

  static const _couleurs = [
    Color(0xFF4B4DDB), Color(0xFF8B3CF0), Color(0xFF0E7FB8), Color(0xFF14724A), Color(0xFFB0476A), Color(0xFF9A5B00),
  ];

  @override
  Widget build(BuildContext context) {
    final icones = PorteeNav.de(context).icones;
    if (icone != null || icones == null || url.isEmpty) return _initiale(context);
    return FutureBuilder<Uint8List?>(
      future: demander ? icones.obtenir(url) : icones.locale(url),
      builder: (context, r) {
        final image = r.data;
        if (image == null) return _initiale(context);
        if (nue) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Image.memory(image,
                width: taille, height: taille, fit: BoxFit.contain, filterQuality: FilterQuality.medium,
                gaplessPlayback: true, errorBuilder: (context, _, _) => _initiale(context)),
          );
        }
        // Fond blanc dans les deux thèmes : beaucoup de logos sont sombres.
        return Container(
          width: taille,
          height: taille,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Teintes.de(context).trait)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(taille * .12),
            child: Image.memory(image,
                width: taille * .58, height: taille * .58, fit: BoxFit.contain, filterQuality: FilterQuality.medium,
                gaplessPlayback: true, errorBuilder: (context, _, _) => _initiale(context)),
          ),
        );
      },
    );
  }

  Widget _initiale(BuildContext context) {
    final h = hoteDe(url);
    final c = _couleurs[h.codeUnits.fold(0, (a, b) => a + b) % _couleurs.length];
    final sombre = Theme.of(context).brightness == Brightness.dark;
    final trace = sombre ? Color.lerp(c, Colors.white, .55)! : c;
    return Container(
      width: taille,
      height: taille,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.withValues(alpha: sombre ? .28 : .12), shape: BoxShape.circle),
      child: icone != null
          ? Icon(icone, size: taille * .5, color: trace)
          : Text((nom.isNotEmpty ? nom : h.isEmpty ? '•' : h).characters.first.toUpperCase(),
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: taille * .42, height: 1, fontWeight: FontWeight.w700, color: trace)),
    );
  }
}

/// Icône, couleur et texte décrivant la sécurité d'un onglet.
(IconData, Color, String) signalSecurite(Onglet o, Teintes c) {
  switch (o.affichage) {
    case Affichage.accueil:
      return (Icons.search_rounded, c.discret, '');
    case Affichage.alerte:
      return (Icons.gpp_bad_rounded, c.danger, t('Site arrêté', 'Site stopped'));
    case Affichage.erreur:
      return o.erreurPage!.certificat
          ? (Icons.no_encryption_rounded, c.danger, t('Certificat invalide', 'Invalid certificate'))
          : (Icons.cloud_off_rounded, c.discret, t('Page inaccessible', 'Page unavailable'));
    case Affichage.page:
      final v = o.analyse?.verdict;
      if (v == Verdict.fraude || v == Verdict.suspect) {
        return (Icons.gpp_maybe_rounded, c.danger, t('Site à risque', 'Risky site'));
      }
      if (o.estHttp) return (Icons.lock_open_rounded, c.attention, t('Non sécurisé', 'Not secure'));
      return switch (v) {
        Verdict.officiel => (Icons.verified_rounded, c.sur, t('Service officiel', 'Official service')),
        Verdict.gouvernemental => (Icons.account_balance_rounded, c.etat, t('Zone .gov.bf', '.gov.bf zone')),
        _ => (Icons.lock_rounded, c.discret, t('Connexion chiffrée', 'Encrypted connection')),
      };
  }
}

/// Adresse lisible : le domaine réel ressort, le reste s'efface.
class AdresseLisible extends StatelessWidget {
  const AdresseLisible(this.url, {super.key, this.taille = 15});
  final String url;
  final double taille;

  @override
  Widget build(BuildContext context) {
    final c = Teintes.de(context);
    final uri = Uri.tryParse(url);
    final hote = uri?.host.replaceFirst(RegExp(r'^www\.'), '') ?? url;
    final d = domaineEnregistrable(hote);
    final reste = uri == null ? '' : '${uri.path == '/' ? '' : uri.path}${uri.hasQuery ? '?${uri.query}' : ''}';
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: hote.substring(0, hote.length - d.length)),
        TextSpan(text: d, style: TextStyle(color: c.encre, fontWeight: FontWeight.w600)),
        TextSpan(text: reste),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: taille, color: c.discret),
    );
  }
}

/// Champ entouré du dégradé Basyam : réservé à la recherche.
class CadreRecherche extends StatelessWidget {
  const CadreRecherche({super.key, required this.child, this.hauteur = 56});
  final Widget child;
  final double hauteur;
  @override
  Widget build(BuildContext context) => Container(
        height: hauteur,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          gradient: Teintes.signature,
          borderRadius: BorderRadius.circular(hauteur / 2),
          boxShadow: const [BoxShadow(color: Color(0x265B4BE8), blurRadius: 28, offset: Offset(0, 10))],
        ),
        child: Material(
          color: Teintes.de(context).page,
          borderRadius: BorderRadius.circular(hauteur / 2),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );
}

String ilYA(DateTime d) {
  final e = DateTime.now().difference(d);
  if (e.inMinutes < 1) return t('à l’instant', 'just now');
  if (e.inMinutes < 60) return t('il y a ${e.inMinutes} min', '${e.inMinutes} min ago');
  if (e.inHours < 24) return t('il y a ${e.inHours} h', '${e.inHours} h ago');
  return '${'${d.day}'.padLeft(2, '0')}/${'${d.month}'.padLeft(2, '0')}/${d.year}';
}

String tailleLisible(int? o) {
  if (o == null || o < 0) return t('taille inconnue', 'unknown size');
  if (o < 1024 * 1024) return '${(o / 1024).ceil()} ${t('Ko', 'KB')}';
  return '${(o / 1024 / 1024).toStringAsFixed(1)} ${t('Mo', 'MB')}';
}
