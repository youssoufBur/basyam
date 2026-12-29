/// Logos des sites : demandés au site lui-même (jamais à un service tiers),
/// contrôlés, réduits, puis conservés sur l'appareil.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart' show sha256;

import 'securite/domaines.dart';

class Icones {
  Icones({required this.autoriser, Directory? dossier, Future<Uint8List?> Function(Uri, int)? telecharger})
      : _dossier = dossier ?? _dossierParDefaut(),
        _telecharger = telecharger ?? telechargerIcone;

  /// Mêmes règles que la navigation : aucun contact avec un site signalé.
  final bool Function(String url) autoriser;
  final Directory _dossier;
  final Future<Uint8List?> Function(Uri, int) _telecharger;
  final _locales = <String, Future<Uint8List?>>{};
  final _distantes = <String, Future<Uint8List?>>{};
  final _echecs = <String, DateTime>{};
  final _attente = <Completer<void>>[];
  int _enCours = 0;

  static Directory _dossierParDefaut() {
    final e = Platform.environment;
    if (Platform.isWindows) return Directory('${e['LOCALAPPDATA'] ?? Directory.systemTemp.path}\\Basyam\\icones');
    final cache = '${e['XDG_CACHE_HOME'] ?? '${e['HOME']}/.cache'}/basyam';
    // Sur Android, systemTemp est le cache privé de l'application.
    return Directory(Platform.isAndroid ? '${Directory.systemTemp.path}/icones' : '$cache/icones');
  }

  File _fichier(String hote) => File('${_dossier.path}/${sha256.convert(utf8.encode(hote))}.png');

  /// Logo déjà présent sur l'appareil. Aucun accès au réseau.
  Future<Uint8List?> locale(String url) {
    final hote = hoteDe(url);
    if (hote.isEmpty) return Future.value();
    return _locales[hote] ??= () async {
      try {
        final f = _fichier(hote);
        return await f.exists() ? await f.readAsBytes() : null;
      } catch (_) {
        return null;
      }
    }();
  }

  /// Logo local, sinon demandé au site.
  ///
  /// [entete] : balises `<link>` de la page déjà ouverte. Elles évitent une
  /// demande et fonctionnent même si le site refuse les requêtes directes.
  /// Un échec (coupure réseau…) est retenté après dix minutes, ou dès que la
  /// page est ouverte.
  Future<Uint8List?> obtenir(String url, {String? entete}) {
    final hote = hoteDe(url);
    if (hote.isEmpty) return Future.value();
    final echec = _echecs[hote];
    if (echec != null && (entete != null || DateTime.now().difference(echec) > const Duration(minutes: 10))) {
      _echecs.remove(hote);
      _distantes.remove(hote);
    }
    return _distantes[hote] ??= () async {
      final connue = await locale(url);
      if (connue != null) return connue;
      final image = await _aSonTour(() => _chercher(Uri.parse(url), entete));
      if (image == null) {
        _echecs[hote] = DateTime.now();
        return null;
      }
      _locales[hote] = Future.value(image);
      try {
        await _dossier.create(recursive: true);
        await _fichier(hote).writeAsBytes(image);
      } catch (_) {
        // Sans cache, le logo sera redemandé au prochain lancement.
      }
      return image;
    }();
  }

  /// Quatre sites à la fois : une longue liste ne sature pas la connexion.
  Future<T> _aSonTour<T>(Future<T> Function() f) async {
    if (_enCours >= 4) {
      final tour = Completer<void>();
      _attente.add(tour);
      await tour.future;
    } else {
      _enCours++;
    }
    try {
      return await f();
    } finally {
      _attente.isEmpty ? _enCours-- : _attente.removeAt(0).complete();
    }
  }

  Future<Uint8List?> _chercher(Uri site, String? entete) async {
    final base = Uri(scheme: 'https', host: site.host);
    final candidats = <Uri>[];
    if (entete != null) candidats.addAll(liensIcones(entete, site));
    final page = candidats.isEmpty ? await _lire(base.replace(path: '/'), 400 * 1024) : null;
    if (page != null) candidats.addAll(liensIcones(utf8.decode(page, allowMalformed: true), base));
    candidats.addAll([base.replace(path: '/apple-touch-icon.png'), base.replace(path: '/favicon.ico')]);
    for (final c in candidats.take(5)) {
      final brut = await _lire(c, 512 * 1024);
      final image = brut == null ? null : await normaliser(brut);
      if (image != null) return image;
    }
    return null;
  }

  Future<Uint8List?> _lire(Uri u, int maximum) async {
    if (u.scheme != 'https' || estAdresseInterne(u.host) || !autoriser('$u')) return null;
    try {
      return await _telecharger(u, maximum);
    } catch (_) {
      return null;
    }
  }

  /// Les logos révèlent les sites visités : ils partent avec l'historique.
  Future<void> effacer() async {
    _locales.clear();
    _distantes.clear();
    _echecs.clear();
    try {
      if (await _dossier.exists()) await _dossier.delete(recursive: true);
    } catch (_) {}
  }
}

/// Une page ne doit pas nous faire interroger le réseau local.
bool estAdresseInterne(String hote) =>
    hote.isEmpty || hote.contains(':') || hote == 'localhost' || hote.endsWith('.local') || !hote.contains('.') ||
    RegExp(r'^[\d.]+$').hasMatch(hote);

/// Logos déclarés dans l'en-tête de la page, du plus adapté au moins adapté.
List<Uri> liensIcones(String html, Uri base) {
  final trouves = <(int, Uri)>[];
  for (final m in RegExp(r'<link\b[^>]*>', caseSensitive: false).allMatches(html).take(200)) {
    String? attribut(String nom) {
      final a = RegExp('\\b$nom\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))', caseSensitive: false).firstMatch(m[0]!);
      return a == null ? null : (a[1] ?? a[2] ?? a[3])!.replaceAll('&amp;', '&');
    }

    final rel = attribut('rel')?.toLowerCase() ?? '', lien = attribut('href');
    if (lien == null || !rel.split(' ').any((r) => r == 'icon' || r.startsWith('apple-touch-icon'))) continue;
    if (lien.startsWith('data:') || lien.contains('.svg') || (attribut('type') ?? '').contains('svg')) continue;
    final Uri uri;
    try {
      uri = base.resolve(lien);
    } on FormatException {
      continue;
    }
    final taille = int.tryParse(RegExp(r'^\d+').stringMatch(attribut('sizes') ?? '') ?? '') ?? (rel.contains('apple') ? 180 : 16);
    // Idéal : assez grand pour être net, sans télécharger une affiche.
    trouves.add((taille >= 64 && taille <= 256 ? 0 : taille > 256 ? 1 : 1000 - taille, uri));
  }
  trouves.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final t in trouves) t.$2];
}

/// Vérifie l'image et la réécrit en PNG de 128 px au plus.
Future<Uint8List?> normaliser(Uint8List brut) async {
  try {
    final tampon = await ui.ImmutableBuffer.fromUint8List(imageDansIco(brut));
    final d = await ui.ImageDescriptor.encoded(tampon);
    // Dimensions lues avant décodage : une image piégée n'épuise pas la mémoire.
    if (d.width < 16 || d.height < 16 || d.width > 2048 || d.height > 2048) return null;
    final reduire = d.width > 128 || d.height > 128;
    final codec = await d.instantiateCodec(
        targetWidth: reduire && d.width >= d.height ? 128 : null, targetHeight: reduire && d.height > d.width ? 128 : null);
    final image = (await codec.getNextFrame()).image;
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    codec.dispose();
    return png?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

/// Un fichier .ico contient plusieurs images : extrait la plus grande.
Uint8List imageDansIco(Uint8List o) {
  if (o.length < 22 || o[0] != 0 || o[1] != 0 || o[2] != 1 || o[3] != 0) return o;
  final v = ByteData.sublistView(o);
  final n = v.getUint16(4, Endian.little);
  var largeur = -1, debut = 0, taille = 0;
  for (var i = 0; i < n && 22 + i * 16 <= o.length; i++) {
    final e = 6 + i * 16, l = o[e] == 0 ? 256 : o[e];
    final t = v.getUint32(e + 8, Endian.little), d = v.getUint32(e + 12, Endian.little);
    if (l > largeur && t > 40 && d + t <= o.length) (largeur, debut, taille) = (l, d, t);
  }
  if (largeur < 0) return o;
  final image = Uint8List.sublistView(o, debut, debut + taille);
  if (image[0] == 0x89 && image[1] == 0x50) return image; // PNG
  // Sinon, bitmap sans en-tête de fichier ; seul le format 32 bits est repris.
  final b = ByteData.sublistView(image);
  final entete = b.getUint32(0, Endian.little), l = b.getInt32(4, Endian.little), h = b.getInt32(8, Endian.little) ~/ 2;
  if (entete < 40 || b.getUint16(14, Endian.little) != 32 || l <= 0 || h <= 0 || l > 256 || h > 256) return o;
  final pixels = l * h * 4;
  if (entete + pixels > image.length) return o;
  // En-tête V4 : indispensable pour conserver la transparence.
  final bmp = Uint8List(122 + pixels), w = ByteData.sublistView(bmp);
  bmp.setAll(0, [0x42, 0x4d]);
  w
    ..setUint32(2, bmp.length, Endian.little)
    ..setUint32(10, 122, Endian.little)
    ..setUint32(14, 108, Endian.little)
    ..setInt32(18, l, Endian.little)
    ..setInt32(22, h, Endian.little)
    ..setUint16(26, 1, Endian.little)
    ..setUint16(28, 32, Endian.little)
    ..setUint32(30, 3, Endian.little)
    ..setUint32(34, pixels, Endian.little)
    ..setUint32(54, 0x00ff0000, Endian.little)
    ..setUint32(58, 0x0000ff00, Endian.little)
    ..setUint32(62, 0x000000ff, Endian.little)
    ..setUint32(66, 0xff000000, Endian.little)
    ..setUint32(70, 0x73524742, Endian.little);
  bmp.setRange(122, 122 + pixels, image, entete);
  return bmp;
}

/// HTTPS seulement, trois redirections, taille bornée, aucun cookie.
Future<Uint8List?> telechargerIcone(Uri adresse, int maximum) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..userAgent = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36';
  try {
    var u = adresse;
    for (var saut = 0; saut < 4; saut++) {
      if (u.scheme != 'https' || estAdresseInterne(u.host)) return null;
      final r = await (await client.getUrl(u)..followRedirects = false).close().timeout(const Duration(seconds: 10));
      if (r.isRedirect) {
        final suite = r.headers.value('location');
        if (suite == null) return null;
        u = u.resolve(suite);
        continue;
      }
      if (r.statusCode != 200) return null;
      final html = r.headers.contentType?.subType == 'html';
      final octets = BytesBuilder(copy: false);
      await for (final bloc in r.timeout(const Duration(seconds: 10))) {
        octets.add(bloc);
        // D'une page, seul l'en-tête compte : on s'arrête à la limite.
        if (octets.length > maximum) return html ? octets.takeBytes() : null;
      }
      return octets.takeBytes();
    }
    return null;
  } finally {
    client.close(force: true);
  }
}
