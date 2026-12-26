#!/usr/bin/env bash
# Ce que chaque paquet demandé coûte dans l'image (taille compressée, dépendances qu'il est seul à amener comprises).
# Dans un Arch Linux (conteneur), en root : bash outils/mesurer.sh
set -euo pipefail
ICI="$(cd "$(dirname "$0")/.." && pwd)"
pacman -Syu --noconfirm --needed archiso >/dev/null 2>&1
C=/tmp/mesure.conf; cp /usr/share/archiso/configs/releng/pacman.conf $C; sed -i '/^#\[multilib\]/,/^#Include/s/^#//' $C
printf '\n[osmiumos]\nSigLevel = Never\nServer = https://github.com/Meifutakato/osmium-depot/releases/download/paquets\n[osmium]\nSigLevel = Never\nServer = https://github.com/Meifutakato/osmium-browser/releases/download/depot\n' >> $C
R=/tmp/racine; mkdir -p $R/db; pacman --config $C -r $R -b $R/db -Sy >/dev/null
{ sed -E '/^(iwd|archinstall|cloud-init|hyperv|grml-zsh-config|zsh|irssi|lynx|lftp)$/d' /usr/share/archiso/configs/releng/packages.x86_64; cat "$ICI/paquets.txt"; } | grep -hv '^\s*\(#\|$\)' | sort -u > /tmp/liste
tout() { pacman --config $C -r $R -b $R/db -Sp --noconfirm --print-format '%n %s' - < "$1" 2>/dev/null | sort -u; }
tout /tmp/liste > /tmp/complet; T=$(awk '{s+=$2}END{print s}' /tmp/complet)
echo "TOTAL $((T/1000000)) Mo, $(wc -l < /tmp/complet) paquets"
echo "== les plus gros"; sort -k2 -rn /tmp/complet | head -60 | awk '{printf "%7.1f Mo  %s\n",$2/1e6,$1}'
echo "== gain si on retire le paquet demandé"
while read -r p; do grep -vx -- "$p" /tmp/liste > /tmp/sans; tout /tmp/sans | awk -v t="$T" -v p="$p" '{s+=$2}END{printf "%7.1f Mo  %s\n",(t-s)/1e6,p}'; done < /tmp/liste | sort -rn | awk '$1>=1.5'
echo "== dépendances d'osmiumos"; pacman --config $C -r $R -b $R/db -Si osmiumos | grep -E "Depends|Optional" -A40 | head -60
