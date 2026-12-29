import 'dart:convert';
import 'dart:io';

import 'package:basyam/moteur.dart';
import 'package:basyam/navigateur.dart';
import 'package:basyam/plateforme.dart';
import 'package:flutter_test/flutter_test.dart';

import 'faux_moteur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FausseFabrique f;
  late CoffreMemoire c;
  Navigateur creer() => Navigateur(c, f);
  setUp(() {
    f = FausseFabrique();
    c = CoffreMemoire();
  });
  Future<void> attendre() => Future<void>.delayed(const Duration(milliseconds: 5));

  test('adresse ou recherche', () {
    final n = creer();
    for (final (s, attendu) in [
      ('impots.gov.bf', 'https://impots.gov.bf'),
      ('lefaso.net/spip.php?a=1', 'https://lefaso.net/spip.php?a=1'),
      ('192.168.1.1', 'https://192.168.1.1'),
      ('http://a.bf', 'http://a.bf'),
      ('carte identité', 'https://www.google.com/search?q=carte+identit%C3%A9'),
      ('2.5', 'https://www.google.com/search?q=2.5'),
      ('javascript:alert(1)', 'https://www.google.com/search?q=javascript%3Aalert%281%29'),
      ('file:///etc/passwd', 'https://www.google.com/search?q=file%3A%2F%2F%2Fetc%2Fpasswd'),
      ('moi@exemple.com', 'https://www.google.com/search?q=moi%40exemple.com'),
    ]) {
      expect(n.resoudre(s), attendu, reason: s);
    }
  });

  test('une imitation est arrêtée avant tout chargement, y compris par un lien', () async {
    final n = creer();
    n.aller('impots-gov-bf.com');
    await attendre();
    expect(n.actif.affichage, Affichage.alerte);
    expect(f.moteurs, isEmpty);

    n.quitterAlerte(n.actif);
    n.aller('lefaso.net');
    await attendre();
    final m = f.moteurs.single;
    expect(m.cliquer('https://impots-gov-bf.com/payer'), isFalse);
    await attendre();
    expect(n.actif.affichage, Affichage.alerte);
    expect(m.charges, ['https://lefaso.net']);

    n.quitterAlerte(n.actif);
    expect((n.actif.affichage, n.actif.url), (Affichage.page, 'https://lefaso.net'));
  });

  test('redirection non signalée par le moteur : second contrôle', () async {
    final n = creer()..aller('lefaso.net');
    await attendre();
    f.moteurs.single.e.debut('https://impot.gov-bf.com/');
    expect(n.actif.affichage, Affichage.alerte);
  });

  test('passer outre gèle les formulaires ; la liste noire ne se contourne pas', () async {
    final n = creer()..aller('impots-gov-bf.com');
    n.continuerMalgreAlerte(n.actif);
    await attendre();
    expect(n.actif.affichage, Affichage.page);
    expect(f.moteurs.single.gele, isTrue);
    n.aller('concours-gov-bf.net');
    n.continuerMalgreAlerte(n.actif);
    await attendre();
    expect(n.actif.affichage, Affichage.alerte);
  });

  test('HTTP : HTTPS d’abord, puis choix explicite sans boucle', () async {
    final n = creer()..aller('http://vieux-site.bf/');
    await attendre();
    final m = f.moteurs.single;
    expect(m.charges, ['https://vieux-site.bf/']);
    m.e.debut('https://vieux-site.bf/');
    m.cliquer('http://vieux-site.bf/');
    await attendre();
    m.e.erreur('net::ERR_CONNECTION_REFUSED', 'https://vieux-site.bf/');
    expect(n.actif.affichage, Affichage.erreur);
    n.aller('http://vieux-site.bf/');
    await attendre();
    n.actif.erreurPage = const Erreur('https://vieux-site.bf/', http: true);
    n.ouvrirEnHttp(n.actif);
    await attendre();
    expect(n.actif.url, 'http://vieux-site.bf/');
    expect(n.actif.estHttp, isTrue);
  });

  test('site qui renvoie sans cesse vers HTTP : pas de boucle infinie', () async {
    final n = creer()..aller('http://boucle.bf/');
    final m = await Future.delayed(const Duration(milliseconds: 5), () => f.moteurs.single);
    // La page HTTPS n'a jamais fini de charger : le serveur renvoie vers HTTP.
    n.actif
      ..affichage = Affichage.page
      ..url = 'https://boucle.bf/';
    for (var i = 0; i < 5; i++) {
      m.e.autoriser('http://boucle.bf/', cadrePrincipal: true);
      await attendre();
    }
    expect(m.charges.length, lessThan(8));
  });

  test('certificat invalide : page d’erreur sans contournement', () async {
    final n = creer()..aller('lefaso.net');
    await attendre();
    f.moteurs.single.e.certificatInvalide('');
    expect(n.actif.affichage, Affichage.erreur);
    n.ouvrirEnHttp(n.actif);
    expect(n.actif.affichage, Affichage.erreur);
  });

  test('certificat invalide sur un lien : le bon site est nommé', () async {
    final n = creer()..aller('lefaso.net');
    await attendre();
    final m = f.moteurs.single;
    expect(m.e.autoriser('https://mauvais.bf/', cadrePrincipal: true), isTrue);
    m.e.certificatInvalide('');
    expect(n.actif.erreurPage!.url, 'https://mauvais.bf/');
    n.reculer(n.actif);
    expect((n.actif.affichage, n.actif.url, n.actif.titre), (Affichage.page, 'https://lefaso.net', 'Titre de lefaso.net'));
  });

  test('onglets privés : ni historique, ni restauration, données détruites', () async {
    final n = creer();
    final p = n.nouvelOnglet(prive: true)..toString();
    final q = n.nouvelOnglet(prive: true);
    n.ouvrir(p, 'https://lefaso.net');
    n.ouvrir(q, 'https://ujkz.bf');
    await attendre();
    expect(f.moteurs.every((m) => m.prive), isTrue);
    expect(n.historique, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    expect(c.m['onglets'], '[]');
    n.fermer(p);
    await attendre();
    expect(f.oublis, 0);
    n.fermer(q);
    await attendre();
    expect(f.oublis, 1);
    expect(f.moteurs.every((m) => m.ferme), isTrue);
  });

  test('mode privé refusé si l’isolation est impossible', () async {
    f.priveDisponible = false;
    final n = creer();
    Message? vu;
    n.surMessage = (m, _) => vu = m;
    n.nouvelOnglet(prive: true, url: 'https://lefaso.net');
    await attendre();
    expect(vu, Message.priveIndisponible);
    expect(n.nombrePrives, 0);
  });

  test('mise en veille : cinq pages vivantes au plus, réveil à la demande', () async {
    final n = creer();
    for (var i = 0; i < 9; i++) {
      n.nouvelOnglet(url: 'https://site$i.bf');
      await attendre();
    }
    expect(n.onglets.where((o) => o.moteur != null).length, Navigateur.pagesVivantes);
    final dormeur = n.onglets.firstWhere((o) => o.enVeille);
    n.activer(dormeur);
    await attendre();
    expect(dormeur.moteur, isNotNull);
    expect(n.onglets.where((o) => o.moteur != null).length, Navigateur.pagesVivantes);
  });

  test('onglets et réglages retrouvés au redémarrage, sites signalés exclus', () async {
    final n = creer()..aller('lefaso.net');
    await attendre();
    n.regler(recherche: 'Qwant', traceurs: false);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    final onglets = jsonDecode(c.m['onglets']!) as List;
    c.m['onglets'] = jsonEncode([...onglets, {'url': 'https://impot.gov-bf.com', 'titre': ''}, {'url': 'file:///x'}]);
    final n2 = creer();
    expect(n2.onglets.map((o) => o.url), ['https://lefaso.net']);
    expect((n2.recherche, n2.bloquerTraceurs, n2.actif.enVeille), ('Qwant', false, true));
    n2.demarrer();
    await attendre();
    expect(f.moteurs.last.charges, ['https://lefaso.net']);
    n2.dispose();
  });

  test('fenêtre sans geste bloquée, fenêtre frauduleuse arrêtée', () async {
    final n = creer()..aller('lefaso.net');
    await attendre();
    final o = n.actif;
    expect(await o.nouvelleFenetre('', (e) => f.creer(e, prive: false)), isNull);
    expect(n.onglets.length, 1);
    await o.nouvelleFenetre('https://impot.gov-bf.com', (e) => f.creer(e, prive: false));
    expect(n.actif.affichage, Affichage.alerte);
    await o.nouvelleFenetre('https://ujkz.bf', (e) => f.creer(e, prive: false));
    expect(n.onglets.length, 3);
    expect(n.actif.moteur, isNotNull);
  });

  test('téléchargement depuis un site bloqué refusé', () async {
    final n = creer()..aller('lefaso.net');
    await attendre();
    n.confirmerTelechargement = (_, _) async => '';
    expect(await n.actif.telechargement(const DemandeTelechargement('https://concours-gov-bf.net/a.pdf', 'a.pdf')), isNull);
    expect(await n.actif.telechargement(const DemandeTelechargement('data:text/html,x', 'a.html')), isNull);
    expect(await n.actif.telechargement(const DemandeTelechargement('https://lefaso.net/a.pdf', 'a.pdf')), '');
    expect(const DemandeTelechargement('', 'Facture.PDF.apk').executable, isTrue);
  });

  test('traduire, voir l’original, onglet privé exclu', () async {
    final n = creer()..aller('https://lefaso.net/a?b=1');
    await attendre();
    n.traduire(n.actif, 'dyu');
    await attendre();
    expect(n.actif.url, 'https://translate.google.com/translate?sl=auto&tl=dyu&u=https%3A%2F%2Flefaso.net%2Fa%3Fb%3D1');
    expect((n.actif.originale, c.m['traduction']), ('https://lefaso.net/a?b=1', 'dyu'));
    n.voirOriginal(n.actif);
    await attendre();
    expect((n.actif.url, n.actif.originale), ('https://lefaso.net/a?b=1', null));
    final p = n.nouvelOnglet(prive: true, url: 'https://lefaso.net');
    await attendre();
    n.traduire(p, 'en');
    expect((n.peutTraduire(p), p.url), (false, 'https://lefaso.net'));
  });

  test('rouvrir un onglet fermé, jamais un privé', () async {
    final n = creer()..aller('https://lefaso.net');
    await attendre();
    n.fermer(n.nouvelOnglet(prive: true, url: 'https://secret.bf'));
    expect(n.peutRouvrir, isFalse);
    n.nouvelOnglet(url: 'https://ujkz.bf');
    await attendre();
    n.fermerAutres(n.actif);
    expect(n.onglets.single.url, 'https://ujkz.bf');
    n.rouvrir();
    await attendre();
    expect((n.onglets.length, n.actif.url, n.peutRouvrir), (2, 'https://lefaso.net', false));
  });

  test('nom de fichier reçu du serveur', () {
    for (final (brut, attendu) in [
      ('../../.bashrc', 'bashrc'), (r'..\..\a.exe', 'a.exe'), ('CON.txt', '_CON.txt'), ('fdp\u202Eexe.pdf', 'fdp_exe.pdf'),
      ('a:b*?.pdf', 'a_b__.pdf'), ('  .. ', 'telechargement'), ('Relevé 2026.pdf', 'Relevé 2026.pdf'),
    ]) {
      expect(Plateforme.nomSur(brut), attendu);
    }
    final d = Directory.systemTemp.createTempSync('basyam_tel');
    File('${d.path}/a.pdf').writeAsStringSync('x');
    File('${d.path}/a (1).pdf').writeAsStringSync('x');
    expect(Plateforme.cheminTelechargement('a.pdf', dossier: d.path), '${d.path}/a (2).pdf');
    d.deleteSync(recursive: true);
  });

  test('raccourcis : épinglés, puis fréquents, puis proposés', () {
    c.m['basyam_history'] = jsonEncode([
      for (var i = 0; i < 4; i++) ...[
        {'url': 'https://www.lefaso.net/a$i', 'title': '', 'ts': ''},
        {'url': 'https://impots-gov-bf.com/$i', 'title': '', 'ts': ''},
      ],
      {'url': 'https://rare.bf', 'title': '', 'ts': ''},
    ]);
    c.m['favoris'] = jsonEncode([{'url': 'https://ujkz.bf', 'title': 'UJKZ', 'ts': ''}]);
    final n = creer();
    expect(n.raccourcis().map((r) => r.titre).take(3), ['UJKZ', 'Lefaso', 'YouTube']);
    expect(n.raccourcis().length, Navigateur.raccourcisMinimum);
    n.retirerRaccourci(n.raccourcis()[1]);
    expect(creer().raccourcis().map((r) => r.titre), isNot(contains('Lefaso')));
    n.regler(strict: true);
    expect(n.raccourcis().map((r) => r.titre), ['UJKZ']);
  });

  test('historique de la version 1.x repris', () {
    c.m['basyam_history'] = jsonEncode([{'url': 'https://lefaso.net', 'title': 'Lefaso', 'ts': '2026-12-23T10:00:00'}]);
    expect(creer().suggestions('faso').map((v) => v.url), contains('https://lefaso.net'));
  });
}
