#!/usr/bin/env bash
# Crea le VM Windows 11 su VirtualBox (Linux/macOS).
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/config.env"

command -v VBoxManage >/dev/null || { echo "VBoxManage non trovato"; exit 1; }
[ -f "$ISO_PATH" ] || { echo "ISO non trovata: $ISO_PATH"; exit 1; }

# Crea una ISO di installazione con autounattend.xml e setup.ps1 inclusi
WORK="$(mktemp -d)"
mkdir -p "$WORK/post-install"
sed -e "s/__USER__/$VM_USER/g" \
    -e "s/__PASSWORD__/$VM_PASSWORD/g" \
    -e "s/__TIMEZONE__/$TIMEZONE/g" \
    -e "s/__LOCALE__/$LOCALE/g" \
    -e "s/__APPS__/$APPS/g" \
    "$DIR/unattend/autounattend.xml" > "$WORK/autounattend.xml"
sed -e "s/__APPS__/$APPS/g" "$DIR/post-install/setup.ps1" > "$WORK/post-install/setup.ps1"

SEED_ISO="$DIR/unattend-seed.iso"
rm -f "$SEED_ISO"
if command -v xorriso >/dev/null; then
  xorriso -as mkisofs -o "$SEED_ISO" -J -R -V UNATTEND "$WORK" >/dev/null 2>&1
elif command -v genisoimage >/dev/null; then
  genisoimage -o "$SEED_ISO" -J -R -V UNATTEND "$WORK" >/dev/null 2>&1
else
  rm -rf "$WORK"
  echo "Serve xorriso o genisoimage per creare la ISO di installazione"; exit 1
fi
rm -rf "$WORK"

# Porta SSH base: ogni VM riceve SSH_BASE_PORT + indice
SSH_BASE_PORT="${SSH_BASE_PORT:-2222}"
i=0
for VM in $VM_NAMES; do
  SSH_PORT=$((SSH_BASE_PORT + i))
  i=$((i + 1))

  echo ">> Creo $VM (SSH host porta $SSH_PORT)"
  VBoxManage createvm --name "$VM" --ostype Windows11_64 --register

  VBoxManage modifyvm "$VM" \
    --memory "$VM_RAM_MB" --cpus "$VM_CPUS" \
    --firmware efi \
    --tpm-type 2.0 \
    --graphicscontroller vboxsvga --vram "$VM_VRAM_MB" \
    --nic1 nat \
    --natpf1 "ssh,tcp,127.0.0.1,$SSH_PORT,,22" \
    --clipboard-mode bidirectional \
    --draganddrop bidirectional

  VBoxManage createmedium disk --filename "$DIR/$VM.vdi" \
    --size "$VM_DISK_MB" --format VDI --variant Standard

  VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci
  VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 \
    --type hdd --medium "$DIR/$VM.vdi"
  VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 \
    --type dvddrive --medium "$ISO_PATH"
  VBoxManage storageattach "$VM" --storagectl SATA --port 2 --device 0 \
    --type dvddrive --medium "$SEED_ISO"

  echo ">> $VM creata. Avviala con: VBoxManage startvm \"$VM\""
  echo "   Connessione: ssh -p $SSH_PORT $VM_USER@127.0.0.1"
done

echo "Fatto. Le VM si installano in automatico al primo avvio."