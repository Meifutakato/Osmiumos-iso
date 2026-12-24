#!/usr/bin/env bash
# ============================================================
#  Essai de l'image comme chez quelqu'un, dans un PC virtuel (UEFI, 4 Go) :
#    1. la clé démarre : bureau ouvert, installateur, pare-feu      (dedans-cle.sh)
#    2. installation sur le disque du PC, par le vrai moteur        (dedans-cle.sh)
#    3. le PC installé démarre : écran de connexion, bureau, mises à jour (dedans-pc.sh)
#  L'image n'est pas modifiée : le script d'essai est donné par la machine virtuelle elle-même (SMBIOS).
#  LOCAUX=dossier : paquets pas encore publiés, pour que la méthode « web » installe les mêmes que l'image
#  Usage (root, conteneur debian:trixie, /dev/kvm) : bash essais/essai.sh IMAGE.iso [copie|web]
# ============================================================
set -uo pipefail
ISO="$(realpath "$1")"; METHODE="${2:-copie}"; ICI="$(cd "$(dirname "$0")" && pwd)"; T=/tmp/essai-iso; mkdir -p $T; R=0
{ apt-get update -q && apt-get install -yq --no-install-recommends qemu-system-x86 qemu-system-modules-opengl ovmf e2fsprogs python3; } >/tmp/apt.txt 2>&1 \
  || apt-get install -yq --no-install-recommends qemu-system-x86 ovmf e2fsprogs python3 >/tmp/apt.txt 2>&1 || { tail -3 /tmp/apt.txt; exit 1; }
O=/usr/share/OVMF; cp $O/OVMF_VARS_4M.fd $T/vars.fd; truncate -s 40G $T/pc.img; qemu-system-x86_64 --version | head -1
ACCEL=tcg; CPU=max; [[ -e /dev/kvm ]] && { ACCEL=kvm; CPU=host; }; echo "accélération : $ACCEL"
UNITE=$(printf '[Unit]\nDefaultDependencies=no\nAfter=basic.target\n[Service]\nType=exec\nExecStart=/bin/bash -c "until [ -e /dev/disk/by-label/ESSAI ]; do sleep 1; done; mkdir -p /run/essai; mount /dev/disk/by-label/ESSAI /run/essai; exec bash /run/essai/essai.sh > /run/essai/sortie.txt 2>&1"\n' | base64 -w0)
APPEL=$(printf '[Unit]\nWants=essai.service\n' | base64 -w0)
tour() {  # nom script minutes [options de qemu…]
  local nom=$1 script=$2 min=$3; shift 3
  rm -rf $T/d; mkdir -p $T/d; rm -f $T/serie.txt $T/ecran.png; cp "$ICI/$script" $T/d/essai.sh; echo "$METHODE" > $T/d/methode; [[ ! -d "${LOCAUX:-}" ]] || cp -r "$LOCAUX" $T/d/locaux
  rm -f $T/essai.img; truncate -s 300M $T/essai.img; mkfs.ext4 -q -L ESSAI -d $T/d $T/essai.img
  timeout $((min*60)) qemu-system-x86_64 -machine q35,accel=$ACCEL -cpu $CPU -m 4096 -smp "$(nproc)" -no-reboot \
    -drive if=pflash,format=raw,readonly=on,file=$O/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=$T/vars.fd \
    -drive file=$T/pc.img,format=raw,if=virtio,cache=unsafe,discard=unmap \
    -device qemu-xhci -drive file=$T/essai.img,format=raw,if=none,id=e -device usb-storage,drive=e,removable=on \
    -smbios "type=11,value=io.systemd.credential.binary:systemd.extra-unit.essai.service=$UNITE" \
    -smbios "type=11,value=io.systemd.credential.binary:systemd.unit-dropin.multi-user.target=$APPEL" \
    -device virtio-vga -device usb-tablet -nic user,model=virtio-net-pci -serial file:$T/serie.txt -monitor unix:$T/mon,server,nowait -display none "$@" &
  local q=$!
  # Une image de l'écran toutes les 30 s : si rien ne démarre, on voit où ça s'arrête
  while kill -0 $q 2>/dev/null; do sleep 30; printf 'screendump %s -f png\n' $T/ecran.png | timeout 3 python3 -c 'import socket,sys,time; s=socket.socket(socket.AF_UNIX); s.connect("'$T'/mon"); s.sendall(sys.stdin.buffer.read()); time.sleep(1)' 2>/dev/null; done
  wait $q; echo "   (arrêt de la machine : $?)"
  rm -rf $T/r; mkdir -p $T/r; e2fsck -fy $T/essai.img >/dev/null 2>&1; debugfs -R "rdump / $T/r" $T/essai.img >/dev/null 2>&1
  if [[ -s $T/r/sortie.txt ]]; then cat $T/r/sortie.txt; else echo "✗ $nom : le système n'a pas démarré"; [[ -f $T/ecran.png ]] && cp $T/ecran.png $T/r/ecran.png; tail -c 1500 $T/serie.txt; fi
  grep -q '^FINI$' $T/r/sortie.txt 2>/dev/null || { echo "✗ $nom : pas allé au bout"; R=1; cp $T/ecran.png $T/r/ 2>/dev/null; }
  ! grep -q '^✗' $T/r/sortie.txt 2>/dev/null || R=1
  for f in $T/r/*.jpg $T/r/*.png; do [[ -s $f ]] || continue; n="$nom-$(basename "$f")"; i=0; base64 -w 3000 "$f" | while read -r m; do echo "IMG $n $i $m"; i=$((i+1)); done; done
}
echo "=== 1. la clé, dans un PC neuf"
tour cle dedans-cle.sh 45 -drive file="$ISO",format=raw,if=none,id=cle,readonly=on -device usb-storage,drive=cle,bootindex=1,removable=on
if grep -q '^✓ installation terminée' $T/r/sortie.txt 2>/dev/null; then echo "=== 2. le PC installé, sans la clé"; tour pc dedans-pc.sh 15; else R=1; fi
[[ $R -eq 0 ]] && echo "TOUT EST BON" || echo "DES ESSAIS ONT ÉCHOUÉ"; exit $R
