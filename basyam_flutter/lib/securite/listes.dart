/// Listes nationales signées : vérification, protection contre le retour en
/// arrière, cache local revérifié à chaque lecture.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'domaines.dart';
import 'ed25519.dart';
import 'registre.dart';

class ListeRefusee implements Exception {
  const ListeRefusee(this.motif);
  final String motif;
  @override
  String toString() => motif;
}

class ListeVerifiee {
  const ListeVerifiee(this.type, this.numero, this.emiseLe, this.expireLe, this.domaines);
  final String type;
  final int numero;
  final DateTime emiseLe, expireLe;
  final List<Object?> domaines;

  bool perimee(DateTime maintenant) => maintenant.isAfter(expireLe);
}

/// JSON canonique identique à `json.dumps(…, sort_keys=True,
/// separators=(",", ":"))` de Python, que signe le serveur.
String jsonCanonique(Object? v) => switch (v) {
      null => 'null',
      bool() || int() => '$v',
      String() => _chaine(v),
      List() => '[${v.map(jsonCanonique).join(',')}]',
      Map() => '{${(v.keys.cast<String>().toList()..sort()).map((k) => '${_chaine(k)}:${jsonCanonique(v[k])}').join(',')}}',
      _ => throw const ListeRefusee('contenu non canonique'),
    };

String _chaine(String s) => jsonEncode(s).replaceAllMapped(
    RegExp('[^\x00-\x7e]'), (m) => '\\u${m[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}');

/// Vérifie une liste reçue. Lève [ListeRefusee] au moindre doute.
ListeVerifiee verifierListe(
  String brut, {
  required String type,
  int numeroMinimum = 0,
  Map<String, String> cles = clesDeConfiance,
}) {
  try {
    final enveloppe = jsonDecode(brut);
    if (enveloppe is! Map) throw const ListeRefusee('format inattendu');
    final c = enveloppe['contenu'], signature = enveloppe['signature'];
    if (c is! Map || signature is! String) throw const ListeRefusee('format inattendu');
    final cle = cles[c['cle']];
    if (cle == null) throw const ListeRefusee('clé de signature inconnue');
    if (!verifierEd25519(octetsDepuisHex(cle), utf8.encode(jsonCanonique(c)), base64.decode(signature))) {
      throw const ListeRefusee('signature invalide');
    }
    // Le contenu n'est interprété qu'une fois la signature vérifiée.
    if (c['type'] != type) throw const ListeRefusee('type de liste inattendu');
    final numero = c['numero'];
    if (numero is! int || numero < numeroMinimum) throw const ListeRefusee('version plus ancienne que la liste actuelle');
    return ListeVerifiee(type, numero, DateTime.parse(c['emise_le'] as String), DateTime.parse(c['expire_le'] as String),
        List<Object?>.unmodifiable(c['domaines'] as List));
  } on ListeRefusee {
    rethrow;
  } catch (_) {
    throw const ListeRefusee('liste illisible');
  }
}

/// Stockage minimal requis (SharedPreferences dans l'application).
abstract interface class Coffre {
  String? lire(String cle);
  Future<void> ecrire(String cle, String valeur);
}

typedef Telechargeur = Future<String> Function(Uri adresse);

class GestionnaireListes {
  GestionnaireListes(this._coffre,
      {this.serveur = serveurListes, Telechargeur? telechargeur, this.cles = clesDeConfiance, DateTime Function()? horloge})
      : _telecharger = telechargeur ?? telechargerHttps,
        _maintenant = horloge ?? DateTime.now {
    for (final t in const ['officielle', 'noire']) {
      final brut = _coffre.lire('liste_$t');
      if (brut == null) continue;
      try {
        _appliquer(verifierListe(brut, type: t, cles: cles));
      } on ListeRefusee {
        // Cache altéré : on garde le registre intégré à l'application.
      }
    }
  }

  final Coffre _coffre;
  final String serveur;
  final Telechargeur _telecharger;
  final Map<String, String> cles;
  final DateTime Function() _maintenant;
  final _actives = <String, ListeVerifiee>{};

  List<ServiceOfficiel> services = registreIntegre;
  Set<String> listeNoire = listeNoireIntegree;
  DateTime? derniereVerification;
  String? derniereErreur;

  bool get serveurConfigure => serveur.isNotEmpty;
  int numero(String type) => _actives[type]?.numero ?? 0;
  bool get perimee => _actives.values.any((l) => l.perimee(_maintenant()));

  /// Vrai si le domaine ou l'un de ses parents figure sur la liste noire.
  bool estInterdit(String hote) {
    var h = hote;
    while (h.contains('.')) {
      if (listeNoire.contains(h)) return true;
      h = h.substring(h.indexOf('.') + 1);
    }
    return false;
  }

  Future<void> synchroniser() async {
    if (!serveurConfigure) return;
    derniereErreur = null;
    for (final (type, chemin) in const [('officielle', 'officielle'), ('noire', 'noire')]) {
      try {
        final brut = await _telecharger(Uri.parse('$serveur/api/v1/distribution/$chemin/'));
        final liste = verifierListe(brut, type: type, numeroMinimum: numero(type), cles: cles);
        if (liste.perimee(_maintenant())) throw const ListeRefusee('liste périmée');
        _appliquer(liste);
        await _coffre.ecrire('liste_$type', brut);
      } on ListeRefusee catch (e) {
        derniereErreur = e.motif;
      } catch (_) {
        derniereErreur = 'serveur injoignable';
      }
    }
    if (derniereErreur == null) derniereVerification = _maintenant();
  }

  void _appliquer(ListeVerifiee l) {
    if (l.type == 'officielle') {
      final s = l.domaines.map(ServiceOfficiel.depuisJson).nonNulls.toList();
      if (s.isEmpty) return;
      services = s;
    } else {
      listeNoire = {
        ...listeNoireIntegree,
        for (final d in l.domaines)
          if (d is String) normaliserHote(d) else if (d is Map && d['domaine'] is String) normaliserHote(d['domaine'] as String),
      }..remove('');
    }
    _actives[l.type] = l;
  }
}

/// Téléchargement strict : HTTPS, sans redirection, 2 Mo au plus.
Future<String> telechargerHttps(Uri adresse) async {
  if (adresse.scheme != 'https') throw const ListeRefusee('le serveur des listes doit être en HTTPS');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final requete = await client.getUrl(adresse)
      ..followRedirects = false;
    final reponse = await requete.close().timeout(const Duration(seconds: 15));
    if (reponse.statusCode != 200) throw const ListeRefusee('réponse inattendue du serveur');
    final octets = BytesBuilder(copy: false);
    await for (final bloc in reponse.timeout(const Duration(seconds: 15))) {
      octets.add(bloc);
      if (octets.length > 2 * 1024 * 1024) throw const ListeRefusee('liste trop volumineuse');
    }
    return utf8.decode(octets.takeBytes());
  } finally {
    client.close(force: true);
  }
}
