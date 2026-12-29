import 'package:flutter/material.dart';

import '../navigateur.dart';
import 'commun.dart';
import 'theme.dart';

/// Saisie d'adresse : plein écran sur téléphone, panneau sur grand écran.
Future<void> ouvrirSaisie(BuildContext context, Navigateur nav, Onglet o, {String initial = ''}) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: t('Fermer', 'Close'),
      barrierColor: const Color(0x40000000),
      transitionDuration: const Duration(milliseconds: 120),
      transitionBuilder: (_, a, _, enfant) => FadeTransition(opacity: a, child: enfant),
      pageBuilder: (context, _, _) => _Saisie(nav: nav, onglet: o, initial: initial),
    );

class _Saisie extends StatefulWidget {
  const _Saisie({required this.nav, required this.onglet, required this.initial});
  final Navigateur nav;
  final Onglet onglet;
  final String initial;
  @override
  State<_Saisie> createState() => _SaisieState();
}

class _SaisieState extends State<_Saisie> {
  late final _champ = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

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

  @override
  Widget build(BuildContext context) {
    final c = Teintes.de(context), large = MediaQuery.sizeOf(context).width > 700;
    final texte = _champ.text;
    final intact = texte == widget.initial;
    final liste = intact || widget.onglet.prive && texte.isEmpty ? const <Visite>[] : widget.nav.suggestions(texte);
    final contenu = Material(
      color: c.barre,
      borderRadius: large ? BorderRadius.circular(28) : null,
      clipBehavior: Clip.antiAlias,
      elevation: large ? 12 : 0,
      child: SafeArea(
        bottom: false,
        child: Column(mainAxisSize: large ? MainAxisSize.min : MainAxisSize.max, children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: CadreRecherche(
              hauteur: 52,
              child: Row(children: [
                IconButton(
                    tooltip: t('Fermer', 'Close'), onPressed: () => Navigator.pop(context), icon: Icon(Icons.arrow_back_rounded, color: c.encre)),
                Expanded(
                  child: TextField(
                    key: const Key('champ-adresse'),
                    controller: _champ,
                    autofocus: true,
                    autocorrect: false,
                    enableSuggestions: !widget.onglet.prive,
                    keyboardType: TextInputType.webSearch,
                    textInputAction: TextInputAction.go,
                    style: TextStyle(fontSize: 16, color: c.encre),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: _aller,
                    decoration: InputDecoration(
                        border: InputBorder.none, hintText: t('Rechercher ou saisir une adresse', 'Search or type an address'), hintStyle: TextStyle(color: c.discret)),
                  ),
                ),
                if (texte.isNotEmpty)
                  IconButton(
                      tooltip: t('Effacer', 'Clear'), onPressed: () => setState(_champ.clear), icon: Icon(Icons.close_rounded, color: c.discret)),
              ]),
            ),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
              if (texte.trim().isNotEmpty && !intact) _action(c, texte),
              for (final v in liste) _suggestion(c, v),
            ]),
          ),
        ]),
      ),
    );
    if (!large) return contenu;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 44, 24, 24),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760, maxHeight: 560), child: contenu),
      ),
    );
  }

  Widget _action(Teintes c, String texte) {
    final cible = widget.nav.resoudre(texte);
    final recherche = cible.startsWith(moteursRecherche[widget.nav.recherche]!);
    return ListTile(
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
      leading: officiel ? Icon(Icons.verified_rounded, color: c.sur) : Pastille(v.url, taille: 32),
      title: Text(v.titre.isEmpty ? v.url : v.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: AdresseLisible(v.url, taille: 13),
      onTap: () => _aller(v.url),
    );
  }
}
