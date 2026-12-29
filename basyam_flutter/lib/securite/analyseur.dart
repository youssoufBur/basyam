/// Détection locale des sites qui imitent un service officiel.
library;

import 'domaines.dart';

enum Verdict { officiel, gouvernemental, inconnu, suspect, fraude }

class Analyse {
  const Analyse(this.hote, this.verdict, {this.score = 0, this.raisons = const [], this.officiel});
  final String hote;
  final Verdict verdict;

  /// Risque de 0 à 100.
  final int score;
  final List<String> raisons;

  /// Service officiel concerné (site visité ou site imité).
  final String? officiel;
}

const seuilSuspect = 45;
const seuilFraude = 70;

const _zone = 'gov.bf';

/// États voisins ou partenaires : `impots.gov.bj` n'imite pas le Burkina.
final _etatEtranger = RegExp(r'\.(gov|gouv)\.(bj|ci|gh|ml|ne|ng|sn|tg|fr|ma|cm|uk)$');

const _motsPays = {'bf', 'burkina', 'burkinafaso', 'faso', 'ouaga', 'ouagadougou', 'burkinabe'};
const _motsConfiance = {
  'officiel', 'officielle', 'official', 'gouvernement', 'ministere', 'etat', 'securise', 'secure',
  'securite', 'verification', 'verifier', 'verif', 'connexion', 'login', 'compte', 'account',
  'inscription', 'recrutement', 'formulaire', 'dossier', 'paiement', 'payement', 'service', 'services',
};
const _motsAppat = {
  'gratuit', 'gratuite', 'bonus', 'cadeau', 'cadeaux', 'gain', 'gains', 'gagner', 'promo', 'promotion',
  'retrait', 'transfert', 'code', 'pin', 'credit', 'pret', 'recompense',
};
const _marques = {'orange', 'moov', 'telecel', 'wave', 'coris', 'sank'};
const _tldRisque = {
  'xyz', 'top', 'click', 'loan', 'work', 'gq', 'ml', 'cf', 'tk', 'buzz', 'icu', 'online', 'site',
  'website', 'shop', 'live',
};

class Analyseur {
  Analyseur(Iterable<String> officiels)
      : officiels = {for (final d in officiels) normaliserHote(d)}..remove('');

  final Set<String> officiels;

  /// Entrée du registre qui couvre [hote]. La zone `gov.bf` elle-même ne
  /// couvre pas ses sous-domaines : chacun doit être inscrit.
  String? officielPour(String hote) {
    for (final d in officiels) {
      if (hote == d || (d != _zone && hote.endsWith('.$d'))) return d;
    }
    return null;
  }

  Analyse analyser(String hoteBrut) {
    final hote = normaliserHote(hoteBrut);
    if (hote.isEmpty) return const Analyse('', Verdict.inconnu);

    final officiel = officielPour(hote);
    if (officiel != null) return Analyse(hote, Verdict.officiel, officiel: officiel);

    final uni = enUnicode(hote);
    final ascii = !uni.runes.any((r) => r > 127);
    final sq = squelette(uni);

    if (ascii && estSousDomaine(uni, _zone)) {
      final sosie = officiels.any((d) => d != _zone && squelette(d) == sq);
      if (!sosie) {
        return Analyse(hote, Verdict.gouvernemental, raisons: const [
          'Adresse de la zone réservée à l’État (.gov.bf), non inscrite au registre.'
        ]);
      }
    }
    if (_etatEtranger.hasMatch(uni)) return Analyse(hote, Verdict.inconnu);

    var score = 0;
    String? imite;
    final raisons = <String>[];
    void signal(int points, String raison) {
      score += points;
      raisons.add(raison);
    }

    // 1. Même apparence qu'un domaine officiel, ou à une lettre près.
    for (final d in officiels) {
      final sqd = squelette(d);
      if (sq == sqd) {
        imite = d;
        signal(90, 'Se lit comme « $d » mais utilise d’autres caractères.');
        break;
      }
      if (d.length >= 10 && distance(sq, sqd, max: 1) == 1) {
        imite = d;
        signal(75, 'Un seul caractère de différence avec « $d ».');
        break;
      }
    }

    // 2. Alphabets mélangés dans un même mot.
    if (!ascii && melangeAlphabets(uni)) {
      signal(50, 'Mélange des lettres de plusieurs alphabets.');
    }

    // 3. « gov.bf » recopié ailleurs que dans la zone officielle.
    final mots = uni.split(RegExp(r'[.\-_]')).where((m) => m.isNotEmpty).toList();
    final sqMots = mots.map(squelette).toList();
    for (var i = 0; i < sqMots.length; i++) {
      final m = sqMots[i];
      final colle = m.endsWith('govbf') || m.endsWith('gouvbf');
      final separe = (m == 'gov' || m == 'gouv') && i + 1 < sqMots.length && sqMots[i + 1] == 'bf';
      if (colle || separe) {
        final finale = separe && i + 2 == sqMots.length;
        signal(finale ? 50 : 75,
            'Recopie « gov.bf » alors que le site appartient à « ${domaineEnregistrable(uni)} ».');
        break;
      }
    }

    // 4. Combinaison service public + pays + mots de confiance.
    final corps = mots.length > 1 ? mots.sublist(0, mots.length - 1) : mots;
    String? motService;
    for (final d in officiels.where((d) => d != _zone)) {
      final nom = d.split('.').first;
      motService = corps
          .where((m) => squelette(m) == squelette(nom) || (nom.length >= 6 && distance(m, nom, max: 1) <= 1))
          .firstOrNull;
      if (motService != null) {
        imite ??= d;
        signal(20, 'Reprend le nom du service « $d ».');
        break;
      }
    }
    final pays = corps.where(_motsPays.contains).firstOrNull;
    final confiance = corps.where((m) => _motsConfiance.contains(m) && m != motService).firstOrNull;
    if (pays != null) signal(15, 'Mentionne le pays (« $pays ») sans être un site officiel.');
    if (confiance != null) signal(15, 'Emploie un mot rassurant : « $confiance ».');

    // 5. Mobile Money : marque associée à un appât.
    final marque = corps
        .where((m) => _marques.contains(m) || _marques.any((b) => m == '${b}money') || m == 'mobilemoney')
        .firstOrNull;
    if (marque != null) {
      final argent = marque.endsWith('money') || corps.contains('money') || corps.contains('momo');
      final appat = corps.where(_motsAppat.contains).firstOrNull;
      if (argent && (appat != null || confiance != null || pays != null)) {
        signal(45, 'Utilise le nom d’un service Mobile Money avec un mot d’appel.');
      } else if (appat != null) {
        signal(30, 'Associe une marque connue à un appât : « $appat ».');
      }
    }

    if (score > 0 && _tldRisque.contains(mots.last)) {
      signal(10, 'Extension « .${mots.last} » fréquente dans les arnaques.');
    }

    score = score.clamp(0, 100);
    if (score < seuilSuspect) return Analyse(hote, Verdict.inconnu, score: score);
    return Analyse(hote, score >= seuilFraude ? Verdict.fraude : Verdict.suspect,
        score: score, raisons: raisons, officiel: imite);
  }
}
