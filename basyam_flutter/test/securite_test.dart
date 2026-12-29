import 'dart:convert';

import 'package:basyam/securite/analyseur.dart';
import 'package:basyam/securite/domaines.dart';
import 'package:basyam/securite/ed25519.dart';
import 'package:basyam/securite/garde.dart';
import 'package:basyam/securite/listes.dart';
import 'package:basyam/securite/registre.dart';
import 'package:flutter_test/flutter_test.dart';

class CoffreMemoire implements Coffre {
  final m = <String, String>{};
  @override
  String? lire(String cle) => m[cle];
  @override
  Future<void> ecrire(String cle, String valeur) async => m[cle] = valeur;
}

void main() {
  final a = Analyseur(registreIntegre.map((s) => s.domaine));
  Verdict v(String url) => a.analyser(hoteDe(url)).verdict;

  group('Détection', () {
    for (final d in ['impots.gov.bf', 'https://www.IMPOTS.gov.bf/x', 'compte.impots.gov.bf', 'gov.bf']) {
      test('$d est officiel', () => expect(v(d), Verdict.officiel));
    }
    for (final d in ['sante.gov.bf', 'www2.education.gov.bf']) {
      test('$d est gouvernemental, sans alerte', () => expect(v(d), Verdict.gouvernemental));
    }
    for (final d in [
      'impots-gov-bf.com', 'impot.gov-bf.com', 'gov.bf.paiement-securise.com', 'impotsgovbf.com',
      'etatciviI.gov.bf.services-en-ligne.com', 'imp0ts.gov.bf', 'impоts.gov.bf', 'іmpots.gov.bf',
      'xn--impts-fye.gov.bf', 'impots.gov.bt', 'impots.g0v.bf', 'concours-gouv-bf.net',
      'https://impots.gov.bf:x@impots-gov-bf.com/',
    ]) {
      test('$d est une fraude', () => expect(v(d), Verdict.fraude, reason: '${a.analyser(hoteDe(d)).score}'));
    }
    for (final d in [
      'faso-concours-officiel.net', 'orangemoney-bf.com', 'orange-money-gratuit.com', 'moov-money-bonus.xyz',
      'burkina-paiement-officiel.online', 'impots.gouv.bf',
    ]) {
      test('$d déclenche une alerte', () => expect(v(d).index, greaterThanOrEqualTo(Verdict.suspect.index),
          reason: '${a.analyser(hoteDe(d)).score}'));
    }
    for (final d in [
      'google.com', 'youtube.com', 'facebook.com', 'wikipedia.org', 'lefaso.net', 'burkina24.com', 'sidwaya.info',
      'ujkz.bf', 'onea.bf', 'sonabel.bf', 'orange.bf', 'orange.com', 'moov-africa.bf', 'service-public.fr',
      'impots.gouv.fr', 'impots.gov.bj', 'concours.gouv.ci', 'github.com', 'paypal.com', 'paiementpro.net',
      'banque-atlantique.net', 'fasozine.com', 'aib.media', 'x.com', 'mail.google.com', 'münchen.de', 'bf1tv.com',
    ]) {
      test('$d ne déclenche rien', () => expect(v(d), Verdict.inconnu, reason: '${a.analyser(d).raisons}'));
    }
    test('hôte piégé dans l’identifiant', () => expect(hoteDe('https://x@impots.gov.bf:y@evil.com/'), isNot('impots.gov.bf')));
    test('punycode', () => expect(decoderPunycode('mnchen-3ya'), 'münchen'));
  });

  group('Ed25519 (vecteurs RFC 8032)', () {
    final vecteurs = [
      ['d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a', '',
        'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b'],
      ['3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c', '72',
        '92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00'],
      ['fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025', 'af82',
        '6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a'],
    ];
    test('signatures valides', () {
      for (final x in vecteurs) {
        expect(verifierEd25519(octetsDepuisHex(x[0]), octetsDepuisHex(x[1]), octetsDepuisHex(x[2])), isTrue);
      }
    });
    test('un bit modifié est refusé', () {
      final x = vecteurs[2];
      final s = octetsDepuisHex(x[2])..[5] ^= 1;
      expect(verifierEd25519(octetsDepuisHex(x[0]), octetsDepuisHex(x[1]), s), isFalse);
      expect(verifierEd25519(octetsDepuisHex(x[0]), octetsDepuisHex('af83'), octetsDepuisHex(x[2])), isFalse);
    });
    test('clé de petit ordre refusée', () {
      final neutre = List.filled(32, 0)..[0] = 1;
      expect(verifierEd25519(neutre, [1], [...neutre, ...List.filled(32, 0)]), isFalse);
    });
  });

  // Listes signées par le vrai code Python du serveur, avec une clé de test.
  group('Listes signées', () {
    final f = jsonDecode(fixture) as Map;
    final cles = {'test': f['cle'] as String};
    String l(String n) => jsonEncode(f[n]);
    GestionnaireListes g(CoffreMemoire c, Map<String, String> pages, {String jour = '2026-12-30'}) => GestionnaireListes(c,
        serveur: 'https://exemple.bf', cles: cles, horloge: () => DateTime.parse(jour), telechargeur: (u) async {
          return pages[u.pathSegments[3]]!;
        });

    test('liste valide appliquée, puis relue du cache', () async {
      final c = CoffreMemoire();
      final x = g(c, {'officielle': l('officielle2'), 'noire': l('noire')});
      await x.synchroniser();
      expect(x.derniereErreur, isNull);
      expect(x.services.map((s) => s.domaine), contains('santé.gov.bf'));
      expect(x.estInterdit('a.b.fraude.com'), isTrue);
      expect(g(c, {}).numero('officielle'), 2);
    });
    test('retour à une version antérieure refusé', () async {
      final c = CoffreMemoire();
      await g(c, {'officielle': l('officielle2'), 'noire': l('noire')}).synchroniser();
      final x = g(c, {'officielle': l('officielle1'), 'noire': l('noire')});
      await x.synchroniser();
      expect(x.derniereErreur, contains('ancienne'));
      expect(x.numero('officielle'), 2);
    });
    test('type détourné, clé inconnue, contenu altéré, liste périmée', () async {
      expect(() => verifierListe(l('noire'), type: 'officielle', cles: cles), throwsA(isA<ListeRefusee>()));
      expect(() => verifierListe(l('noire'), type: 'noire'), throwsA(isA<ListeRefusee>()));
      expect(() => verifierListe(l('noire').replaceFirst('fraude.com', 'google.com'), type: 'noire', cles: cles),
          throwsA(isA<ListeRefusee>()));
      final x = g(CoffreMemoire(), {'officielle': l('officielle2'), 'noire': l('noire')}, jour: '2028-01-01');
      await x.synchroniser();
      expect(x.derniereErreur, 'liste périmée');
      expect(x.services, registreIntegre);
    });
    test('cache falsifié ignoré', () {
      final c = CoffreMemoire()..m['liste_officielle'] = '{"contenu":{"domaines":["evil.com"]},"signature":"eA=="}';
      expect(g(c, {}).services, registreIntegre);
    });
    test('serveur en HTTP refusé', () => expect(telechargerHttps(Uri.parse('http://a.bf')), throwsA(isA<ListeRefusee>())));
  });

  group('Garde de navigation', () {
    final garde = Garde(GestionnaireListes(CoffreMemoire(), serveur: ''));
    Mesure e(String u, {bool principal = true}) => garde.evaluer(u, cadrePrincipal: principal).action;
    test('schémas', () {
      for (final u in ['file:///etc/passwd', 'javascript:alert(1)', 'data:text/html,x', 'content://a', 'intent://x#Intent;end', 'https://']) {
        expect(e(u), Mesure.refuser, reason: u);
      }
      expect(e('tel:+22670000000'), Mesure.externe);
      expect(e('data:image/png;base64,x', principal: false), Mesure.autoriser);
    });
    test('HTTP converti en HTTPS', () {
      final d = garde.evaluer('http://lefaso.net/a?b=1');
      expect((d.action, d.adresse), (Mesure.securiser, 'https://lefaso.net/a?b=1'));
      garde.accepterHttp('lefaso.net');
      expect(e('http://lefaso.net/'), Mesure.autoriser);
    });
    test('liste noire sans contournement, imitation contournable', () {
      garde.accepterRisque('concours-gov-bf.net');
      expect(e('https://a.concours-gov-bf.net'), Mesure.bloquer);
      expect(e('https://impots-gov-bf.com'), Mesure.avertir);
      garde.accepterRisque('impots-gov-bf.com');
      expect(e('https://impots-gov-bf.com'), Mesure.autoriser);
    });
    test('traduction : le site d’origine reste contrôlé', () {
      expect(originaleTraduction('https://www-a--b-bf.translate.goog/x?y=1&_x_tr_sl=auto&_x_tr_tl=fr'), 'https://www.a-b.bf/x?y=1');
      expect(originaleTraduction('https://translate.google.com/translate?sl=auto&tl=fr&u=https%3A%2F%2Fa.bf%2Fx%3Fy%3D1'), 'https://a.bf/x?y=1');
      expect(originaleTraduction('https://translate.goog.evil.com/'), null);
      expect(originaleTraduction('https://translate.google.com/'), null);
      final g = Garde(GestionnaireListes(CoffreMemoire(), serveur: ''));
      expect(g.evaluer('https://en-wikipedia-org.translate.goog/wiki/Ouaga?_x_tr_tl=fr').action, Mesure.autoriser);
      for (final u in ['https://impots--gov--bf-com.translate.goog/', 'https://translate.google.com/translate?tl=fr&u=impots-gov-bf.com']) {
        final d = g.evaluer(u);
        expect((d.action, hoteDe(d.adresse)), (Mesure.avertir, 'impots-gov-bf.com'), reason: u);
      }
      // Jamais présentée comme un service officiel, ni prise pour une imitation.
      const officiel = 'https://impots-gov-bf.translate.goog/';
      expect((g.evaluer(officiel).action, g.analyser(officiel).verdict), (Mesure.autoriser, Verdict.inconnu));
      expect(g.evaluer('https://translate.google.com/translate?u=javascript:alert(1)').action, isNot(Mesure.autoriser));
      g.modeStrict = true;
      expect(g.evaluer('https://en-wikipedia-org.translate.goog/').action, Mesure.nonValide);
    });
    test('mode sites validés', () {
      final s = Garde(GestionnaireListes(CoffreMemoire(), serveur: ''), modeStrict: true, valides: {'ujkz.bf'});
      expect(s.evaluer('https://google.com').action, Mesure.nonValide);
      expect(s.evaluer('https://www.ujkz.bf').action, Mesure.autoriser);
      expect(s.evaluer('https://impots.gov.bf').action, Mesure.autoriser);
    });
  });
}

const fixture = r'''{"cle": "ea4a6c63e29c520abef5507b132ec5f9954776aebebe7b92421eea691446d22c", "officielle1": {"contenu": {"type": "officielle", "numero": 1, "emise_le": "2026-12-29T00:00:00+00:00", "expire_le": "2027-06-30T00:00:00+00:00", "cle": "test", "domaines": [{"domaine": "impots.gov.bf", "ministere": "\u00c9conomie \ud83c\udde7\ud83c\uddeb \"x\"/\u007f", "est_critique": true}]}, "signature": "7wgsMGfZU7CHqop5kotzEDFNXXVSJ36D8HinZE1OFO7DfdO7osAqzHUnSudnVu/FmlyaWmpYyWW/DP0cxjVQBw=="}, "officielle2": {"contenu": {"type": "officielle", "numero": 2, "emise_le": "2026-12-29T00:00:00+00:00", "expire_le": "2027-06-30T00:00:00+00:00", "cle": "test", "domaines": [{"domaine": "impots.gov.bf", "ministere": "\u00c9conomie \ud83c\udde7\ud83c\uddeb \"x\"/\u007f", "est_critique": true}, {"domaine": "sant\u00e9.gov.bf", "ministere": "Sant\u00e9", "est_critique": false}]}, "signature": "3A+JPxTLfFp/qwwrj9UDH+HgbMKSEbJjfwJBfpcO8HuWWoY6Wcqsw07Jh5GAiwcqrbFa61+8+Q17Wm6Bx8sWAA=="}, "noire": {"contenu": {"type": "noire", "numero": 3, "emise_le": "2026-12-29T00:00:00+00:00", "expire_le": "2027-06-30T00:00:00+00:00", "cle": "test", "domaines": ["fraude.com", {"domaine": "WWW.Mechant.com"}]}, "signature": "EYq9Bx0ypjxTXCk6ZD8P7SbSdasbFWLgMKrK9Q+p90T14kLx/zbYbKeyIpdw/l3IXyCWSGXXQ8f0DcI4NhuhBw=="}}''';
