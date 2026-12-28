# win11-vm-lab

Crea una o più macchine virtuali Windows 11 su VirtualBox con configurazione minima e pochi applicativi di base. Ogni VM è raggiungibile via SSH dall'host tramite port forwarding NAT.

## Requisiti

- Windows 10/11, macOS o Linux con VirtualBox 7.x installato (VBoxManage nel PATH, oppure in `C:\Program Files\Oracle\VirtualBox` su Windows)
- ISO di Windows 11 in `Windows.iso` (vedi sezione "Ottenere la ISO")
- RAM e disco liberi in base a `VM_RAM_MB`, `VM_DISK_MB` e al numero di VM (es. con 2 VM da 4 GB di RAM servono circa 8 GB liberi sull'host, più 150 GB di spazio disco)
- PowerShell 7 o Windows PowerShell 5.1 (per gli script Windows) oppure Bash (per Linux/macOS)

## Struttura

```ini
win11-vm-lab/
├── GUIDA-CLI.md                  # guida passo passo da riga di comando
├── config.env                    # parametri del lab (non versionato: contiene la password)
├── config.env.example            # modello di config.env, senza password reale
├── Scarica-MediaCreationTool.ps1 # scarica e avvia il Media Creation Tool per creare Windows.iso
├── create-vms.ps1                # crea le VM su Windows (-Count N opzionale)
├── delete-vms.ps1                # cancella le VM del lab su Windows
├── create-vms.sh                 # crea le VM su Linux/macOS
├── delete-vms.sh                 # cancella le VM del lab su Linux/macOS
├── pulizia-windows.ps1           # rimuove app preinstallate superflue (da eseguire in Windows)
├── PULIZIA-GUIDA.md              # come usare lo script di pulizia
├── .gitignore                    # esclude ISO, dischi virtuali, config.env e tool scaricati
├── unattend/
│   └── autounattend.xml          # risposta automatica dell'installazione Windows
└── post-install/
    └── setup.ps1                 # eseguito al primo avvio: winget, OpenSSH e impostazioni base
```

## Configurazione

Copia `config.env.example` in `config.env` e modifica i valori:

| Variabile        | Significato                                                        |
|------------------|--------------------------------------------------------------------|
| `VM_NAMES`       | Nomi delle VM separati da spazi (es. `WIN11-A WIN11-B`)            |
| `VM_RAM_MB`      | RAM per VM in MB                                                   |
| `VM_CPUS`        | Numero di vCPU per VM                                              |
| `VM_DISK_MB`     | Dimensione del disco per VM in MB                                  |
| `VM_VRAM_MB`     | Memoria video in MB                                                |
| `ISO_PATH`       | Percorso assoluto di `Windows.iso`                                 |
| `VM_USER`        | Nome dell'utente locale creato nella VM                            |
| `VM_PASSWORD`    | Password dell'utente locale (cambiala prima dell'uso)              |
| `TIMEZONE`       | Fuso orario Windows (es. `W. Europe Standard Time`)                |
| `LOCALE`         | Lingua e regione (es. `it-IT`)                                     |
| `APPS`           | ID winget da installare, separati da spazi                         |
| `SSH_BASE_PORT`  | Porta dell'host per la prima VM (le successive usano +1, +2...)    |
| `VM_FIRMWARE`    | `efi` (default) oppure `bios`                                      |

Per includere PowerShell 7 nell'installazione, aggiungi `Microsoft.PowerShell` a `APPS`.

## Ottenere la ISO

`Windows.iso` non è incluso nel progetto (pesa circa 7 GB). Hai due modi per crearla.

**Windows (consigliato):** lo script scarica il Media Creation Tool ufficiale di Microsoft, ne verifica la firma digitale e lo avvia:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\Scarica-MediaCreationTool.ps1
```

Nel programma scegli "Crea supporti di installazione per un altro PC", lingua Italiano, edizione Windows 11, 64 bit, supporto "File ISO", e salva come `Windows.iso` nella cartella del progetto. Se il tool è già stato scaricato, lo script non lo riscarica. Con `-Forza` lo riscarica, con `-NonAvviare` si limita a scaricarlo.

**Linux/macOS:** il Media Creation Tool è solo per Windows. Scarica la ISO da [microsoft.com/software-download/windows11](https://www.microsoft.com/software-download/windows11) con il browser, oppure crea la ISO da una cartella già estratta con `xorriso`.

## Uso

### Creazione

1. Modifica `config.env`, in particolare `ISO_PATH` e `VM_PASSWORD`.
2. Lancia lo script per il tuo sistema:
   - Linux/macOS: `bash create-vms.sh`
   - Windows: `.\Crea-VM-Windows11.ps1` (oppure `.\Crea-VM-Windows11.ps1 -Count 4` per creare un numero diverso di VM da `VM_NAMES`)

3. Ogni VM viene creata con una ISO di installazione che include `autounattend.xml`: l'installazione procede senza interazione fino al desktop.
4. Al primo avvio `setup.ps1` installa gli applicativi in `APPS` e abilita OpenSSH Server.

Avvio di una VM:

```powershell
& "$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe" startvm "WIN11-A" --type gui
```

### Accesso SSH

Ogni VM ha una regola NAT che inoltra una porta dell'host alla porta 22 della VM:

```bash
ssh -p 2222 mario@127.0.0.1   # WIN11-A
ssh -p 2223 mario@127.0.0.1   # WIN11-B
```

### Cancellazione

Con le VM spente o in esecuzione:

- Windows: `.\delete-vms.ps1`
- Linux/macOS: `bash delete-vms.sh`

Lo script chiede conferma digitando `CANCELLA`, rimuove solo le VM elencate in `VM_NAMES` con i relativi dischi e la seed ISO, e non tocca `ISO_PATH` né altre VM.

## Note

- Con `VM_FIRMWARE=efi` le VM usano UEFI, Secure Boot e TPM 2.0, richiesti da Windows 11. Su alcuni host Windows con Hyper-V/VBS attivo la finestra può restare nera: in quel caso usa `VM_FIRMWARE=bios`, che richiede i bypass dei requisiti in `autounattend.xml` e partizionamento MBR.
- Viene creato un account locale (nessun account Microsoft). La password è in `config.env`: cambiala prima dell'uso.
- Il file `autounattend.xml` usa una chiave generica: per l'attivazione inserisci la tua licenza dopo l'installazione.
- Le VM hanno nomi e hostname distinti (`WIN11-A`, `WIN11-B`, ...).
- Evita di tenere il progetto dentro OneDrive: la sincronizzazione può bloccare i file `.vdi` e causare errori di registrazione in VirtualBox.
- Non versionare `config.env`, le ISO, i `.vdi` e `MediaCreationToolW11.exe`: il `.gitignore` già li esclude.