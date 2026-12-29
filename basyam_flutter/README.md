# Basyam 2.3

Navigateur du Burkina Faso, base Flutter (Android, Linux, Windows, macOS, iOS).
Moteur de rendu : Android System WebView (Chromium), WebKitGTK sous Linux, WebView2 (Edge) sous Windows.
Il est mis à jour par le système, pas par Basyam.

## Compiler

```bash
flutter pub get
flutter test
flutter build apk --release --split-per-abi --dart-define=BASYAM_SERVEUR=https://votre-serveur
```

Sans `BASYAM_SERVEUR`, l'application utilise le registre livré avec elle.

Avant toute distribution : créer `android/cle.properties` (voir `cle.properties.exemple`).
L'APK signé avec une nouvelle clé ne s'installe pas par-dessus les versions 1.x :
il faut d'abord les désinstaller.

## Linux

- Paquet prêt : `Basyam-v2.3.0-linux-amd64.deb` (Ubuntu 22.04 ou plus récent, Debian 12 ou plus récent).
- Sans droits administrateur : décompresser `Basyam-v2.3.0-linux-x64.tar.xz`, puis lancer `./Basyam/installer.sh`.
  Ce script met aussi à jour une version déjà installée dans `~/.local/share/Basyam`.
- Recompiler : `flutter build linux --release`.

## Windows

La compilation se fait obligatoirement sous Windows :

- sur un PC : `powershell -ExecutionPolicy Bypass -File windows\installateur\compiler.ps1`
  (prérequis en tête du script) ;
- ou sur GitHub : onglet Actions, « Basyam Windows », « Run workflow ». L'installateur
  se télécharge à la fin de l'exécution.

Résultat dans `build\installateur\` : un installateur et une version portable.

## Organisation

| Dossier | Rôle |
|---|---|
| `lib/securite/` | Détection, listes signées, décision avant chargement |
| `lib/navigateur.dart` | Onglets, veille, historique, favoris, réglages |
| `lib/moteur_webview.dart` | Lien avec le moteur de rendu |
| `lib/ui/` | Interface |
