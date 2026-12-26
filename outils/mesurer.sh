#!/usr/bin/env bash
# Poids compressé (comme dans l'image) de familles de fichiers. Conteneur Arch Linux, en root.
set -uo pipefail
ICI="$(cd "$(dirname "$0")/.." && pwd)"
pacman -Syu --noconfirm --needed archiso squashfs-tools >/dev/null 2>&1
C=/tmp/m.conf; cp /usr/share/archiso/configs/releng/pacman.conf $C; sed -i '/^#\[multilib\]/,/^#Include/s/^#//' $C
printf '\n[osmiumos]\nSigLevel = Never\nServer = https://github.com/Meifutakato/osmium-depot/releases/download/paquets\n[osmium]\nSigLevel = Never\nServer = https://github.com/Meifutakato/osmium-browser/releases/download/depot\n' >> $C
R=/tmp/r; mkdir -p $R/db /tmp/pk /tmp/x; pacman --config $C -r $R -b $R/db -Sy >/dev/null
{ cat /usr/share/archiso/configs/releng/packages.x86_64 "$ICI/paquets.txt"; } | grep -hv '^\s*\(#\|$\)' | grep -vxE 'iwd|archinstall|cloud-init|hyperv|grml-zsh-config|zsh|irssi|lynx|lftp|vim|clonezilla|nmap|sequoia-sq|openpgp-card-tools|man-pages|man-db|bind|mc|wvdial' | sort -u > /tmp/l
pacman --config $C -r $R -b $R/db --cachedir /tmp/pk -Sw --noconfirm - < /tmp/l >/dev/null 2>&1; ls /tmp/pk/*.zst | wc -l
for f in /tmp/pk/*.pkg.tar.zst; do bsdtar -xf "$f" -C /tmp/x --no-same-owner 'usr/share/doc' 'usr/share/man' 'usr/share/info' 'usr/share/gtk-doc' 'usr/share/locale' 'usr/share/help' 'usr/lib/firmware' 'usr/include' 'usr/share/qt6/translations' 2>/dev/null; bsdtar -xf "$f" -C /tmp/x 'usr/lib/*.a' 2>/dev/null; done
Q() { mksquashfs "$@" /tmp/q.sfs -comp xz -Xbcj x86 -b 1M -Xdict-size 1M -noappend -quiet -no-progress >/dev/null 2>&1; echo $(( $(stat -c %s /tmp/q.sfs) / 1000000 )); }
cd /tmp/x/usr
for d in share/doc share/man share/info share/gtk-doc share/help include; do [[ -d $d ]] && echo "$(Q $d) Mo  $d"; done
mkdir /tmp/langues; for l in share/locale/*; do case $(basename $l) in fr*|en*) ;; *) mv $l /tmp/langues/;; esac; done; echo "$(Q /tmp/langues) Mo  langues autres que fr et en"
echo "$(find lib -maxdepth 1 -name '*.a' | xargs -r bash -c 'du -cm "$@" | tail -1' _)  bibliothèques .a (non compressé)"
cd lib/firmware; echo "== micrologiciels"; for d in $(ls); do [[ -d $d && ! -L $d ]] && echo "$(Q $d) Mo  $d"; done | sort -rn | awk 'NR<=25'
echo "== mrvl"; for d in mrvl/*; do echo "$(Q $d) Mo  $d"; done | sort -rn | awk 'NR<=8'
echo "== nvidia"; for d in nvidia/*; do echo "$(Q $d) Mo  $d"; done | sort -rn | awk 'NR<=8'
echo "== intel"; for d in intel/*; do echo "$(Q $d) Mo  $d"; done | sort -rn | awk 'NR<=8'
for f in /tmp/pk/linux-firmware*.zst; do bsdtar -tf $f | grep -oE '^usr/lib/firmware/[^/]+' | sort -u | awk -F/ -v n=$(basename $f) '{printf "%s ",$4} END{print " <- " n}' ; done | cut -c1-400
