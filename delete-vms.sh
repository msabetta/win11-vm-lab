#!/usr/bin/env bash
# Cancella le VM Windows 11 del lab (VM_NAMES in config.env) e i file generati.
# Non tocca altre VM né ISO_PATH (Windows.iso).
set -uo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/config.env"

command -v VBoxManage >/dev/null || { echo "VBoxManage non trovato"; exit 1; }

read -r -a VMS <<< "$VM_NAMES"
[ "${#VMS[@]}" -gt 0 ] || { echo "VM_NAMES è vuoto in config.env"; exit 1; }

# Percorso assoluto della ISO di Windows, da non toccare mai
ISO_PROTETTA="$(realpath -m "$ISO_PATH" 2>/dev/null || echo "$ISO_PATH")"

echo "Verrà cancellato quanto segue:"
for VM in "${VMS[@]}"; do echo "  - VM $VM"; done
echo "  - unattend-seed.iso e dischi .vdi del lab in $DIR"
echo "  (Windows.iso non viene toccata)"
echo
read -r -p "Digita CANCELLA per continuare: " CONFERMA
[ "$CONFERMA" = "CANCELLA" ] || { echo "Annullato."; exit 0; }

# VM registrate in VirtualBox
REGISTRATE="$(VBoxManage list vms | sed -n 's/^"\(.*\)" {.*/\1/p')"

is_registrata() {
  printf '%s\n' "$REGISTRATE" | grep -Fxq "$1"
}

# 1. Spegne (se necessario) e cancella le VM
for VM in "${VMS[@]}"; do
  if ! is_registrata "$VM"; then
    echo ">> $VM non registrata, salto"
    continue
  fi

  echo ">> Cancello $VM"
  STATO="$(VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null | sed -n 's/^VMState="\(.*\)"/\1/p')"

  case "$STATO" in
    running|paused|saved|stuck)
      VBoxManage controlvm "$VM" poweroff >/dev/null 2>&1
      sleep 2
      ;;
  esac

  if VBoxManage unregistervm "$VM" --delete >/dev/null 2>&1; then
    echo "   VM rimossa"
  else
    echo "   ATTENZIONE: errore su $VM" >&2
  fi
done

# 2. Rimuove la seed ISO dal registro
VBoxManage closemedium dvd "$DIR/unattend-seed.iso" >/dev/null 2>&1 || true

# 3. Rimuove dal registro i dischi .vdi del lab rimasti (solo dentro $DIR, con nome di una VM del lab)
VBoxManage list hdds | sed -n 's/^Location:[[:space:]]*//p' | while IFS= read -r LOC; do
  NOME="$(basename "$LOC" .vdi)"
  case "$LOC" in
    "$DIR"/*.vdi)
      for VM in "${VMS[@]}"; do
        if [ "$NOME" = "$VM" ]; then
          VBoxManage closemedium disk "$LOC" --delete >/dev/null 2>&1 \
            && echo ">> Rimosso dal registro: $NOME.vdi"
        fi
      done
      ;;
  esac
done

# 4. Elimina i file generati dal lab
FILES=("$DIR/unattend-seed.iso")
for VM in "${VMS[@]}"; do FILES+=("$DIR/$VM.vdi"); done

for F in "${FILES[@]}"; do
  [ -e "$F" ] || continue
  [ "$(realpath -m "$F")" = "$ISO_PROTETTA" ] && continue
  if rm -f -- "$F"; then
    echo ">> Eliminato $(basename "$F")"
  else
    echo "ATTENZIONE: impossibile eliminare $F" >&2
  fi
done

# 5. Rimuove le cartelle delle VM rimaste in "VirtualBox VMs"
VBOX_VMS_DIR="$HOME/VirtualBox VMs"
for VM in "${VMS[@]}"; do
  if [ -d "$VBOX_VMS_DIR/$VM" ]; then
    if rm -rf -- "$VBOX_VMS_DIR/$VM"; then
      echo ">> Rimossa cartella $VBOX_VMS_DIR/$VM"
    else
      echo "ATTENZIONE: impossibile rimuovere $VBOX_VMS_DIR/$VM" >&2
    fi
  fi
done

echo
echo "Fatto. Controlla con: VBoxManage list vms"