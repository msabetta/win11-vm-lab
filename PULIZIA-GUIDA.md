# Come usare lo script di pulizia

Lo script `pulizia-windows.ps1` rimuove app preinstallate superflue (Bing, Xbox, Clipchamp, Copilot e altre), disattiva i widget e crea un punto di ripristino prima di intervenire. Si usa sulla macchina Windows (host o VM) dove vuoi ripulire il sistema.

1. Salva il file come `pulizia-windows.ps1` nella cartella del progetto.
2. Apri PowerShell come amministratore (tasto destro sul menu Start, poi "Terminale (amministratore)" oppure "Windows PowerShell (amministratore)").
3. Se l'esecuzione di script è bloccata, lancia prima:
   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
   ```
   Questa impostazione vale solo per la finestra corrente.
4. Esegui lo script:
   ```powershell
   .\pulizia-windows.ps1
   ```
5. Al termine riavvia la macchina.

## Uso sulle VM del lab

Lo script può essere eseguito dentro una VM `WIN11-A` o `WIN11-B` dopo l'installazione, oppure prima di creare le VM per modificare la configurazione di base. Se vuoi applicarlo automaticamente a ogni nuova VM, aggiungi la chiamata al file `post-install/setup.ps1` dopo l'installazione delle app, ma tieni presente che la rimozione delle app Xbox e Copilot è irreversibile senza reinstallazione dallo Store.

## Note

- Usa Windows PowerShell 5.1 (la versione integrata) o un terminale che la esegue. Con PowerShell 7 i comandi `Get-AppxPackage` possono non funzionare senza il modulo di compatibilità.
- Il punto di ripristino può essere annullato da "Ripristino configurazione di sistema" se qualcosa non va.
- Le app rimosse si possono reinstallare dal Microsoft Store.
- Gli elementi Xbox e Gaming vengono rimossi: se in una VM ti servono, togli le relative voci dall'elenco `$apps` prima di eseguire lo script.
- Su una VM il punto di ripristino può fallire se la protezione del sistema non è supportata: in quel caso lo script prosegue comunque.
- Lo script non è pensato per gli host: su un PC di lavoro rivedi l'elenco `$apps` prima di eseguirlo.