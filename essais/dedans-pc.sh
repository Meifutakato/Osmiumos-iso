# Dans le PC installé (root)
E=/run/essai; ok() { if eval "$2"; then echo "✓ $1"; else echo "✗ $1"; fi; }
attendre() { local i; for i in $(seq "$1"); do eval "$2" && return 0; sleep 1; done; return 1; }
fini() { echo FINI; sync; umount -l $E; sync; systemctl poweroff; exit; }
sed -i '/^\[essai-local\]/,/^Server/d' /etc/pacman.conf
H=/home/lea; RUN=/run/user/1000
attendre 90 '[[ $(systemctl is-active sddm) == active ]] && pgrep -f sddm-greeter >/dev/null'; sleep 8
ok "démarre du disque, sur l'écran de connexion" '[[ $(findmnt -no FSTYPE /) == btrfs && $(cat /etc/hostname) == pc-de-lea ]] && pgrep -f sddm-greeter >/dev/null'
ok "compte créé, mot de passe haché ; root fermé" '[[ $(awk -F: "\$1==\"lea\"{print substr(\$2,1,1)}" /etc/shadow) == "\$" && $(passwd -S root | cut -d" " -f2) == L ]]'
ok "rien ne reste de la session d'essai" '! id osmium >/dev/null 2>&1 && [[ ! -e /etc/sudoers.d/10-osmium-live && ! -e /etc/sddm.conf.d/20-osmium-essai.conf && ! -e /usr/local/bin/osmium-live-utilisateur && ! -d /home/osmium ]]'
ok "pare-feu actif" 'nft list table inet osmium 2>/dev/null | grep -q "policy drop" || { systemctl --no-pager status nftables | head -12; ls -l /etc/systemd/system/*.wants/nftables* /etc/nftables.conf; head -4 /etc/nftables.conf; nft -c -f /etc/nftables.conf; false; }'
ok "aucun serveur ouvert (SSH…)" '[[ -z "$(ss -Hltn | awk "{print \$4}" | grep -vE "^(127\.|\[::1\])" | grep -v ":1770$")" ]] || { ss -Hltnp; false; }'
ok "réseau et mises à jour en marche" 'attendre 30 "[[ \$(systemctl is-active NetworkManager osmium-maj | sort -u) == active ]]"'
ok "un seul gestionnaire de réseau" '! systemctl is-enabled -q systemd-networkd 2>/dev/null'
ok "aucun service en échec" '[[ -z "$(systemctl --failed --plain --no-legend)" ]] || { systemctl --failed --plain --no-legend; false; }'
attendre 40 'curl -sfI --max-time 5 https://archlinux.org >/dev/null'
ok "listes de paquets relues, signature d'OsmiumOS vérifiée" 'pacman -Sy > /tmp/sy.txt 2>&1 && grep -q "^\[osmiumos\]" /etc/pacman.conf && pacman -Slq osmiumos | grep -qx osmiumos || { tail -5 /tmp/sy.txt; false; }'
ok "installer un paquet signé marche" 'pacman -Sw --noconfirm osmiumos-keyring > /tmp/sw.txt 2>&1 || { tail -5 /tmp/sw.txt; false; }'
ok "aucune dépendance manquante" '[[ -z "$(LC_ALL=C pacman -Dk 2>&1 | grep -v "^No database errors")" ]] || { pacman -Dk 2>&1 | head; false; }'
ok "point de restauration de départ" 'snapper --no-dbus list | grep -q "Installation"'
# Ouvrir la session comme après avoir tapé le mot de passe
printf '[Autologin]\nUser=lea\nSession=osmiumos\n' > /etc/sddm.conf.d/99-essai.conf; systemctl restart sddm
attendre 120 'pgrep -u lea -x quickshell >/dev/null'; sleep 25
V=$(ls $RUN/hypr/*/hyprland.lock 2>/dev/null | tail -1); SIG=$(basename "$(dirname "$V")"); W=$(sed -n 2p "$V" 2>/dev/null)
U() { runuser -u lea -- env HOME=$H XDG_RUNTIME_DIR=$RUN DBUS_SESSION_BUS_ADDRESS=unix:path=$RUN/bus WAYLAND_DISPLAY=$W HYPRLAND_INSTANCE_SIGNATURE=$SIG "$@"; }
ok "bureau de Léa ouvert (Hyprland, barre, fond)" 'pgrep -u lea -x Hyprland >/dev/null && pgrep -u lea -x quickshell >/dev/null && pgrep -u lea -x swaybg >/dev/null || { journalctl -b --no-pager _UID=1000 | tail -30; false; }'
ok "configuration du bureau sans erreur" '[[ -z "$(U hyprctl configerrors | tr -d "[:space:]")" ]]'
ok "gardien des téléchargements en marche" '[[ $(U systemctl --user is-active osmium-gardien) == active ]]'
U grim -t jpeg -q 75 /tmp/p.jpg && cp /tmp/p.jpg $E/1-bureau.jpg
echo "   place prise : $(df -h --output=used / | tail -1 | xargs), mémoire : $(free -m | awk '/^Mem/{print $3" Mo"}')"
fini
