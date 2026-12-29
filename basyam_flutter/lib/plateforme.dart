/// Services du système : téléchargements, partage, liens entrants, fichiers.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract final class Plateforme {
  static const _canal = MethodChannel('bf.eliteit.basyam/systeme');

  static Future<T?> _appel<T>(String methode, [Map<String, Object?>? arguments]) async {
    try {
      return await _canal.invokeMethod<T>(methode, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('Basyam : $methode a échoué (${e.code})');
      return null;
    }
  }

  static void ecouterLiens(void Function(String) ouvrir, {void Function(bool prive)? nouvelOnglet}) {
    _canal.setMethodCallHandler((appel) async {
      if (appel.method == 'nouveauLien' && appel.arguments is String) ouvrir(appel.arguments as String);
      if (appel.method == 'nouvelOnglet') nouvelOnglet?.call(appel.arguments == true);
    });
  }

  static Future<String?> lienInitial() => _appel<String>('lienInitial');

  /// Confie le fichier au gestionnaire de téléchargements d'Android.
  static Future<bool> telecharger(String url, String nom, {String? mime, String? agent, bool prive = false}) async =>
      await _appel<bool>('telecharger', {'url': url, 'nom': nom, 'mime': mime, 'agent': agent, 'prive': prive}) ?? false;

  static Future<bool> voirTelechargements() async {
    if (estBureau) return _ouvrirParLeSysteme(dossierTelechargements());
    return await _appel<bool>('voirTelechargements') ?? false;
  }

  static Future<bool> partager(String texte) async {
    if (await _appel<bool>('partager', {'texte': texte}) ?? false) return true;
    await Clipboard.setData(ClipboardData(text: texte));
    return false;
  }

  /// Ouvre tel:, mailto:, sms: ou geo: dans l'application adaptée.
  static Future<bool> ouvrirExterne(String url) async {
    if (!RegExp(r'^(tel|mailto|sms|geo):', caseSensitive: false).hasMatch(url)) return false;
    if (estBureau) return _ouvrirParLeSysteme(url);
    return await _appel<bool>('ouvrirExterne', {'url': url}) ?? false;
  }

  static Future<List<String>> choisirFichiers(List<String> types, {bool plusieurs = false}) async =>
      (await _appel<List<Object?>>('choisirFichiers', {'types': types, 'plusieurs': plusieurs}))
          ?.whereType<String>()
          .toList() ??
      const [];

  /// Masque l'écran privé dans les captures et la liste des applications.
  static Future<void> ecranPrive(bool actif) => _appel<void>('ecranPrive', {'actif': actif});

  static Future<bool> navigateurParDefaut() async => await _appel<bool>('navigateurParDefaut') ?? false;

  static bool get estBureau => Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  /// Sous Linux, la page est une vue native posée au-dessus de l'interface :
  /// il faut l'écarter dès qu'un menu ou une fenêtre s'ouvre.
  static bool get pageAuDessus => Platform.isLinux;

  static bool get gereNavigateurParDefaut => Platform.isAndroid;

  static String dossierTelechargements() {
    final maison = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? '.';
    for (final n in ['Téléchargements', 'Downloads']) {
      if (Directory('$maison/$n').existsSync()) return '$maison/$n';
    }
    return maison;
  }

  /// Chemin libre pour un fichier : jamais d'écrasement, nom sans piège.
  static String cheminTelechargement(String nom, {String? dossier}) {
    final base = dossier ?? dossierTelechargements(), sep = Platform.pathSeparator;
    final propre = nomSur(nom);
    final point = propre.lastIndexOf('.');
    final tige = point > 0 ? propre.substring(0, point) : propre, ext = point > 0 ? propre.substring(point) : '';
    var chemin = '$base$sep$propre';
    for (var n = 1; FileSystemEntity.typeSync(chemin, followLinks: false) != FileSystemEntityType.notFound; n++) {
      chemin = '$base$sep$tige ($n)$ext';
    }
    return chemin;
  }

  /// Le nom vient du serveur : ni chemin, ni caractère interdit, ni inversion
  /// de texte, ni nom réservé de Windows.
  static String nomSur(String brut) {
    var n = brut.replaceAll('\\', '/').split('/').last
        .replaceAll(RegExp('[\x00-\x1f\x7f:*?"<>|\u200b-\u200f\u202a-\u202e\u2060-\u2069\ufeff]'), '_')
        .replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
    if (n.length > 120) n = n.substring(n.length - 120);
    if (RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)(\.|$)', caseSensitive: false).hasMatch(n)) n = '_$n';
    return n.isEmpty ? 'telechargement' : n;
  }

  static Future<bool> _ouvrirParLeSysteme(String cible) async {
    try {
      if (Platform.isWindows) {
        // rundll32 et non « cmd /c start » : aucune interprétation de la cible.
        await Process.start('rundll32.exe', ['url.dll,FileProtocolHandler', cible], mode: ProcessStartMode.detached);
        return true;
      }
      return (await Process.run(Platform.isMacOS ? 'open' : 'xdg-open', [cible])).exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}
