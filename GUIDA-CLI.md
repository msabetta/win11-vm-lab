# Guida: installazione da linea di comando

Questa guida spiega come creare e avviare le VM Windows 11 del lab usando solo il terminale, senza interfaccia grafica di VirtualBox. Il numero di VM dipende da `VM_NAMES` in `config.env`, oppure dal parametro `-Count` dello script Windows.

## 1. Verifica dei prerequisiti

Controlla che VirtualBox sia installato e che `VBoxManage` sia raggiungibile.

**Linux / macOS**
```bash
VBoxManage --version
```

**Windows (PowerShell)**
```powershell
$vb = "$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe"
& $vb --version
```

Se il comando risponde con un numero di versione (es. `7.1.x`), sei a posto.

## 2. Preparazione della configurazione

Copia `config.env.example` in `config.env` e imposta almeno questi valori:

- `ISO_PATH`: percorso assoluto di `Windows.iso`
- `VM_NAMES`: nomi delle VM separati da spazi (es. `WIN11-A WIN11-B WIN11-C`)
- `VM_PASSWORD`: una password diversa da quella di default
- `SSH_BASE_PORT`: porta dell'host per la prima VM (default `2222`)
- `APPS`: l'elenco degli ID winget da installare (vedi `winget search <nome>` per trovarli). Per PowerShell 7 includi `Microsoft.PowerShell`.
- `VM_FIRMWARE`: `efi` (default) oppure `bios`

## 3. Ottenere Windows.iso

Se non hai ancora la ISO, creala con il Media Creation Tool ufficiale (solo Windows):

```powershell
.\Scarica-MediaCreationTool.ps1
```

Nel programma scegli lingua Italiano, edizione Windows 11, 64 bit, supporto "File ISO", e salva come `Windows.iso` nella cartella del progetto.

Verifica che la ISO sia valida, montandola:

```powershell
$img = Mount-DiskImage -ImagePath "C:\percorso\Windows.iso" -PassThru
(Get-Volume -DiskImage $img).DriveLetter
Dismount-DiskImage -ImagePath "C:\percorso\Windows.iso"
```

Deve comparire una lettera di unità con `setup.exe`, `sources`, `boot`, `efi` e `bootmgr`.

## 4. Creazione delle VM

Dalla cartella del progetto:

**Linux / macOS**
```bash
bash create-vms.sh
```

**Windows (PowerShell 7 o 5.1)**
```powershell
.\Crea-VM-Windows11.ps1
```

Per creare un numero di VM diverso da `VM_NAMES`, usa `-Count`:

```powershell
.\Crea-VM-Windows11.ps1 -Count 4
```

Se la policy di esecuzione blocca lo script, usa prima `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`.

Lo script crea per ogni VM: la definizione con firmware scelto, TPM 2.0 (solo con EFI), il disco virtuale, l'ISO di Windows e la ISO di seed con `autounattend.xml` e `setup.ps1`. Ogni VM riceve una regola NAT che inoltra la porta `SSH_BASE_PORT + indice` alla porta 22 della VM. Se una VM o un file con lo stesso nome esiste già, lo script si ferma prima di toccare qualsiasi cosa.

Per controllare che le VM siano state registrate:

```bash
VBoxManage list vms
```

## 5. Avvio dell'installazione

Avvia ciascuna VM con interfaccia o in background:

```bash
VBoxManage startvm "WIN11-A" --type gui
VBoxManage startvm "WIN11-B" --type gui
```

Per una esecuzione in background senza finestre:

```bash
VBoxManage startvm "WIN11-A" --type headless
VBoxManage startvm "WIN11-B" --type headless
```

L'installazione procede in automatico. Può richiedere 20-40 minuti per VM, a seconda dell'hardware. Il primo accesso lancia `setup.ps1`, che installa gli applicativi indicati in `APPS`, abilita OpenSSH Server e scrive il log in `C:\win11-setup.log`.

Con firmware UEFI, se la finestra della VM resta nera, usa `VM_FIRMWARE=bios` (vedi sezione 8).

## 6. Accesso SSH

Dall'host, quando l'installazione è terminata:

```bash
ssh -p 2222 mario@127.0.0.1   # WIN11-A
ssh -p 2223 mario@127.0.0.1   # WIN11-B
```

## 7. Monitoraggio

Stato delle VM in esecuzione:

```bash
VBoxManage list runningvms
```

Per leggere il log di setup dall'interno della VM, apri PowerShell e digita:

```powershell
Get-Content C:\win11-setup.log -Wait
```

Per controllare il servizio SSH dentro la VM:

```powershell
Get-Service sshd
```

Per leggere i log di VirtualBox dell'host (utile in caso di errori all'avvio), su Windows:

```powershell
Get-Content "$env:USERPROFILE\VirtualBox VMs\WIN11-A\Logs\VBox.log" -Tail 50
```

## 8. Operazioni comuni

Spegnere una VM in modo pulito (equivalente a "Arresta" da Windows):

```bash
VBoxManage controlvm "WIN11-A" acpipowerbutton
```

Spegnere forzatamente (solo se la VM non risponde):

```bash
VBoxManage controlvm "WIN11-A" poweroff
```

Cambiare firmware su una VM spenta (per passare da EFI a BIOS):

```bash
VBoxManage modifyvm "WIN11-A" --firmware bios
```

Cancellare le VM del lab, con i loro dischi e la seed ISO:

- Windows: `.\delete-vms.ps1`
- Linux/macOS: `bash delete-vms.sh`

Lo script chiede conferma digitando `CANCELLA` e non tocca `ISO_PATH` né altre VM.

Rimuovere una singola VM a mano:

```bash
VBoxManage unregistervm "WIN11-A" --delete
```

## 9. Problemi frequenti

- **`VBoxManage: command not found`**: aggiungi la cartella di installazione di VirtualBox al PATH, oppure usa il percorso completo.
- **Schermata nera con firmware EFI**: su alcuni host Windows con Hyper-V o VBS attivo la finestra resta nera. Imposta `VM_FIRMWARE=bios` in `config.env`, cancella le VM con lo script di cancellazione e ricreale. Con BIOS servono i bypass dei requisiti e il partizionamento MBR in `autounattend.xml`.
- **Errore `already locked by a session`**: la VM è già in esecuzione. Controlla con `VBoxManage showvminfo "WIN11-A" --machinereadable | grep VMState=`.
- **Errore sull'UUID del disco** (`does not match the value ... stored in the media registry`): nel registro di VirtualBox c'è una voce orfana. Rimuovi le VM del lab con lo script di cancellazione e rilancia la creazione.
- **Errore `already exists` o `esiste già` alla creazione**: una VM o un disco con lo stesso nome è rimasto. Rimuovilo con lo script di cancellazione prima di rilanciare.
- **Il setup non parte**: controlla che la ISO di seed sia montata (`VBoxManage showvminfo "WIN11-A" | grep -i unattend`).
- **Un applicativo non si installa**: verifica l'ID con `winget search <nome>` dentro la VM e aggiornalo in `APPS` in `config.env`, poi rilancia `setup.ps1` a mano.
- **Il progetto è dentro OneDrive**: sposta la cartella fuori da OneDrive (es. `C:\VMs\win11-vm-lab`), perché la sincronizzazione può bloccare o rinominare i file `.vdi`.
- **Caratteri accentati strani nei messaggi PowerShell** (es. `puÃ²`): il file `.ps1` è salvato in UTF-8 senza BOM. Salvalo come "UTF-8 con BOM".