# Dans la session d'essai (root). Réponses : sortie.txt et images, sur le disque ESSAI
E=/run/essai; ok() { if eval "$2"; then echo "✓ $1"; else echo "✗ $1"; fi; }
attendre() { local i; for i in $(seq "$1"); do eval "$2" && return 0; sleep 1; done; return 1; }
fini() { echo FINI; sync; umount -l $E; sync; systemctl poweroff; exit; }
H=/home/osmium; RUN=/run/user/1000
attendre 240 'pgrep -u osmium -x quickshell >/dev/null'; sleep 25
V=$(ls $RUN/hypr/*/hyprland.lock 2>/dev/null | tail -1); SIG=$(basename "$(dirname "$V")"); W=$(sed -n 2p "$V" 2>/dev/null)
U() { runuser -u osmium -- env HOME=$H XDG_RUNTIME_DIR=$RUN DBUS_SESSION_BUS_ADDRESS=unix:path=$RUN/bus WAYLAND_DISPLAY=$W HYPRLAND_INSTANCE_SIGNATURE=$SIG "$@"; }
photo() { U grim -t jpeg -q 75 /tmp/p.jpg && cp /tmp/p.jpg $E/$1.jpg; }
echo "   mémoire utilisée : $(free -m | awk '/^Mem/{print $3" Mo sur "$2}')"
ok "bureau ouvert tout seul (Hyprland, barre, fond)" 'pgrep -u osmium -x Hyprland >/dev/null && pgrep -u osmium -x quickshell >/dev/null && pgrep -u osmium -x swaybg >/dev/null'
if ! pgrep -u osmium -x Hyprland >/dev/null; then journalctl -b --no-pager -u osmium-live-utilisateur -u sddm | tail -40; journalctl -b --no-pager _UID=1000 | tail -40; fi
ok "configuration du bureau sans erreur" '[[ -z "$(U hyprctl configerrors | tr -d "[:space:]")" ]]'
# Les icônes du bureau sont des lettres de cette police : sans elle, des rectangles vides partout
ok "polices vues par le système (icônes, textes, émojis)" '[[ "$(fc-match -f "%{family}" "JetBrainsMono Nerd Font")" == *JetBrainsMono* && "$(fc-match -f "%{family}" Inter)" == Inter* && "$(fc-match -f "%{family}" "Noto Sans")" == "Noto Sans"* && "$(fc-match -f "%{family}" "Noto Color Emoji")" == *Emoji* && -n "$(fc-list ":charset=f013" family)" ]] || { echo "   $(fc-list | wc -l) polices vues"; false; }'
ok "pare-feu actif" 'nft list table inet osmium 2>/dev/null | grep -q "policy drop"'
ok "aucun service n'écoute le réseau de l'extérieur (SSH…)" '[[ -z "$(ss -Hltn | awk "{print \$4}" | grep -vE "^(127\.|\[::1\])" | grep -v ":1770$")" ]] || { ss -Hltnp; false; }'
ok "un seul gestionnaire de réseau" '! systemctl is-active -q systemd-networkd && systemctl is-active -q NetworkManager || { systemctl --no-pager status systemd-networkd NetworkManager | grep -E "●|Loaded|Active|Trigg"; false; }'
# vboxservice cherche une vraie VirtualBox ; dans cet essai, le PC ne fait que se présenter comme elle
ok "aucun service en échec" '[[ -z "$(systemctl --failed --plain --no-legend | grep -v "^vboxservice")" ]] || { systemctl --failed --plain --no-legend | grep -v "^vboxservice"; false; }'
ok "paquets d'OsmiumOS présents, clé reconnue" '[[ $(pacman -Qq | grep -c ^osmium) -ge 30 ]] && attendre 60 "pacman-key --list-keys AE312E54108CB19ED50129D927D864FC5AEE4A01 >/dev/null 2>&1"'
ok "aucun code source ni dépôt privé" '[[ ! -e /var/lib/osmium-maj/osmiumos && -z "$(find /usr/share/osmium* /usr/local /etc /var/lib /home -xdev \( -name "*.rs" -o -name .git \) 2>/dev/null)" ]]'
photo 1-bureau
ok "l'installateur se présente tout seul" 'attendre 20 "U hyprctl clients | grep -q \"title: Installer OsmiumOS\""'; photo 2-installateur
PLEIN=$(U hyprctl clients | awk '/^\ttitle: Installer OsmiumOS$/{v=1} v&&/^\tfullscreen: /{print $2; exit}')
ok "en plein écran, sans le bureau autour" '[[ "$PLEIN" == 2 && $(U hyprctl layers | grep -cE "namespace: osmium-(barre|haut|bureau)") == 0 ]] || { echo "plein écran : $PLEIN"; U hyprctl layers | grep namespace; false; }'
U quickshell ipc call installateur fermer; sleep 4
ok "« Essayer d'abord » : le bureau apparaît" '[[ $(U hyprctl layers | grep -cE "namespace: osmium-(barre|haut|bureau)") -ge 3 ]] || { U hyprctl layers | grep namespace; false; }'; photo 2a-bureau
U quickshell ipc call installateur ouvrir; sleep 5
Q() { U quickshell ipc call installateur "$@" >/dev/null; }
disposition() { U hyprctl getoption input:kb_layout | awk '/str:/{print $2}'; }
echo OSMIUM-CLAVIER > /dev/ttyS0
ok "clavier reconnu en appuyant sur A puis Z (allemand)" 'attendre 40 "[[ \$(disposition) == de ]]" || { U hyprctl getoption input:kb_layout; U hyprctl activewindow | grep -E "class|title"; false; }'; photo 2b-clavier
# Puis changé à la main, comme quelqu'un qui n'est pas d'accord
CL=fr; [[ $(cat $E/cas) != virtualbox ]] || CL=us
Q regler clavier $CL; sleep 2; ok "clavier changé à la main ($CL)" '[[ $(disposition) == $CL ]] || { disposition; false; }'
Q aller 2; Q regler ou pc; Q regler disque /dev/vda; Q regler pcMode tout; sleep 3; photo 3-ou; Q regler nom Lea; Q regler identifiant lea; Q aller 4; sleep 2; photo 4-compte; Q regler confirmation EFFACER; Q aller 5; sleep 2; photo 5-verifier
ok "installateur ouvert" 'U hyprctl layers | grep -qi install || U hyprctl clients | grep -qi install || { U hyprctl layers | grep namespace; false; }'
osmium-installateur disques | head -c 400; echo
if [[ -d $E/locaux ]]; then   # méthode « web » : mêmes paquets que l'image, pas ceux déjà publiés
  cp -r $E/locaux /tmp/locaux; repo-add -q /tmp/locaux/essai-local.db.tar.gz /tmp/locaux/*.pkg.tar.zst
  sed -i 's|^\[core\]|[essai-local]\nSigLevel = Optional TrustAll\nServer = file:///tmp/locaux\n\n[core]|' /etc/pacman.conf
fi
D=/dev/vda; M=$(cat $E/methode); CAS=$(cat $E/cas); C=pc-tout; CH=false; FW=false
case $CAS in
  cle) C=cle; D=$(realpath /dev/disk/by-id/usb-*CIBLE*:0) ;;
  chiffre) CH=true ;;
  windows) C=pc-cote; FW=true ;;
esac
echo "--- installation sur $D ($C, $M, chiffré : $CH)"; osmium-installateur disques | grep -oE '"(detail|libreTexte)": *"[^"]*"' | sed 's/^/   /'
printf '{"clavier":"%s","cible":"%s","disque":"%s","methode":"%s","chiffrer":%s,"fichiersWindows":%s,"nom":"Lea","identifiant":"lea","mdp":"osmium-essai-2026","nomPc":"pc-de-lea","secours":false}' $CL $C $D "$M" $CH $FW | osmium-installateur installer; echo
T0=$SECONDS; dernier=""
while sleep 5; do
  S=$(osmium-installateur suivi); L=$(grep -oE '"(etape|pourcent|detail|message)": *("[^"]*"|[0-9.]*)' <<<"$S" | sed 's/.*: *//' | xargs); [[ "${L:0:40}" != "$dernier" ]] && { echo "   $((SECONDS-T0)) s · $L"; dernier="${L:0:40}"; }
  [[ "$S" =~ \"etat\":\ *\"(fini|echec)\" ]] && break; (( SECONDS-T0 > 2000 )) && break
done 
S=$(osmium-installateur suivi); ok "installation terminée" '[[ "$S" =~ \"etat\":\ *\"fini\" ]]'
grep -an "networkd.*déjà\|systemctl enable" /run/osmium-installateur/journal.txt; echo "   $(grep -ac "tient encore" /run/osmium-installateur/journal.txt) programme(s) oublié(s) arrêté(s) à la fin"; grep -a "tient encore" /run/osmium-installateur/journal.txt
if ! [[ "$S" =~ \"etat\":\ *\"fini\" ]]; then
  J=/run/osmium-installateur/journal.txt; echo "$S"; echo "--- journal"; grep -an "ÉCHEC\|⚠\|networkd\|tient encore" $J | tail -20; tail -n 25 $J | sed 's/^/   J /'
  M=/mnt/osmium-installation; echo "--- montages"; findmnt -R $M | sed 's/^/   /'; umount $M 2>&1 | sed 's/^/   /'
  echo "--- qui tient"; fuser -vm $M 2>&1 | head -20 | sed 's/^/   F /'; grep osmium-installation /proc/net/unix | sed 's/^/   U /'; losetup -l | sed 's/^/   L /'; swapon --show | sed 's/^/   S /'
  for p in /proc/[0-9]*; do grep -q osmium-installation $p/mountinfo 2>/dev/null && echo "   espace $(readlink $p/ns/mnt) $(cat $p/comm)"; done | sort | uniq -c | sort -rn | head -20
  for p in /proc/[0-9]*; do a=$(tr '\0' ' ' < $p/cmdline 2>/dev/null); [[ "$a" == *gpg* || "$a" == *osmium-installation* ]] && echo "   P ${p#/proc/} $a cwd=$(readlink $p/cwd) root=$(readlink $p/root)"; done
fi
fini
