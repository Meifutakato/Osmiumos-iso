# Dans le PC installé (root)
E=/run/essai; ok() { if eval "$2"; then echo "✓ $1"; else echo "✗ $1"; fi; }
attendre() { local i; for i in $(seq "$1"); do eval "$2" && return 0; sleep 1; done; return 1; }
fini() { echo FINI; sync; umount -l $E; sync; systemctl poweroff; exit; }
echo OSMIUM-DEMARRE > /dev/ttyS0 2>/dev/null; CAS=$(cat $E/cas)
sed -i '/^\[essai-local\]/,/^Server/d' /etc/pacman.conf
H=/home/lea; RUN=/run/user/1000
attendre 90 '[[ $(systemctl is-active sddm) == active ]] && pgrep -f sddm-greeter >/dev/null'; sleep 8
ok "démarre du disque, sur l'écran de connexion" '[[ $(findmnt -no FSTYPE /) == btrfs && $(cat /etc/hostname) == pc-de-lea ]] && pgrep -f sddm-greeter >/dev/null'
case $CAS in
cle)
  ok "système sur la clé USB, pas sur le PC" '[[ $(lsblk -no TRAN "/dev/$(lsblk -no PKNAME "$(findmnt -no SOURCE / | cut -d[ -f1)" | head -1)" | head -1) == usb ]]'
  ok "disque du PC protégé en écriture" '[[ $(blockdev --getro /dev/vda) == 1 && $(blockdev --getro /dev/vda3) == 1 ]]'
  ok "rien d'ajouté dans la mémoire de démarrage du PC" '! efibootmgr | grep -qi "OsmiumOS"'
  ;;
chiffre)
  ok "système sur une partition chiffrée (LUKS2)" '[[ $(findmnt -no SOURCE / | cut -d[ -f1) == /dev/mapper/osmium && $(blkid -o value -s TYPE /dev/vda3) == crypto_LUKS ]] && cryptsetup luksDump /dev/vda3 | grep -q "^Version:.*2"'
  ;;
virtualbox)
  ok "clavier choisi partout : console, connexion, bureau" 'grep -qx XKBLAYOUT=us /etc/vconsole.conf && grep -q "\"us\"" /etc/X11/xorg.conf.d/00-keyboard.conf && grep -q "kb_layout = \"us\"" /home/lea/.config/hypr/machine/15-clavier.lua || { cat /etc/vconsole.conf /etc/X11/xorg.conf.d/00-keyboard.conf /home/lea/.config/hypr/machine/15-clavier.lua; false; }'
  ok "VirtualBox reconnu pendant l'installation, affichage réglé pour lui" '[[ $(systemd-detect-virt) == oracle ]] && grep -q "vm=oui" /home/lea/.config/hypr/machine/10-machine.lua || { systemd-detect-virt; head -5 /home/lea/.config/hypr/machine/10-machine.lua; false; }'
  ;;
windows)
  ok "démarre par sa propre entrée, Windows toujours au menu" 'efibootmgr | grep -q "OsmiumOS" && grep -q "menuentry \"Windows\"" /boot/grub/grub.cfg && [[ -f /efi/EFI/Microsoft/Boot/bootmgfw.efi && -f /efi/EFI/OsmiumOS/grubx64.efi ]]'
  ok "fichiers de Windows récupérés, sans les données cachées" '[[ "$(cat "/home/lea/Documents/lettre à mamie.txt")" == "Lettre de Lea" && -s /home/lea/Images/vacances.jpg && $(stat -c %U /home/lea/Images/vacances.jpg) == lea && -z "$(find /home/lea -name cache.bin)" ]] || { ls -lR /home/lea/Documents /home/lea/Images | head; false; }'
  ok "Windows lisible, mais pas modifiable" 'udisksctl mount -b /dev/vda3 --no-user-interaction >/tmp/ud 2>&1; P=$(findmnt -no TARGET /dev/vda3); [[ -n "$P" && -e "$P/Users/Lea" ]] && ! touch "$P/essai" 2>/dev/null; r=$?; [[ $r == 0 ]] || { cat /tmp/ud; findmnt /dev/vda3; }; umount "$P" 2>/dev/null; [[ $r == 0 ]]'
  ;;
esac
ok "compte créé, mot de passe haché ; root fermé" '[[ $(awk -F: "\$1==\"lea\"{print substr(\$2,1,1)}" /etc/shadow) == "\$" && $(passwd -S root | cut -d" " -f2) == L ]]'
ok "rien ne reste de la session d'essai" '! id osmium >/dev/null 2>&1 && [[ ! -e /etc/sudoers.d/10-osmium-live && ! -e /etc/sddm.conf.d/20-osmium-essai.conf && ! -e /usr/local/bin/osmium-live-utilisateur && ! -d /home/osmium ]]'
# Les icônes du bureau sont des lettres de cette police : sans elle, des rectangles vides partout
ok "polices vues par le système (icônes, textes, émojis)" '[[ "$(fc-match -f "%{family}" "JetBrainsMono Nerd Font")" == *JetBrainsMono* && "$(fc-match -f "%{family}" Inter)" == Inter* && "$(fc-match -f "%{family}" "Noto Sans")" == "Noto Sans"* && "$(fc-match -f "%{family}" "Noto Color Emoji")" == *Emoji* && -n "$(fc-list ":charset=f013" family)" ]] || { echo "   $(fc-list | wc -l) polices vues"; false; }'
ok "pare-feu actif" 'nft list table inet osmium 2>/dev/null | grep -q "policy drop" || { systemctl --no-pager status nftables | head -12; ls -l /etc/systemd/system/*.wants/nftables* /etc/nftables.conf; head -4 /etc/nftables.conf; nft -c -f /etc/nftables.conf; false; }'
ok "aucun serveur ouvert (SSH…)" '[[ -z "$(ss -Hltn | awk "{print \$4}" | grep -vE "^(127\.|\[::1\])" | grep -v ":1770$")" ]] || { ss -Hltnp; false; }'
ok "réseau et mises à jour en marche" 'attendre 30 "[[ \$(systemctl is-active NetworkManager osmium-maj | sort -u) == active ]]"'
ok "un seul gestionnaire de réseau" '! systemctl is-enabled -q systemd-networkd 2>/dev/null'
# vboxservice cherche une vraie VirtualBox ; dans cet essai, le PC ne fait que se présenter comme elle
ok "aucun service en échec" '[[ -z "$(systemctl --failed --plain --no-legend | grep -v "^vboxservice")" ]] || { systemctl --failed --plain --no-legend | grep -v "^vboxservice"; false; }'
attendre 40 'curl -sfI --max-time 5 https://archlinux.org >/dev/null'
ok "listes de paquets relues, signature d'OsmiumOS vérifiée" 'pacman -Sy > /tmp/sy.txt 2>&1 && grep -q "^\[osmiumos\]" /etc/pacman.conf && pacman -Slq osmiumos | grep -qx osmiumos || { tail -5 /tmp/sy.txt; false; }'
ok "installer un paquet signé marche" 'pacman -Sw --noconfirm osmiumos-keyring > /tmp/sw.txt 2>&1 || { tail -5 /tmp/sw.txt; false; }'
# Un dépôt sans réglage propre suit la règle générale
regle() { local r; r=$(pacman-conf --repo="$1" SigLevel); echo ${r:-$(pacman-conf SigLevel)}; }
ok "tous les dépôts exigent une signature" '[[ -z "$(for d in $(pacman-conf --repo-list); do r=" $(regle "$d") "; [[ "$r" == *" PackageRequired "* && "$r" != *" PackageTrustAll "* ]] || echo "$d"; done)" ]] || { for d in $(pacman-conf --repo-list); do echo "$d : $(regle "$d")"; done; false; }'
ok "aucun paquet installé sans signature" '[[ -z "$(LC_ALL=C pacman -Qi | awk -F": " "/^Name/{n=\$2} /^Validated By/ && \$2 !~ /Signature/{print n}")" ]] || { LC_ALL=C pacman -Qi | awk -F": " "/^Name/{n=\$2} /^Validated By/ && \$2 !~ /Signature/{print n, \$2}" | head; false; }'
ok "tout vient des dépôts, rien d'étranger" '[[ -z "$(pacman -Qmq)" ]] || { pacman -Qm; false; }'
ok "aucune dépendance manquante" '[[ -z "$(LC_ALL=C pacman -Dk 2>&1 | grep -v "^No database errors")" ]] || { pacman -Dk 2>&1 | head; false; }'
ok "point de restauration de départ" 'snapper --no-dbus list | grep -q "Installation"'
# Vraies touches d'un clavier AZERTY, tapées par la machine virtuelle (essai.sh, taper_connexion)
echo OSMIUM-CONNEXION > /dev/ttyS0; attendre 100 'pgrep -u lea -x Hyprland >/dev/null'
ok "connexion en tapant le mot de passe (clavier $(sed -n s/^XKBLAYOUT=//p /etc/vconsole.conf))" 'pgrep -u lea -x Hyprland >/dev/null || { grep -h XkbLayout /etc/X11/xorg.conf.d/* 2>/dev/null; journalctl -b --no-pager -u sddm | tail -8; false; }'
# Sinon, l'ouvrir quand même pour la suite
pgrep -u lea -x Hyprland >/dev/null || { printf '[Autologin]\nUser=lea\nSession=osmiumos\n' > /etc/sddm.conf.d/99-essai.conf; systemctl restart sddm; }
attendre 120 'pgrep -u lea -x quickshell >/dev/null'; sleep 25
V=$(ls $RUN/hypr/*/hyprland.lock 2>/dev/null | tail -1); SIG=$(basename "$(dirname "$V")"); W=$(sed -n 2p "$V" 2>/dev/null)
U() { runuser -u lea -- env HOME=$H XDG_RUNTIME_DIR=$RUN DBUS_SESSION_BUS_ADDRESS=unix:path=$RUN/bus WAYLAND_DISPLAY=$W HYPRLAND_INSTANCE_SIGNATURE=$SIG "$@"; }
ok "bureau de Léa ouvert (Hyprland, barre, fond)" 'pgrep -u lea -x Hyprland >/dev/null && pgrep -u lea -x quickshell >/dev/null && pgrep -u lea -x swaybg >/dev/null || { journalctl -b --no-pager _UID=1000 | tail -30; false; }'
ok "configuration du bureau sans erreur" '[[ -z "$(U hyprctl configerrors | tr -d "[:space:]")" ]]'
ok "gardien des téléchargements en marche" '[[ $(U systemctl --user is-active osmium-gardien) == active ]]'
U grim -t jpeg -q 75 /tmp/p.jpg && cp /tmp/p.jpg $E/1-bureau.jpg
U xdg-open https://archlinux.org >/dev/null 2>&1 & attendre 60 'U hyprctl clients | grep -qi "class: *\(org.mozilla.\)\?firefox"'; sleep 12
ok "un lien s'ouvre dans Firefox" 'U hyprctl clients | grep -qi "class:.*firefox" || { U hyprctl clients | grep class; U xdg-settings get default-web-browser; false; }'
U grim -t jpeg -q 75 /tmp/p.jpg && cp /tmp/p.jpg $E/2-navigateur.jpg
echo "   place prise : $(df -h --output=used / | tail -1 | xargs), mémoire : $(free -m | awk '/^Mem/{print $3" Mo"}')"
fini
