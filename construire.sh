#!/usr/bin/env bash
# ============================================================
#  OsmiumOS — fabrique l'image ISO (session d'essai + installation)
#
#  Tout vient de paquets déjà faits : Arch Linux et les paquets signés d'OsmiumOS
#  (https://github.com/Meifutakato/osmium-depot). Rien n'est compilé, aucun code privé, aucun secret.
#
#  Dans un Arch Linux (ou son conteneur), en root, ~15 Go libres :
#      bash construire.sh                  canal stable
#      CANAL=essai bash construire.sh      les nouveautés en avance
#  Essais automatiques seulement :
#      PAQUETS_LOCAUX=dossier    paquets pas encore publiés, utilisés à la place de ceux du canal
#      COMPRESSION=rapide        image plus grosse, faite plus vite
# ============================================================
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Lance ce script en root."; exit 1; }
ICI="$(cd "$(dirname "$0")" && pwd)"
TRAVAIL="${TRAVAIL:-/tmp/osmium-iso}"
SORTIE="${SORTIE:-$ICI/sortie}"
EMPREINTE=AE312E54108CB19ED50129D927D864FC5AEE4A01      # clé qui signe les paquets d'OsmiumOS
case "${CANAL:-stable}" in stable) release=paquets ;; essai) release=essai ;; *) echo "CANAL : stable ou essai"; exit 1 ;; esac
SERVEUR=https://github.com/Meifutakato/osmium-depot/releases/download/$release
log() { echo -e "\n\e[1;35m[OsmiumOS]\e[0m $*"; }

# ------------------------------------------------------------
log "1/5 Outils de fabrication, clé des paquets"
{ pacman-key --init && pacman-key --populate archlinux; } >/dev/null 2>&1
pacman -Syu --noconfirm --needed archiso curl >/dev/null
curl -fsSL -o /tmp/osmiumos.asc "$SERVEUR/osmiumos.asc"
lue=$(gpg --show-keys --with-colons /tmp/osmiumos.asc 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')
[[ "$lue" == "$EMPREINTE" ]] || { echo "✗ La clé téléchargée n'est pas celle d'OsmiumOS : arrêt."; exit 1; }
pacman-key --add /tmp/osmiumos.asc >/dev/null 2>&1; pacman-key --lsign-key "$EMPREINTE" >/dev/null 2>&1

# ------------------------------------------------------------
log "2/5 Profil : « releng » d'Arch + OsmiumOS"
rm -rf "$TRAVAIL"; mkdir -p "$TRAVAIL" "$SORTIE"
P="$TRAVAIL/profil"; S="$P/airootfs/etc/systemd/system"
cp -r /usr/share/archiso/configs/releng "$P"
# Réseau : NetworkManager à la place d'iwd / systemd-networkd
rm -rf "$P/airootfs/etc/systemd/network" "$S/systemd-networkd-wait-online.service.d"
rm -f "$S"/multi-user.target.wants/{iwd,systemd-networkd}.service "$S"/sockets.target.wants/systemd-networkd*.socket \
      "$S"/network-online.target.wants/systemd-networkd-wait-online.service "$S"/dbus-org.freedesktop.network1.service
# Rien qui écoute le réseau : pas de serveur SSH, pas de configuration à distance (cloud-init)
rm -rf "$S"/cloud-init.target.wants "$S"/sshd.service.d "$P/airootfs/etc/ssh"
rm -f "$S"/multi-user.target.wants/{sshd,cloud-init*,hv_*}.service "$S"/sockets.target.wants/sshd*.socket
# Pas de connexion automatique de root ni du guide d'installation d'Arch
rm -rf "$S/getty@tty1.service.d"
rm -f "$P/airootfs/root/.automated_script.sh" "$P/airootfs/root/.zlogin" "$P/airootfs/usr/local/bin/Installation_guide"
sed -i 's|/usr/bin/zsh|/bin/bash|' "$P/airootfs/etc/passwd"
# Ce qui est propre à OsmiumOS (remplace les fichiers de même nom)
cp -rT "$ICI/profil" "$P"
install -Dm644 -t "$P/airootfs/usr/local/share/applications" "$ICI"/applications/*.desktop
# Dépôts, dans l'image comme dans le système installé (l'installateur les garde)
sed -i '/^#\[multilib\]/,/^#Include/s/^#//' "$P/pacman.conf"
cat >> "$P/pacman.conf" <<FIN

# OsmiumOS — paquets signés (phase7zb_paquets.sh)
[osmiumos]
SigLevel = Required
Server = $SERVEUR
# OsmiumOS — fin des paquets signés
FIN
install -Dm644 "$P/pacman.conf" "$P/airootfs/etc/pacman.conf"
# Laissés hors de l'image (200 Mo) : manuels, langues autres que le français et l'anglais, micrologiciels de
# commutateurs réseau d'entreprise. Seulement pour la fabrication : une mise à jour les remet, si un paquet les amène.
sed -i '/^\[options\]/a NoExtract = usr/share/doc/* usr/share/man/* usr/share/info/* usr/lib/firmware/mrvl/prestera/* usr/lib/firmware/dpaa2/*\nNoExtract = usr/share/locale/* !usr/share/locale/fr* !usr/share/locale/en* !usr/share/locale/locale.alias' "$P/pacman.conf"
if [[ -n "${PAQUETS_LOCAUX:-}" ]]; then     # essais : seulement pour la fabrication, jamais dans l'image
  mkdir -p "$TRAVAIL/locaux"; cp "$PAQUETS_LOCAUX"/*.pkg.tar.zst "$TRAVAIL/locaux/"
  repo-add -q "$TRAVAIL/locaux/essai-local.db.tar.gz" "$TRAVAIL"/locaux/*.pkg.tar.zst
  sed -i "s|^\[core\]|[essai-local]\nSigLevel = Optional TrustAll\nServer = file://$TRAVAIL/locaux\n\n[core]|" "$P/pacman.conf"
  echo "   paquets d'essai : $(ls "$TRAVAIL/locaux" | grep -c 'pkg.tar.zst$')"
fi
# Menus de démarrage : « OsmiumOS » au lieu de « Arch Linux »
for d in efiboot syslinux grub; do [[ ! -d "$P/$d" ]] || find "$P/$d" -type f \( -name '*.conf' -o -name '*.cfg' \) \
  -exec sed -i 's/Arch Linux install medium/OsmiumOS (essai et installation)/g; s/Arch Linux/OsmiumOS/g' {} +; done

# Démarreur de la clé : sans démarrage par le réseau, ni pilotes graphiques et leurs micrologiciels (plus de
# 100 Mo). L'écran marche avec celui du BIOS, puis le vrai pilote arrive de l'image elle-même. Il est en double
# dans l'ISO (une copie pour l'UEFI) : ce qu'on y gagne compte deux fois.
D="$P/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
sed -i -E '/^HOOKS=/{s/ kms\b//; s/ archiso_pxe_[a-z]+//g}' "$D"
grep -q '^HOOKS=.*\barchiso\b' "$D" && ! grep -qE '^HOOKS=.*(\bkms\b|pxe)' "$D" || { echo "✗ démarreur d'Arch changé : à revoir"; grep HOOKS "$D"; exit 1; }
echo "   démarreur : $(grep '^HOOKS=' "$D")"

# ------------------------------------------------------------
log "3/5 Paquets"
LISTE="$P/packages.x86_64"
sed -i -E '/^(iwd|archinstall|cloud-init|hyperv|grml-zsh-config|zsh|irssi|lynx|lftp)$/d' "$LISTE"
# Outils de dépannage en ligne de commande dont OsmiumOS ne se sert pas (restent dans les dépôts d'Arch)
sed -i -E '/^(vim|clonezilla|nmap|sequoia-sq|openpgp-card-tools|man-pages|man-db|bind|mc|wvdial)$/d' "$LISTE"
mapfile -t VOULUS < <(grep -hv '^\s*\(#\|$\)' "$ICI/paquets.txt" | sort -u)
printf '%s\n' "${VOULUS[@]}" >> "$LISTE"; sort -u -o "$LISTE" "$LISTE"
# Pour l'installateur (méthode « Télécharger »)
install -d "$P/airootfs/usr/local/share/osmium-installateur"
printf '%s\n' "${VOULUS[@]}" > "$P/airootfs/usr/local/share/osmium-installateur/paquets.txt"
echo "   $(wc -l < "$LISTE") paquets demandés, plus leurs dépendances"

# ------------------------------------------------------------
log "4/5 Image ISO (mkarchiso)"
mkarchiso -v -w "$TRAVAIL/w" -o "$SORTIE" "$P" > "$TRAVAIL/mkarchiso.txt" 2>&1 || { grep -iE 'error|erreur|not found|conflict' "$TRAVAIL/mkarchiso.txt" | head -20; tail -n 30 "$TRAVAIL/mkarchiso.txt"; exit 1; }

# ------------------------------------------------------------
log "5/5 Vérifications"
trap 'echo "   ✗ arrêt à la ligne $LINENO"' ERR
R="$TRAVAIL/w/x86_64/airootfs"; mal=0
non() { echo "   ✗ $*"; mal=1; }
# Aucun code source d'OsmiumOS, aucun dépôt, aucun essai oublié
# (les paquets d'Arch ont le droit d'en contenir : on regarde à qui est chaque fichier)
PQ() { LC_ALL=C pacman -r "$R" -b "$R/var/lib/pacman" "$@"; }
fuite=""
while read -r f; do
  p=$(PQ -Qoq "$f" 2>/dev/null || true); [[ -n "$p" && "$p" != osmium* ]] || fuite+=" ${f#"$R"}"
done < <(find "$R" -xdev \( -name '*.rs' -o -name '.git' -o -name Cargo.toml \) 2>/dev/null)
[[ -z "$fuite" ]] || non "code source dans l'image : ${fuite:0:600}"
[[ ! -e "$R/var/lib/osmium-maj/osmiumos" ]] || non "copie du dépôt privé dans l'image"
! grep -q 'essai-local' "$R/etc/pacman.conf" || non "dépôt d'essai dans l'image"
# Aucun dépôt sans signature obligatoire, dans la clé comme dans le PC installé ; rien des projets personnels
! grep -qE '^[[:space:]]*SigLevel.*(Never|TrustAll|Optional TrustAll)' "$R/etc/pacman.conf" || non "dépôt sans signature obligatoire"
! PQ -Qq | grep -qE '^osmium-(browser|finance)' || non "projet personnel dans l'image"
[[ -e "$R/usr/share/applications/firefox.desktop" ]] || non "pas de navigateur"
# Chaque paquet d'OsmiumOS est signé par notre clé
manque=""
for o in $(PQ -Qq | grep '^osmium'); do
  [[ -n "${PAQUETS_LOCAUX:-}" ]] && ls "$TRAVAIL/locaux/$o"-[0-9]* >/dev/null 2>&1 && continue
  [[ "$(PQ -Qi "$o")" == *"Validated By"*"Signature"* ]] || manque+=" $o"
done
[[ -z "$manque" ]] || non "paquets sans signature :$manque"
[[ -e "$R/usr/share/locale/fr/LC_MESSAGES/pacman.mo" && ! -e "$R/usr/share/locale/de/LC_MESSAGES/pacman.mo" && ! -e "$R/usr/lib/firmware/mrvl/prestera" ]] || non "le tri des langues et des micrologiciels n'a pas marché"
! grep -q '^NoExtract' "$R/etc/pacman.conf" || non "tri de fabrication resté dans le système"
[[ $mal -eq 0 ]] || exit 1
echo "   ✓ que des paquets, tous signés ; aucun code source"
PQ -Q > "$SORTIE/versions.txt"
echo "   système : $(du -shx "$R" | cut -f1), $(wc -l < "$SORTIE/versions.txt") paquets, dont $(grep -c '^osmium' "$SORTIE/versions.txt") d'OsmiumOS"
[[ "$(chroot "$R" fc-match -f '%{family}' sans-serif:lang=fr 2>/dev/null)" != *WenQuanYi* ]] || { echo "   ✗ la police asiatique a pris la place de celle du bureau"; exit 1; }
rm -rf "$TRAVAIL/w"
( cd "$SORTIE" && sha256sum ./*.iso > SHA256SUMS && ls -lh ./*.iso )
# Une image publiée sur GitHub tient en un seul fichier si elle fait moins de 2 Gio
ISO=$(ls "$SORTIE"/*.iso); T=$(stat -c %s "$ISO")
echo "   dans l'image, les plus gros :"; bsdtar -tvf "$ISO" | sort -k5 -rn | awk 'NR<=6{printf "   %7.0f Mo  %s\n",$5/1e6,$9}'
if [[ $T -lt 2147483648 ]]; then echo "   ✓ un seul fichier : $((T/1000000)) Mo, marge $(((2147483648-T)/1000000)) Mo"; else echo "   ! trop grosse de $(((T-2147483648)/1000000)) Mo pour un seul fichier"; fi
