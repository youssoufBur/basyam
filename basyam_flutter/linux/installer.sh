#!/usr/bin/env bash
# Installe ou met à jour Basyam pour l'utilisateur courant, sans mot de passe
# administrateur. L'ancienne version est mise de côté, vos données sont gardées.
set -euo pipefail

ICI="$(cd "$(dirname "$0")" && pwd)"
DONNEES="${XDG_DATA_HOME:-$HOME/.local/share}"
CIBLE="$DONNEES/Basyam"
MENU="$DONNEES/applications"

[ "$(id -u)" -ne 0 ] || { echo "Lancez ce script sans sudo."; exit 1; }
[ "$ICI" != "$CIBLE" ] || { echo "Lancez ce script depuis le dossier décompressé, pas depuis l'installation."; exit 1; }
if pgrep -u "$(id -u)" -x basyam >/dev/null; then
  echo "Basyam est ouvert : fermez toutes ses fenêtres, puis relancez ce script."; exit 1
fi
if ldd "$ICI/basyam" "$ICI"/lib/*.so 2>/dev/null | grep -q "not found"; then
  echo "Des bibliothèques manquent. Installez-les puis recommencez :"
  echo "  sudo apt install libwebkit2gtk-4.1-0 libgtk-3-0t64"; exit 1
fi

if [ -e "$CIBLE" ]; then
  SAUVEGARDE="$DONNEES/Basyam.ancienne-$(date +%Y%m%d-%H%M%S)"
  mv "$CIBLE" "$SAUVEGARDE"
  echo "Ancienne version gardée dans : $SAUVEGARDE"
fi
mkdir -p "$CIBLE" "$MENU"
cp -r "$ICI/basyam" "$ICI/data" "$ICI/lib" "$CIBLE/"
chmod +x "$CIBLE/basyam"

for t in 48 128 256 512; do
  d="$DONNEES/icons/hicolor/${t}x$t/apps"; mkdir -p "$d"; cp "$ICI/icones/$t.png" "$d/basyam.png"
done

# Un seul raccourci : les anciens rejoignent la sauvegarde.
for f in "$MENU"/*.desktop; do
  [ -f "$f" ] && [ "$f" != "$MENU/bf.eliteit.basyam.desktop" ] || continue
  if grep -q "^Exec=.*/Basyam/basyam" "$f"; then
    mv "$f" "${SAUVEGARDE:-$CIBLE}/$(basename "$f").ancien"
  fi
done
sed "s|^Exec=basyam|Exec=\"$CIBLE/basyam\"|" "$ICI/bf.eliteit.basyam.desktop" > "$MENU/bf.eliteit.basyam.desktop"
command -v update-desktop-database >/dev/null && update-desktop-database "$MENU" 2>/dev/null || true
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -qtf "$DONNEES/icons/hicolor" 2>/dev/null || true

echo "Basyam $(cat "$ICI/VERSION") est installé. Ouvrez-le depuis le menu des applications."
echo "Navigateur par défaut : xdg-settings set default-web-browser bf.eliteit.basyam.desktop"
