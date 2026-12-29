import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../navigateur.dart';
import 'commun.dart';
import 'theme.dart';

/// Saisie d'adresse : plein écran sur téléphone ; sur grand écran, la barre
/// d'adresse elle-même s'ouvre sur place ([ancre]) avec ses suggestions.
Future<void> ouvrirSaisie(BuildContext context, Navigateur nav, Onglet o, {String initial = '', Rect? ancre}) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: t('Fermer', 'Close'),
      barrierColor: ancre == null ? const Color(0x40000000) : Colors.transparent,
      transitionDuration: Duration(milliseconds: ancre == null ? 120 : 60),
      transitionBuilder: (_, a, _, enfant) => FadeTransition(opacity: a, child: enfant),
      pageBuilder: (context, _, _) {
        final saisie = _Saisie(nav: nav, onglet: o, initial: initial, ancre: ancre);
        return ancre != null && o.prive ? Theme(data: themeBasyam(Brightness.dark), child: saisie) : saisie;
      },
    );

class _Saisie extends StatefulWidget {
  const _Saisie({required this.nav, required this.onglet, required this.initial, this.ancre});
  final Navigateur nav;
  final Onglet onglet;
  final String initial;
  final Rect? ancre;
  @override
  State<_Saisie> createState() => _SaisieState();
}

class _SaisieState extends State<_Saisie> {
  late final _champ = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  /// Suggestion choisie avec les flèches ; -1 : le texte saisi.
  int _choix = -1;
  List<String> _cibles = const [];

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  void _aller(String texte) {
    if (texte.trim().isEmpty) return;
    Navigator.pop(context);
    widget.nav.aller(texte, onglet: widget.onglet);
  }

  void _deplacer(int d) {
    if (_cibles.isEmpty) return;
    setState(() => _choix = (_choix + 1 + d) % (_cibles.length + 1) - 1);
  }

  @override
  Widget build(BuildContext context) {
    final c = Teintes.de(context), ancre = widget.ancre;
    final texte = _champ.text;
    final intact = texte == widget.initial;
    final visites = intact || widget.onglet.prive && texte.isEmpty ? const <Visite>[] : widget.nav.suggestions(texte);
    final agir = texte.trim().isNotEmpty && !intact;
    _cibles = [if (agir) texte, for (final v in visites) v.url];
    if (_choix >= _cibles.length) _choix = -1;
    final lignes = [if (agir) _action(c, texte), for (final v in visites) _suggestion(c, v)];
    final champ = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _deplacer(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _deplacer(-1),
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.pop(context),
      },
      child: TextField(
        key: const Key('champ-adresse'),
        controller: _champ,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: !widget.onglet.prive,
        keyboardType: TextInputType.webSearch,
        textInputAction: TextInputAction.go,
        style: TextStyle(fontSize: ancre == null ? 16 : 14, color: c.encre),
        onChanged: (_) => setState(() => _choix = -1),
        onSubmitted: (s) => _aller(_choix < 0 ? s : _cibles[_choix]),
        decoration: InputDecoration(
            border: InputBorder.none, isDense: ancre != null,
            hintText: t('Rechercher ou saisir une adresse', 'Search or type an address'), hintStyle: TextStyle(color: c.discret)),
      ),
    );
    final effacer = texte.isEmpty
        ? const SizedBox(width: 12)
        : IconButton(
            tooltip: t('Effacer', 'Clear'), onPressed: () => setState(_champ.clear),
            visualDensity: ancre == null ? null : VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: ancre == null ? null : 18, color: c.discret));

    if (ancre == null) {
      return Material(
        color: c.barre,
        child: SafeArea(
          bottom: false,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: CadreRecherche(
                hauteur: 52,
                child: Row(children: [
                  IconButton(
                      tooltip: t('Fermer', 'Close'), onPressed: () => Navigator.pop(context), icon: Icon(Icons.arrow_back_rounded, color: c.encre)),
                  Expanded(child: champ),
                  effacer,
                ]),
              ),
            ),
            Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: lignes)),
          ]),
        ),
      );
    }
    return Stack(children: [
      Positioned(
        left: ancre.left,
        top: ancre.top,
        width: ancre.width,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: (MediaQuery.sizeOf(context).height - ancre.top - 16).clamp(ancre.height, 520)),
          child: Material(
            color: lignes.isEmpty ? c.page : c.barre,
            elevation: lignes.isEmpty ? 0 : 8,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ancre.height / 2),
                side: lignes.isEmpty ? BorderSide(color: c.accent, width: 2) : BorderSide(color: c.trait)),
            clipBehavior: Clip.antiAlias,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                height: ancre.height,
                child: Row(children: [
                  const SizedBox(width: 13),
                  Icon(Icons.search_rounded, size: 18, color: c.discret),
                  const SizedBox(width: 9),
                  Expanded(child: champ),
                  effacer,
                ]),
              ),
              if (lignes.isNotEmpty) ...[
                const Divider(indent: 14, endIndent: 14),
                Flexible(
                  child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 6), children: [
                    for (final (i, l) in lignes.indexed)
                      Material(color: i == _choix ? c.accent.withValues(alpha: .13) : Colors.transparent, child: l),
                  ]),
                ),
              ],
            ]),
          ),
        ),
      ),
    ]);
  }

  Widget _action(Teintes c, String texte) {
    final cible = widget.nav.resoudre(texte);
    final recherche = cible.startsWith(moteursRecherche[widget.nav.recherche]!);
    return ListTile(
      dense: widget.ancre != null,
      visualDensity: widget.ancre == null ? null : VisualDensity.compact,
      leading: Icon(recherche ? Icons.search_rounded : Icons.public_rounded, color: c.accent),
      title: Text(texte.trim(), maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(recherche ? t('Rechercher avec ${widget.nav.recherche}', 'Search with ${widget.nav.recherche}') : t('Ouvrir l’adresse', 'Open address')),
      onTap: () => _aller(texte),
    );
  }

  Widget _suggestion(Teintes c, Visite v) {
    final officiel = widget.nav.garde.service(widget.nav.garde.analyser(v.url).officiel) != null &&
        widget.nav.garde.analyser(v.url).verdict.index == 0;
    return ListTile(
      dense: widget.ancre != null,
      visualDensity: widget.ancre == null ? null : VisualDensity.compact,
      leading: officiel ? Icon(Icons.verified_rounded, color: c.sur) : Pastille(v.url, taille: widget.ancre == null ? 32 : 24),
      title: Text(v.titre.isEmpty ? v.url : v.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: AdresseLisible(v.url, taille: widget.ancre == null ? 13 : 12),
      onTap: () => _aller(v.url),
    );
  }
}
