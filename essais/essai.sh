#!/usr/bin/env bash
# ============================================================
#  Essai de l'image comme chez quelqu'un, dans un PC virtuel (UEFI, 4 Go) :
#    1. la clé démarre : bureau ouvert, installateur, pare-feu      (dedans-cle.sh)
#    2. installation sur le disque du PC, par le vrai moteur        (dedans-cle.sh)
#    3. le PC installé démarre : écran de connexion, bureau, mises à jour (dedans-pc.sh)
#  L'image n'est pas modifiée : le script d'essai est donné par la machine virtuelle elle-même (SMBIOS).
#  LOCAUX=dossier : paquets pas encore publiés, pour que la méthode « web » installe les mêmes que l'image
#  Usage (root, conteneur debian:trixie, /dev/kvm) : bash essais/essai.sh IMAGE.iso [copie|web] [tout|cle|chiffre|windows]
#    tout : tout le disque du PC · cle : sur une clé USB, dans un PC avec Windows, puis branchée sur ce PC
#    virtualbox : comme « tout », dans un PC qui se présente comme VirtualBox
#    chiffre : disque chiffré, mot de passe tapé au démarrage · windows : à côté de Windows (faux Windows, vraies partitions)
# ============================================================
set -uo pipefail
ISO="$(realpath "$1")"; METHODE="${2:-copie}"; CAS="${3:-tout}"; ICI="$(cd "$(dirname "$0")" && pwd)"; T=/tmp/essai-iso; mkdir -p $T; R=0
{ apt-get update -q && apt-get install -yq --no-install-recommends qemu-system-x86 qemu-system-modules-opengl ovmf e2fsprogs python3 gdisk dosfstools ntfs-3g parted udev; } >/tmp/apt.txt 2>&1 \
  || apt-get install -yq --no-install-recommends qemu-system-x86 ovmf e2fsprogs python3 gdisk dosfstools ntfs-3g parted udev >/tmp/apt.txt 2>&1 || { tail -3 /tmp/apt.txt; exit 1; }
O=/usr/share/OVMF; cp $O/OVMF_VARS_4M.fd $T/vars.fd; truncate -s $([[ $CAS == windows || $CAS == cle ]] && echo 64G || echo 40G) $T/pc.img; qemu-system-x86_64 --version | head -1
ACCEL=tcg; CPU=max; [[ -e /dev/kvm ]] && { ACCEL=kvm; CPU=host; }; echo "accélération : $ACCEL"
UNITE=$(printf '[Unit]\nDefaultDependencies=no\nAfter=basic.target\n[Service]\nType=exec\nExecStart=/bin/bash -c "until [ -e /dev/disk/by-label/ESSAI ]; do sleep 1; done; mkdir -p /run/essai; mount /dev/disk/by-label/ESSAI /run/essai; exec bash /run/essai/essai.sh > /run/essai/sortie.txt 2>&1"\n' | base64 -w0)
APPEL=$(printf '[Unit]\nWants=essai.service\n' | base64 -w0)
# Faux Windows : démarrage, réservée, C: en NTFS (10 Go), récupération ; le reste du disque libre
faux_windows() {
  local d; d=$(losetup -fP --show $T/pc.img)
  sgdisk -Zo -n1:0:+260M -t1:ef00 -c1:"EFI system partition" -n2:0:+16M -t2:0c01 -c2:"Microsoft reserved partition" \
    -n3:0:+10G -t3:0700 -c3:"Basic data partition" "$d" >/dev/null; partprobe "$d"; sleep 2
  mkfs.fat -F32 "${d}p1" >/dev/null; mkdir -p $T/w; mount "${d}p1" $T/w; mkdir -p $T/w/EFI/Microsoft/Boot; echo "faux chargeur Windows" > $T/w/EFI/Microsoft/Boot/bootmgfw.efi; umount $T/w
  mkntfs -Q -L Windows "${d}p3" >/dev/null 2>&1; ntfs-3g "${d}p3" $T/w; mkdir -p $T/w/Users/Lea/{Documents,Pictures,AppData/Local} $T/w/Windows/System32
  echo "Lettre de Lea" > "$T/w/Users/Lea/Documents/lettre à mamie.txt"; echo "secret" > $T/w/Users/Lea/AppData/Local/cache.bin; head -c 20000000 /dev/urandom > $T/w/Users/Lea/Pictures/vacances.jpg
  sync; umount $T/w; sleep 1; losetup -d "$d"
}
empreinte_windows() {   # table des 3 partitions, C: octet par octet, chargeur
  local d; d=$(losetup -rfP --show $T/pc.img); sleep 2
  for n in 1 2 3; do sgdisk -i $n "$d" | grep -E "unique GUID|First sector|Last sector"; done; sha256sum < "${d}p3"
  mount -o ro "${d}p1" $T/w && { sha256sum < $T/w/EFI/Microsoft/Boot/bootmgfw.efi; [[ -e $T/w/EFI/BOOT ]] && echo "EFI/BOOT ajouté"; umount $T/w; }; losetup -d "$d"
}
windows_intact() { local a; a=$(empreinte_windows); if [[ -n "$W0" && "$a" == "$W0" ]]; then echo "✓ $1"; else echo "✗ $1"; diff <(echo "$W0") <(echo "$a"); R=1; fi; }
moniteur() { python3 -c 'import socket,sys,time
s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1])
for l in sys.stdin: s.sendall(l.encode()); time.sleep(0.12)
time.sleep(0.5)' $T/mon 2>/dev/null; }
# « osmium-essai-2026 » : mêmes touches que sur un clavier AZERTY (a = touche q, m = touche ;, - = touche 6, chiffres avec Maj)
MDP_TOUCHES="o s semicolon i u semicolon 6 e s s q i 6 shift-2 shift-0 shift-2 shift-6"
# virtualbox : installé avec un clavier américain, choisi dans la fenêtre ; le même mot de passe, sur ses touches à lui
[[ $CAS != virtualbox ]] || MDP_TOUCHES="o s m i u m minus e s s a i minus 2 0 2 6"
# Installateur : touches A puis Z d'un clavier allemand (Z y est à droite de T). Le clavier doit être reconnu
taper_clavier() {
  local i; for i in $(seq 300); do sleep 2; grep -aq OSMIUM-CLAVIER $T/serie.txt 2>/dev/null && break; done
  { echo "sendkey a"; sleep 2; echo "sendkey y"; } | moniteur; echo "   touches A et Z tapées dans l'installateur"
}
taper_mot_de_passe() {
  local i k; for i in 1 2 3 4; do
    sleep 40; grep -aq OSMIUM-DEMARRE $T/serie.txt 2>/dev/null && return
    printf 'screendump %s -f png\n' $T/invite.png | moniteur; echo "   demande du mot de passe : essai $i"
    { for k in $MDP_TOUCHES; do echo "sendkey $k"; done; echo "sendkey ret"; } | moniteur
  done
}
# Écran de connexion du PC installé : les mêmes touches, une fois qu'il le demande
taper_connexion() {
  local i k; for i in $(seq 300); do sleep 2; grep -aq OSMIUM-CONNEXION $T/serie.txt 2>/dev/null && break; done
  sleep 3; { for k in $MDP_TOUCHES; do echo "sendkey $k"; done; } | moniteur
  printf 'screendump %s -f png\nsendkey ret\n' $T/connexion.png | moniteur; echo "   mot de passe tapé à l'écran de connexion"
}
tour() {  # nom script minutes [options de qemu…]
  local nom=$1 script=$2 min=$3; shift 3
  rm -rf $T/d; mkdir -p $T/d; rm -f $T/serie.txt $T/ecran.png; cp "$ICI/$script" $T/d/essai.sh; echo "$METHODE" > $T/d/methode; echo "$CAS" > $T/d/cas; [[ ! -d "${LOCAUX:-}" ]] || cp -r "$LOCAUX" $T/d/locaux
  rm -f $T/essai.img; truncate -s 300M $T/essai.img; mkfs.ext4 -q -L ESSAI -d $T/d $T/essai.img
  timeout $((min*60)) qemu-system-x86_64 -machine q35,accel=$ACCEL -cpu $CPU -m 4096 -smp "$(nproc)" -no-reboot \
    -drive if=pflash,format=raw,readonly=on,file=$O/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=$T/vars.fd \
    -drive file=$T/pc.img,format=raw,if=virtio,cache=unsafe,discard=unmap \
    -device qemu-xhci -drive file=$T/essai.img,format=raw,if=none,id=e -device usb-storage,drive=e,removable=on \
    -smbios "type=11,value=io.systemd.credential.binary:systemd.extra-unit.essai.service=$UNITE" \
    -smbios "type=11,value=io.systemd.credential.binary:systemd.unit-dropin.multi-user.target=$APPEL" \
    "${ECRAN[@]}" -device usb-tablet -nic user,model=virtio-net-pci -serial file:$T/serie.txt -monitor unix:$T/mon,server,nowait -display none "$@" &
  local q=$!; [[ "$nom$CAS" != pcchiffre ]] || taper_mot_de_passe &
  [[ "$nom" != pc ]] || taper_connexion &
  [[ "$nom" == pc ]] || taper_clavier &
  # Une image de l'écran toutes les 30 s : si rien ne démarre, on voit où ça s'arrête
  while kill -0 $q 2>/dev/null; do sleep 30; printf 'screendump %s -f png\n' $T/ecran.png | timeout 3 python3 -c 'import socket,sys,time; s=socket.socket(socket.AF_UNIX); s.connect("'$T'/mon"); s.sendall(sys.stdin.buffer.read()); time.sleep(1)' 2>/dev/null; done
  wait $q; echo "   (arrêt de la machine : $?)"
  rm -rf $T/r; mkdir -p $T/r; e2fsck -fy $T/essai.img >/dev/null 2>&1; debugfs -R "rdump / $T/r" $T/essai.img >/dev/null 2>&1
  if [[ -s $T/r/sortie.txt ]]; then cat $T/r/sortie.txt; else echo "✗ $nom : le système n'a pas démarré"; [[ -f $T/ecran.png ]] && cp $T/ecran.png $T/r/ecran.png; tail -c 1500 $T/serie.txt; fi
  grep -q '^FINI$' $T/r/sortie.txt 2>/dev/null || { echo "✗ $nom : pas allé au bout"; R=1; cp $T/ecran.png $T/r/ 2>/dev/null; }
  ! grep -q '^✗' $T/r/sortie.txt 2>/dev/null || R=1
  [[ "$nom$CAS" != pcchiffre || ! -s $T/invite.png ]] || cp $T/invite.png $T/r/0-invite.png
  for f in $T/r/*.jpg $T/r/*.png; do [[ -s $f ]] || continue; n="$nom-$(basename "$f")"; i=0; base64 -w 3000 "$f" | while read -r m; do echo "IMG $n $i $m"; i=$((i+1)); done; done
}
# virtualbox : le PC virtuel se présente comme VirtualBox. Sa carte (-vga vmware) n'est pas reprise : sans la 3D de
# VirtualBox, que QEMU n'a pas, Hyprland ne s'ouvre pas du tout, même sur la clé (essayé le 30/12/2026)
ECRAN=(-device virtio-vga); [[ $CAS != virtualbox ]] || ECRAN=(-device virtio-vga -smbios "type=0,vendor=innotek GmbH" -smbios "type=1,manufacturer=innotek GmbH,product=VirtualBox")
W0=""; [[ $CAS != windows && $CAS != cle ]] || { faux_windows; W0=$(empreinte_windows); echo "faux Windows prêt : $(wc -l <<<"$W0") repères"; }
USB=(); [[ $CAS != cle ]] || { truncate -s 40G $T/cible.img; USB=(-drive file=$T/cible.img,format=raw,if=none,id=cible,cache=unsafe,discard=unmap -device usb-storage,drive=cible,serial=CIBLE,removable=on); }
echo "=== 1. la clé d'essai ($CAS, $METHODE)"
tour cle dedans-cle.sh 45 -drive file="$ISO",format=raw,if=none,id=cle,readonly=on -device usb-storage,drive=cle,bootindex=1,removable=on "${USB[@]}"
[[ -z "$W0" ]] || windows_intact "Windows intact après l'installation (partitions, C: octet par octet, chargeur)"
if grep -q '^✓ installation terminée' $T/r/sortie.txt 2>/dev/null; then 
  echo "=== 2. démarrage de ce qui a été installé"
  # Clé USB : branchée sur un PC qui ne l'a jamais vue (mémoire de démarrage vierge)
  [[ $CAS != cle ]] || { cp $O/OVMF_VARS_4M.fd $T/vars.fd; USB[3]+=",bootindex=1"; }
  tour pc dedans-pc.sh 15 "${USB[@]}"
  [[ -z "$W0" ]] || windows_intact "Windows intact après avoir utilisé OsmiumOS"
else R=1; fi
[[ $R -eq 0 ]] && echo "TOUT EST BON" || echo "DES ESSAIS ONT ÉCHOUÉ"; exit $R
