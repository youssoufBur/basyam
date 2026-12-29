/// Moteur réel : Chromium (Android System WebView) ou WebKit selon le système.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_all/webview_all.dart';
import 'package:webview_all_android/webview_all_android.dart';

import 'moteur.dart';
import 'plateforme.dart';
import 'securite/traceurs.dart';

class FabriqueWebView implements FabriqueMoteur {
  static const _prefixe = 'prive_';
  WebViewProfile? _profil;

  /// Sous Linux, seul un profil nommé conserve cookies et données de sites.
  Future<WebViewProfile?>? _principal;
  Future<WebViewProfile?> _profilPrincipal() =>
      Platform.isLinux ? _principal ??= WebViewProfile.create(name: 'principal') : Future.value();
  Future<WebViewProfile?>? _creation;

  /// À appeler au démarrage : supprime les sessions privées restées sur le
  /// disque après un arrêt brutal.
  Future<void> nettoyerRestes() async {
    try {
      final gestion = WebViewProfileManager();
      for (final p in await gestion.listProfiles() ?? const <WebViewProfileInfo>[]) {
        if (p.name.startsWith(_prefixe)) await gestion.requestDeletion(p.name);
      }
    } catch (e) {
      debugPrint('Basyam : nettoyage des sessions privées impossible ($e)');
    }
  }

  Future<WebViewProfile?> _profilPrive() async {
    final capacites = await WebViewSession.getCapabilities();
    // Magasin éphémère du moteur quand il existe, sinon profil nommé détruit
    // à la fermeture.
    if (capacites.incognitoSupport == WebViewIncognitoSupport.nativeStore) return WebViewProfile.create();
    if (!capacites.namedProfiles) return null;
    return WebViewProfile.create(name: '$_prefixe${DateTime.now().millisecondsSinceEpoch}');
  }

  @override
  Future<MoteurWeb> creer(EcouteurMoteur ecouteur, {required bool prive}) async {
    void permission(WebViewPermissionRequest r) {
      r.deny();
      ecouteur.permissionRefusee(r.types.map((t) => t.name).join(', '));
    }

    WebViewSession? session;
    if (prive) {
      _profil ??= await (_creation ??= _profilPrive());
      _creation = null;
      session = await _profil?.createSession(onPermissionRequest: permission);
      if (session == null) throw const ModePriveIndisponible();
    } else {
      session = await (await _profilPrincipal())?.createSession(onPermissionRequest: permission) ??
          await WebViewSession.create(mode: WebViewSessionMode.shared, onPermissionRequest: permission);
    }
    final m = _MoteurWebView(session?.controller ?? WebViewController(onPermissionRequest: permission), session, ecouteur, prive);
    await m.preparer();
    return m;
  }

  @override
  Future<void> oublierPrive() async {
    final p = _profil;
    _profil = null;
    if (p == null) return;
    try {
      await p.close();
      await p.whenReleased;
      if (p.name case final nom?) await WebViewProfileManager().requestDeletion(nom);
    } catch (e) {
      debugPrint('Basyam : fermeture de la session privée incomplète ($e)');
    }
  }

  @override
  Future<void> effacer({required bool cookies, required bool cache}) async {
    final p = await _profilPrincipal();
    if (cookies) await (p?.cookieManager ?? WebViewCookieManager()).clearCookies();
    if (cookies && cache) {
      await (p?.dataManager ?? WebViewDataManager()).clearAllWebsiteData();
    } else if (cache) {
      final s = await p?.createSession();
      await (s?.controller ?? WebViewController()).clearCache();
      await s?.close();
    }
  }
}

class _MoteurWebView implements MoteurWeb {
  _MoteurWebView(this._c, this._session, this._e, this._prive);
  final WebViewController _c;
  final WebViewSession? _session;
  final EcouteurMoteur _e;
  final bool _prive;
  bool _ferme = false;
  String? _agentMobile;

  @override
  late final Widget vue = WebViewWidget(
    controller: _c,
    gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
  );

  Future<void> _essayer(String quoi, FutureOr<void> Function() f) async {
    if (_ferme) return;
    try {
      await f();
    } catch (e) {
      debugPrint('Basyam : $quoi non appliqué ($e)');
    }
  }

  Future<void> preparer() async {
    await _c.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _c.setNavigationDelegate(NavigationDelegate(
      onNavigationRequest: (r) =>
          _e.autoriser(r.url, cadrePrincipal: r.isMainFrame) ? NavigationDecision.navigate : NavigationDecision.prevent,
      onPageStarted: _e.debut,
      onProgress: _e.progression,
      onPageFinished: _e.fin,
      onTitleChange: (t) => _e.titreChange(t),
      onUrlChange: (c) {
        if (c.url case final u?) _e.adresseChange(u);
      },
      onWebResourceError: (err) {
        if (err.isForMainFrame ?? false) _e.erreur(err.description, err.url);
      },
      onSslAuthError: (err) {
        err.cancel();
        _e.certificatInvalide('');
      },
    ));

    if (_c.platform case final AndroidWebViewController a) {
      await _essayer('contenu mixte', () => a.setMixedContentMode(MixedContentMode.neverAllow));
      await _essayer('accès fichiers', () => a.setAllowFileAccess(false));
      await _essayer('géolocalisation', () => a.setGeolocationEnabled(false));
    }
    await _essayer('identité', () async {
      // Agent réel du moteur, sans la mention « wv » qui fait servir des
      // pages réduites. La version affichée reste donc toujours exacte.
      final ua = await _c.getUserAgent();
      if (ua == null || !ua.contains('; wv')) return;
      _agentMobile = ua.replaceFirst('; wv', '').replaceFirst(RegExp(r'Version/\S+ '), '');
      await _c.setUserAgent(_agentMobile);
    });
    await _essayer('téléchargements', () => _c.setDownloadDelegate(WebViewDownloadDelegate(
        onDownloadRequest: _telecharger,
        onDownloadResult: (r) {
          if (r.status == WebViewDownloadStatus.completed) _e.finTelechargement(reussi: true);
          if (r.status == WebViewDownloadStatus.failed) _e.finTelechargement(reussi: false);
        })));
    await _essayer('choix de fichiers', () async {
      if (!Platform.isAndroid) return;
      await _c.setFileSelector((p) =>
          Plateforme.choisirFichiers(p.acceptTypes, plusieurs: p.mode == WebViewFileSelectorMode.openMultiple));
    });
    await _essayer('fenêtres', () => _c.setNewWindowDelegate((r) async {
          await _e.nouvelleFenetre(r.isUserGesture == false ? '' : r.url?.toString(), (ecouteur) async {
            final enfant = await r.createController();
            if (enfant == null) return null;
            final m = _MoteurWebView(enfant, null, ecouteur, _prive);
            await m.preparer();
            return await r.attach(enfant) ? m : null;
          });
        }));
    await _essayer('fermeture', () => _c.setOnWindowCloseRequested(_e.fermetureDemandee));
    await _essayer('surveillance du moteur', () => _c.setOnProcessFailed((_) => _e.plantage()));
  }

  Future<WebViewDownloadDecision> _telecharger(WebViewDownloadRequest r) async {
    final nom = r.suggestedFilename ?? 'telechargement';
    final chemin = await _e.telechargement(DemandeTelechargement(r.url, nom, taille: r.contentLength, mime: r.mimeType));
    if (chemin == null) return const WebViewDownloadDecision.cancel();
    if (r.supportedActions.contains(WebViewDownloadAction.saveToFile) && chemin.isNotEmpty) {
      return WebViewDownloadDecision.saveToFile(chemin);
    }
    await Plateforme.telecharger(r.url, nom, mime: r.mimeType, agent: r.userAgent, prive: _prive);
    return const WebViewDownloadDecision.handledExternally();
  }

  @override
  Future<void> ouvrir(String url) => _c.loadRequest(Uri.parse(url));
  @override
  Future<void> recharger() => _c.reload();
  @override
  Future<void> arreter() => _essayer('arrêt', _c.stopLoading);
  @override
  Future<void> reculer() => _c.goBack();
  @override
  Future<void> avancer() => _c.goForward();
  @override
  Future<bool> peutReculer() async => !_ferme && await _c.canGoBack();
  @override
  Future<bool> peutAvancer() async => !_ferme && await _c.canGoForward();

  @override
  Future<int?> chercher(String texte, {bool suivant = true}) async =>
      (await _c.findText(texte, forward: suivant))?.matchCount;
  @override
  Future<void> finRecherche() => _essayer('fin de recherche', _c.clearFindMatches);

  @override
  Future<void> versionBureau(bool active) => _essayer('version ordinateur', () async {
        final mobile = _agentMobile;
        if (mobile == null) return;
        final chrome = RegExp(r'Chrome/\S+').stringMatch(mobile) ?? '';
        await _c.setUserAgent(active
            ? 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) $chrome Safari/537.36'
            : mobile);
      });

  @override
  Future<void> zoom(int pourcent) => _essayer('zoom', () async {
        if (_c.platform case final AndroidWebViewController a) {
          await a.setTextZoom(pourcent);
        } else {
          await _c.setPageZoom(pourcent / 100);
        }
      });

  @override
  Future<void> bloquer({required bool traceurs, required Iterable<String> interdits}) => _essayer('filtrage', () async {
        await _c.setContentRules([
          for (final d in {...interdits.where((d) => RegExp(r'^[a-z0-9.-]+$').hasMatch(d)), if (traceurs) ...domainesTraceurs})
            for (final motif in ['https://$d/*', 'https://*.$d/*']) WebViewContentRule(urlPattern: motif),
        ]);
      });

  /// Gêne la saisie sur un site signalé que l'usager a choisi d'ouvrir. Une
  /// page hostile peut contourner ce script : c'est un garde-fou, pas un mur.
  @override
  Future<void> gelerFormulaires() => _essayer('gel des formulaires', () => _c.runJavaScript('''
(()=>{const f=()=>document.querySelectorAll('input,textarea,select,button[type=submit]').forEach(e=>{e.disabled=true;e.value=''});
f();new MutationObserver(f).observe(document.documentElement,{childList:true,subtree:true});
document.addEventListener('submit',e=>{e.preventDefault();e.stopImmediatePropagation()},true)})()'''));

  @override
  Future<void> imprimer() => _essayer('impression', () => _c.runJavaScript('window.print()'));

  @override
  Future<Uint8List?> capture() async {
    if (_ferme) return null;
    try {
      return await _c.takeScreenshot().timeout(const Duration(milliseconds: 600));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> enteteLogos() async {
    if (_ferme) return null;
    try {
      final r = '${await _c.runJavaScriptReturningResult("Array.from(document.querySelectorAll('link[rel~=icon],link[rel^=apple-touch-icon]')).slice(0,20).map(e=>e.outerHTML).join('').slice(0,20000)")}';
      // Android rend la chaîne encodée en JSON.
      return r.startsWith('"') ? jsonDecode(r) as String : r;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> fermer() async {
    if (_ferme) return;
    await arreter();
    _ferme = true;
    try {
      final s = _session;
      if (s != null) {
        await s.close();
      } else {
        await _c.loadRequest(Uri.parse('about:blank'));
      }
    } catch (e) {
      debugPrint('Basyam : fermeture du moteur ($e)');
    }
  }
}
