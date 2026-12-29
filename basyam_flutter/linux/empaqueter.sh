#!/usr/bin/env bash
# Fabrique le .deb et l'archive Linux de Basyam, après
# « flutter build linux --release ». À lancer depuis n'importe où :
#   basyam_flutter/linux/empaqueter.sh
# Prérequis : patchelf, imagemagick, dpkg-deb, xz.
set -euo pipefail
umask 022

PROJET="$(cd "$(dirname "$0")/.." && pwd)"
LINUX="$PROJET/linux"
BUNDLE="$PROJET/build/linux/x64/release/bundle"
SORTIE="$PROJET/build/installateur"
VERSION="$(sed -nE 's/^version:[[:space:]]*([0-9.]+).*/\1/p' "$PROJET/pubspec.yaml")"
[ -n "$VERSION" ] || { echo "Version introuvable dans pubspec.yaml"; exit 1; }
[ -x "$BUNDLE/basyam" ] || { echo "Lancez d'abord : flutter build linux --release"; exit 1; }

TRAVAIL="$(mktemp -d)"
trap 'rm -rf -- "${TRAVAIL:?}"' EXIT
mkdir -p "$SORTIE"

# --- Application et icônes, communes aux deux formats
APP="$TRAVAIL/app"
mkdir -p "$APP" "$TRAVAIL/icones"
cp -r "$BUNDLE/basyam" "$BUNDLE/data" "$BUNDLE/lib" "$APP/"
# Les greffons gardent sinon le chemin de la machine de compilation.
for lib in "$APP"/lib/*_plugin.so; do
  [ -f "$lib" ] && patchelf --set-rpath '$ORIGIN' "$lib"
done
for t in 48 128 256 512; do
  convert "$PROJET/assets/logo_fox.png" -background none -resize "${t}x$t" \
    -gravity center -extent "${t}x$t" "$TRAVAIL/icones/$t.png"
done

# --- Paquet Debian / Ubuntu
DEB="$TRAVAIL/deb"
mkdir -p "$DEB/DEBIAN" "$DEB/opt" "$DEB/usr/bin" "$DEB/usr/share/applications"
cp -r "$APP" "$DEB/opt/basyam"
ln -s /opt/basyam/basyam "$DEB/usr/bin/basyam"
cp "$LINUX/bf.eliteit.basyam.desktop" "$DEB/usr/share/applications/"
for t in 48 128 256 512; do
  d="$DEB/usr/share/icons/hicolor/${t}x$t/apps"
  mkdir -p "$d"; cp "$TRAVAIL/icones/$t.png" "$d/basyam.png"
done
cat > "$DEB/DEBIAN/control" <<CONTROLE
Package: basyam
Version: $VERSION
Section: web
Priority: optional
Architecture: amd64
Depends: libc6 (>= 2.34), libstdc++6 (>= 11), libgtk-3-0t64 | libgtk-3-0, libwebkit2gtk-4.1-0, xdg-utils
Recommends: gstreamer1.0-plugins-good, gstreamer1.0-libav
Provides: www-browser
Installed-Size: $(du -sk "$DEB/opt" | cut -f1)
Maintainer: ELITE IT
Description: Navigateur souverain du Burkina Faso
 Arrête les imitations des sites officiels avant leur chargement.
CONTROLE
chmod -R u=rwX,go=rX "$DEB"
dpkg-deb --root-owner-group -Zxz -b "$DEB" "$SORTIE/Basyam-v$VERSION-linux-amd64.deb"

# --- Archive sans droits administrateur
ARCHIVE="$TRAVAIL/archive/Basyam"
mkdir -p "$TRAVAIL/archive"
cp -r "$APP" "$ARCHIVE"
cp -r "$TRAVAIL/icones" "$ARCHIVE/icones"
cp "$LINUX/bf.eliteit.basyam.desktop" "$LINUX/installer.sh" "$ARCHIVE/"
echo "$VERSION" > "$ARCHIVE/VERSION"
chmod -R u=rwX,go=rX "$ARCHIVE"
chmod 755 "$ARCHIVE/installer.sh"
tar cJf "$SORTIE/Basyam-v$VERSION-linux-x64.tar.xz" --owner=0 --group=0 -C "$TRAVAIL/archive" Basyam

ls -l "$SORTIE"
