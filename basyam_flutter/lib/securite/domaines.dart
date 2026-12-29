/// Normalisation des noms de domaine. Aucun accès réseau : tout reste local.
library;

/// Suffixes sous lesquels n'importe qui (ou une autorité) enregistre un nom.
/// Liste courte et volontaire : elle sert à regrouper les sous-domaines.
const suffixesComposes = {
  'gov.bf', 'com.bf', 'org.bf', 'net.bf', 'edu.bf', 'co.uk', 'org.uk', 'gov.uk',
  'gouv.fr', 'gouv.ci', 'co.ci', 'gouv.sn', 'gouv.ml', 'gov.ml', 'gouv.bj',
  'gouv.ne', 'gouv.tg', 'gov.gh', 'com.gh', 'com.ng', 'gov.ng', 'co.za',
  'com.br', 'com.au', 'co.jp', 'co.in',
};

/// Hôte d'une adresse, ou chaîne vide si l'adresse est invalide.
///
/// S'appuie sur [Uri], comme le navigateur : `https://impots.gov.bf:x@evil.com`
/// donne bien `evil.com`.
String hoteDe(String adresse) {
  final texte = adresse.trim();
  final uri = Uri.tryParse(texte.contains('://') ? texte : 'https://$texte');
  return uri == null ? '' : normaliserHote(uri.host);
}

/// Adresse d'origine d'une page traduite par Google, ou null.
///
/// Google sert `https://www.a-b.bf/x` sous `https://www-a--b-bf.translate.goog/x` :
/// c'est le site d'origine qu'il faut contrôler, pas l'adresse de traduction.
String? originaleTraduction(String adresse) {
  final uri = Uri.tryParse(adresse);
  if (uri == null) return null;
  final hote = uri.host.toLowerCase();
  if (hote == 'translate.google.com' && uri.path == '/translate') {
    final u = _parametres(uri)?['u'];
    return u == null || u.isEmpty ? null : u.contains('://') ? u : 'https://$u';
  }
  const suffixe = '.translate.goog';
  if (!hote.endsWith(suffixe)) return null;
  final code = hote.substring(0, hote.length - suffixe.length);
  final origine = code.replaceAll('--', '\u0000').replaceAll('-', '.').replaceAll('\u0000', '-');
  final reste = uri.query.split('&').where((p) => p.isNotEmpty && !p.startsWith('_x_tr_')).join('&');
  return 'https://$origine${uri.path}${reste.isEmpty ? '' : '?$reste'}';
}

Map<String, String>? _parametres(Uri u) {
  try {
    return u.queryParameters;
  } catch (_) {
    return null; // Encodage invalide.
  }
}

String normaliserHote(String hote) {
  var h = hote.trim();
  if (h.contains('%')) {
    try {
      h = Uri.decodeComponent(h);
    } catch (_) {
      return '';
    }
  }
  h = h.toLowerCase().replaceAll(RegExp('[\u3002\uFF0E\uFF61]'), '.');
  while (h.endsWith('.')) {
    h = h.substring(0, h.length - 1);
  }
  if (h.startsWith('www.')) h = h.substring(4);
  return h.length > 253 ? '' : h;
}

/// Convertit les étiquettes `xn--` en Unicode pour révéler les imitations.
String enUnicode(String hote) => hote.split('.').map((e) {
      if (!e.startsWith('xn--')) return e;
      return decoderPunycode(e.substring(4)) ?? e;
    }).join('.');

/// Décodage Punycode (RFC 3492). Retourne null si l'entrée est invalide.
String? decoderPunycode(String entree) {
  const base = 36, tMin = 1, tMax = 26, skew = 38, damp = 700;
  var n = 128, i = 0, biais = 72;
  final sortie = <int>[];
  final sep = entree.lastIndexOf('-');
  if (sep > 0) sortie.addAll(entree.substring(0, sep).codeUnits);
  var p = sep > 0 ? sep + 1 : 0;
  while (p < entree.length) {
    final ancien = i;
    var poids = 1;
    for (var k = base;; k += base) {
      if (p >= entree.length) return null;
      final c = entree.codeUnitAt(p++);
      final chiffre = c >= 48 && c <= 57
          ? c - 22
          : c >= 97 && c <= 122
              ? c - 97
              : -1;
      if (chiffre < 0) return null;
      i += chiffre * poids;
      if (i > 0x7fffffff) return null;
      final t = k <= biais ? tMin : (k >= biais + tMax ? tMax : k - biais);
      if (chiffre < t) break;
      poids *= base - t;
    }
    final taille = sortie.length + 1;
    var delta = ancien == 0 ? i ~/ damp : (i - ancien) ~/ 2;
    delta += delta ~/ taille;
    var k = 0;
    while (delta > ((base - tMin) * tMax) ~/ 2) {
      delta ~/= base - tMin;
      k += base;
    }
    biais = k + ((base - tMin + 1) * delta) ~/ (delta + skew);
    n += i ~/ taille;
    i %= taille;
    if (n > 0x10ffff || (n >= 0xd800 && n <= 0xdfff)) return null;
    sortie.insert(i++, n);
  }
  return String.fromCharCodes(sortie);
}

/// Domaine que son propriétaire a réellement enregistré.
/// `a.b.exemple.com` → `exemple.com` ; `x.impots.gov.bf` → `impots.gov.bf`.
String domaineEnregistrable(String hote) {
  final e = hote.split('.');
  if (e.length <= 2) return hote;
  final deux = e.sublist(e.length - 2).join('.');
  return e.sublist(e.length - (suffixesComposes.contains(deux) ? 3 : 2)).join('.');
}

bool estSousDomaine(String hote, String parent) => hote == parent || hote.endsWith('.$parent');

const _confusables = {
  // Cyrillique
  'а': 'a', 'е': 'e', 'о': 'o', 'р': 'p', 'с': 'c', 'у': 'y', 'х': 'x', 'і': 'i', 'ј': 'j',
  'ѕ': 's', 'ԁ': 'd', 'ԛ': 'q', 'ԝ': 'w', 'в': 'b', 'н': 'h', 'к': 'k', 'м': 'm', 'т': 't',
  'г': 'r', 'п': 'n', 'ь': 'b', 'һ': 'h', 'ӏ': 'l',
  // Grec
  'α': 'a', 'β': 'b', 'ο': 'o', 'ν': 'v', 'ρ': 'p', 'τ': 't', 'υ': 'u', 'ι': 'i', 'κ': 'k',
  'ε': 'e', 'η': 'n', 'χ': 'x', 'γ': 'y',
  // Latin étendu
  'ı': 'i', 'ɡ': 'g', 'ɑ': 'a', 'ł': 'l', 'ø': 'o', 'đ': 'd',
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', 'ạ': 'a',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ẹ': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ị': 'i',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ō': 'o', 'ọ': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ụ': 'u',
  'ç': 'c', 'ñ': 'n', 'ṭ': 't', 'ṃ': 'm', 'ş': 's', 'ș': 's', 'ţ': 't', 'ț': 't', 'ġ': 'g',
  // Chiffres et formes proches
  '0': 'o', '1': 'l', '3': 'e', '4': 'a', '5': 's', 'i': 'l',
  // Tirets
  '‐': '-', '‑': '-', '–': '-', '—': '-',
};

/// « Squelette » visuel : deux noms de même squelette se ressemblent à l'œil.
String squelette(String texte) {
  String passe(String s) => s.split('').map((c) => _confusables[c] ?? c).join();
  return passe(passe(texte)).replaceAll('rn', 'm').replaceAll('vv', 'w');
}

/// Vrai si une même étiquette mélange alphabet latin et cyrillique/grec.
bool melangeAlphabets(String hote) => hote.split('.').any((e) =>
    RegExp('[a-z]').hasMatch(e) && RegExp('[\u0370-\u03ff\u0400-\u052f]').hasMatch(e));

/// Distance de Damerau-Levenshtein, plafonnée à [max] + 1.
int distance(String a, String b, {int max = 3}) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var avant = <int>[], prec = List.generate(b.length + 1, (j) => j);
  for (var i = 1; i <= a.length; i++) {
    final cour = [i, ...List.filled(b.length, 0)];
    for (var j = 1; j <= b.length; j++) {
      final cout = a[i - 1] == b[j - 1] ? 0 : 1;
      var v = prec[j] + 1;
      if (cour[j - 1] + 1 < v) v = cour[j - 1] + 1;
      if (prec[j - 1] + cout < v) v = prec[j - 1] + cout;
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] && avant[j - 2] + 1 < v) {
        v = avant[j - 2] + 1;
      }
      cour[j] = v;
    }
    avant = prec;
    prec = cour;
  }
  return prec.last > max ? max + 1 : prec.last;
}
