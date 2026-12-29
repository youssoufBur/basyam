import 'dart:io';

import 'package:basyam/main.dart';
import 'package:basyam/navigateur.dart';
import 'package:basyam/securite/registre.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:basyam/ui/panneaux.dart';
import 'package:flutter_test/flutter_test.dart';

import 'faux_moteur.dart';

const _captures = String.fromEnvironment('CAPTURES');

Future<void> _polices() async {
  final racine = Platform.environment['FLUTTER_ROOT'];
  if (racine == null) return;
  final d = '$racine/bin/cache/artifacts/material_fonts';
  Future<ByteData> lire(String f) async => ByteData.sublistView(await File('$d/$f').readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final f in ['Regular', 'Medium', 'Bold', 'Black']) {
    roboto.addFont(lire('Roboto-$f.ttf'));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(lire('MaterialIcons-Regular.otf'))).load();
}

void _repeindre(Element e) {
  e.renderObject?.markNeedsPaint();
  e.visitChildren(_repeindre);
}

void main() {
  setUpAll(_polices);
  late FausseFabrique f;

  Future<Navigateur> lancer(WidgetTester tester, Size taille, {Map<String, String>? m, double texte = 1}) async {
    f = FausseFabrique();
    tester.view
      ..physicalSize = taille * 2
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = texte;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final nav = Navigateur(CoffreMemoire(m), f);
    await tester.pumpWidget(ApplicationBasyam(nav: nav));
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pumpAndSettle();
    return nav;
  }

  Future<void> capture(WidgetTester tester, String nom) async {
    if (_captures.isEmpty) return;
    debugDisableShadows = false;
    tester.binding.rootElement!.visitChildren(_repeindre);
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_captures/$nom.png'));
    debugDisableShadows = true;
  }

  Future<void> finir(WidgetTester tester) => tester.pump(const Duration(seconds: 2));

  const tel = Size(390, 844), petit = Size(320, 568), bureau = Size(1280, 800);

  testWidgets('téléphone : accueil, saisie, page officielle, alerte', (tester) async {
    final nav = await lancer(tester, tel);
    expect(find.text('Basyam'), findsOneWidget);
    await tester.tap(find.byKey(const Key('recherche-accueil')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('champ-adresse')), 'impot');
    await tester.pumpAndSettle();
    expect(find.text('Impôts'), findsWidgets);
    await capture(tester, 'tel_saisie');
    await tester.enterText(find.byKey(const Key('champ-adresse')), 'impots.gov.bf');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(nav.actif.url, 'https://impots.gov.bf');
    expect(find.textContaining('Service officiel de l’État'), findsOneWidget);
    await capture(tester, 'tel_officiel');

    await tester.tap(find.byKey(const Key('icone-securite')));
    await tester.pumpAndSettle();
    expect(find.text('Signaler ce site'), findsOneWidget);
    await capture(tester, 'tel_site');
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();

    nav.aller('impots-gov-bf.com');
    await tester.pumpAndSettle();
    expect(find.text('Ce site imite impots.gov.bf'), findsOneWidget);
    await capture(tester, 'tel_alerte');
    await tester.tap(find.byKey(const Key('site-officiel')));
    await tester.pumpAndSettle();
    expect(nav.actif.url, 'https://impots.gov.bf');
    await finir(tester);
  });

  testWidgets('téléphone : menu, onglets, privé', (tester) async {
    final nav = await lancer(tester, tel);
    nav.aller('lefaso.net');
    await tester.pumpAndSettle();
    expect(find.text('PAGE WEB'), findsOneWidget);
    await tester.tap(find.byKey(const Key('menu')));
    await capture(tester, 'tel_menu');
    await tester.pumpAndSettle();
    // La page s'écarte pendant que le menu est ouvert, puis revient.
    expect((f.moteurs.single.captures, find.text('PAGE WEB').evaluate().length), (1, 0));
    await tester.tapAt(const Offset(10, 400));
    await tester.pumpAndSettle();
    expect(find.text('PAGE WEB'), findsOneWidget);
    await tester.tap(find.byKey(const Key('menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nouvel onglet privé'));
    await tester.pumpAndSettle();
    expect(find.text('Navigation privée'), findsOneWidget);
    await capture(tester, 'tel_prive');
    await tester.tap(find.byKey(const Key('compteur-onglets')));
    await tester.pumpAndSettle();
    expect(find.text('2 onglets'), findsOneWidget);
    await capture(tester, 'tel_onglets');
    await tester.tap(find.text('Titre de lefaso.net'));
    await tester.pumpAndSettle();
    expect(nav.actif.prive, isFalse);
    await finir(tester);
  });

  testWidgets('réglages : thème, langue et mode sites validés', (tester) async {
    final nav = await lancer(tester, tel);
    await tester.tap(find.byKey(const Key('menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réglages'));
    await tester.pumpAndSettle();
    await capture(tester, 'tel_reglages');
    await tester.tap(find.text('N’ouvrir que les sites validés'));
    await tester.pumpAndSettle();
    nav.regler(langue: 'en', theme: 'dark');
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    nav.aller('google.com');
    await tester.pumpAndSettle();
    expect(find.text('Site not approved'), findsOneWidget);
    await finir(tester);
  });

  testWidgets('annuaire : 300 services, recherche, épinglage, ouverture', (tester) async {
    final nav = await lancer(tester, tel);
    expect(find.text('impots.gov.bf'), findsNothing);
    nav.listes.services = [
      ...registreIntegre,
      for (var i = 0; i < 293; i++) ServiceOfficiel('service$i.gov.bf', 'Ministère n° ${i % 25}', description: 'Démarche $i'),
    ];
    nav.regler();
    await tester.pumpAndSettle();
    expect(find.textContaining('300 sites vérifiés'), findsOneWidget);
    await capture(tester, 'tel_accueil');
    await tester.tap(find.byKey(const Key('acces-annuaire')));
    await tester.pumpAndSettle();
    await capture(tester, 'tel_services');
    await tester.enterText(find.byKey(const Key('filtre-services')), 'finances IMPOTS');
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsOneWidget);
    await capture(tester, 'tel_services_recherche');
    await tester.tap(find.byTooltip('Épingler à l’accueil'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Impôts'), findsOneWidget);
    await tester.tap(find.byKey(const Key('acces-annuaire')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('filtre-services')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('Aucun service vérifié'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('filtre-services')), 'etat civil');
    await tester.pumpAndSettle();
    await tester.tap(find.text('État civil'));
    await tester.pumpAndSettle();
    expect(nav.actif.url, 'https://etatcivil.gov.bf');
    await finir(tester);
  });

  testWidgets('raccourcis : ajout, refus, épinglage, retrait', (tester) async {
    final nav = await lancer(tester, tel);
    for (final s in ['YouTube', 'Facebook', 'Gmail']) {
      expect(find.text(s), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('ajouter-raccourci')));
    await tester.pumpAndSettle();
    for (final mauvais in ['bonjour', 'impots-gov-bf.com', 'concours-gov-bf.net']) {
      await tester.enterText(find.byKey(const Key('raccourci-adresse')), mauvais);
      await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
      await tester.pumpAndSettle();
      expect(nav.epingles, isEmpty, reason: mauvais);
    }
    await tester.enterText(find.byKey(const Key('raccourci-adresse')), 'lefaso.net');
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Lefaso'), findsOneWidget);
    await tester.longPress(find.text('Facebook'));
    await tester.pumpAndSettle();
    await capture(tester, 'tel_raccourci_options');
    await tester.tap(find.text('Retirer de l’accueil'));
    await tester.pumpAndSettle();
    expect(find.text('Facebook'), findsNothing);
    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();
    expect(nav.actif.url, 'https://www.youtube.com');
    await finir(tester);
  });

  testWidgets('sombre', (tester) async {
    final nav = await lancer(tester, tel, m: {'basyam_theme': 'dark'});
    await capture(tester, 'tel_accueil_sombre');
    nav.aller('impot.gov-bf.com');
    await tester.pumpAndSettle();
    await capture(tester, 'tel_bloque_sombre');
    await finir(tester);
  });

  testWidgets('bureau', (tester) async {
    final nav = await lancer(tester, bureau);
    nav.epingler('https://lefaso.net', 'Lefaso.net');
    nav.epingler('https://ujkz.bf', 'Université Joseph KI-ZERBO');
    await tester.pumpAndSettle();
    await capture(tester, 'bureau_accueil');
    nav.nouvelOnglet(url: 'https://impots.gov.bf');
    nav.nouvelOnglet(url: 'https://lefaso.net');
    nav.activer(nav.onglets[1]);
    await tester.pumpAndSettle();
    // Plus de barre latérale : tout passe par le menu.
    expect(find.text('Réglages'), findsNothing);
    nav.basculerFavori('https://lefaso.net', 'Lefaso.net');
    nav.basculerFavori('https://ujkz.bf', 'Université Joseph KI-ZERBO');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('favori-https://ujkz.bf')), findsOneWidget);
    await capture(tester, 'bureau_officiel');
    await tester.tap(find.byKey(const Key('icone-securite')));
    await tester.pumpAndSettle();
    expect(find.text('Signaler ce site'), findsOneWidget);
    await capture(tester, 'bureau_site');
    await tester.tapAt(const Offset(1200, 700));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu')));
    await tester.pumpAndSettle();
    for (final s in ['Services de l’État', 'Favoris', 'Historique', 'Téléchargements', 'État de la protection', 'Réglages']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    await capture(tester, 'bureau_menu');
    await tester.tap(find.text('Barre de favoris'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('favori-https://ujkz.bf')), findsNothing);
    nav.regler(barreFavoris: true);
    await tester.pumpAndSettle();
    // La saisie s'ouvre à la place exacte de la barre d'adresse.
    final place = tester.getTopLeft(find.byKey(const Key('icone-securite')));
    await tester.tap(find.byKey(const Key('omnibox')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('champ-adresse')), 'fas');
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const Key('champ-adresse'))).dy, closeTo(place.dy, 12));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await capture(tester, 'bureau_saisie');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(nav.actif.url, contains('lefaso.net'));
    nav.nouvelOnglet(prive: true);
    await tester.pumpAndSettle();
    await capture(tester, 'bureau_prive');
    nav.fermer(nav.actif);
    nav.regler(theme: 'dark');
    nav.aller('gov.bf.paiement-securise.com');
    await tester.pumpAndSettle();
    await capture(tester, 'bureau_alerte_sombre');
    nav.activer(nav.onglets.first);
    await tester.pumpAndSettle();
    await capture(tester, 'bureau_accueil_sombre');
    await finir(tester);
  });

  testWidgets('bureau : traduction et menu d’onglet', (tester) async {
    final nav = await lancer(tester, bureau);
    nav.aller('https://lefaso.net');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Traduire la page'));
    await tester.pumpAndSettle();
    await capture(tester, 'bureau_traduire');
    await tester.tap(find.text('Dioula'));
    await tester.pumpAndSettle();
    expect(find.text('Voir l’original'), findsOneWidget);
    await capture(tester, 'bureau_traduite');
    await tester.tap(find.text('Voir l’original'));
    await tester.pumpAndSettle();
    expect(nav.actif.url, 'https://lefaso.net');
    await tester.tap(find.text('Titre de lefaso.net').first, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await capture(tester, 'bureau_menu_onglet');
    await tester.tap(find.text('Dupliquer'));
    await tester.pumpAndSettle();
    expect(nav.onglets.length, 2);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(nav.actif, nav.onglets.first);
    await finir(tester);
  });

  // La fenêtre change de taille, avec chaque écran ouvert : rien ne déborde.
  testWidgets('toutes les largeurs, tous les écrans', (tester) async {
    final nav = await lancer(tester, bureau);
    for (var i = 0; i < 14; i++) {
      nav.basculerFavori('https://site$i.bf', 'Un site au titre assez long $i');
      nav.nouvelOnglet(url: 'https://site$i.bf/page');
    }
    await tester.pumpAndSettle();
    final nav2 = tester.state<NavigatorState>(find.byType(Navigator).first);
    for (final l in [320.0, 412.0, 560.0, 699.0, 701.0, 768.0, 900.0, 1024.0, 1366.0, 2560.0]) {
      tester.view.physicalSize = Size(l, l < 700 ? 640 : 560) * 2;
      await tester.pumpAndSettle();
      nav.traduire(nav.actif, 'fr');
      await tester.pumpAndSettle();
      nav.voirOriginal(nav.actif);
      await tester.pumpAndSettle();
      nav.accueil(nav.actif);
      await tester.pumpAndSettle();
      nav.aller('impots-gov-bf.com');
      await tester.pumpAndSettle();
      nav.aller('https://lefaso.net');
      await tester.pumpAndSettle();
      for (final p in Panneau.values) {
        ouvrirPanneau(nav2.context, p);
        await tester.pumpAndSettle();
        nav2.pop();
        await tester.pumpAndSettle();
      }
      for (final k in ['menu', 'omnibox', 'icone-securite']) {
        await tester.tap(find.byKey(Key(k)));
        await tester.pumpAndSettle();
        nav2.pop();
        await tester.pumpAndSettle();
      }
    }
    await finir(tester);
  });

  // Tout débordement d'affichage fait échouer ces tests.
  for (final (nom, taille, texte) in [
    ('petit écran', petit, 1.0), ('petit écran, texte à 200 %', petit, 2.0), ('paysage', const Size(640, 360), 1.3),
    ('tablette', const Size(820, 1180), 1.5), ('bureau, texte à 200 %', bureau, 2.0),
  ]) {
    testWidgets('sans débordement : $nom', (tester) async {
      final nav = await lancer(tester, taille, texte: texte);
      if (texte == 2 && taille == petit) await capture(tester, 'petit_grand_texte');
      await tester.ensureVisible(find.byKey(const Key('acces-annuaire')));
      await tester.tap(find.byKey(const Key('acces-annuaire')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      for (final u in ['impots.gov.bf', 'impots-gov-bf.com', 'concours-gov-bf.net']) {
        nav.aller(u);
        await tester.pumpAndSettle();
      }
      nav.actif.erreurPage = const Erreur('https://un-nom-de-domaine-vraiment-tres-long.exemple.bf/', http: true, description: 'net::ERR');
      nav.actif.affichage = Affichage.erreur;
      nav.regler(langue: 'en');
      await tester.pumpAndSettle();
      nav.nouvelOnglet(prive: true);
      await tester.pumpAndSettle();
      nav.nouvelOnglet(url: 'https://lefaso.net');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu')));
      await tester.pumpAndSettle();
      await finir(tester);
    });
  }
}
