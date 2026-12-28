# Cancella le VM Windows 11 del lab (VM_NAMES in config.env) e i file generati.
# Non tocca altre VM, né Windows.iso (ISO_PATH).
$ErrorActionPreference = "Continue"
$Dir = $PSScriptRoot

# Lettura di config.env
$Config = @{}
Get-Content (Join-Path $Dir "config.env") | Where-Object { $_ -match '^\s*[A-Z_]+=' } | ForEach-Object {
    $k, $v = $_ -split '=', 2
    $Config[$k.Trim()] = $v.Trim().Trim('"')
}

$VBox = "$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe"
if (-not (Test-Path $VBox)) { throw "VBoxManage non trovato in $VBox" }

$VMs = @($Config.VM_NAMES -split '\s+' | Where-Object { $_ })
if ($VMs.Count -eq 0) { throw "VM_NAMES è vuoto in config.env" }

# Percorso della ISO di Windows da non toccare mai
$IsoProtetta = if ($Config.ISO_PATH) { [IO.Path]::GetFullPath($Config.ISO_PATH) } else { "" }

# Esegue VBoxManage e restituisce codice di uscita e output
function Invoke-VBox {
    $out = & $VBox @args 2>&1 | ForEach-Object { "$_" }
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = @($out) }
}

# VM registrate in VirtualBox
$Registrate = @((Invoke-VBox list vms).Output | ForEach-Object {
    if ($_ -match '^"(.+?)"') { $Matches[1] }
})

Write-Host "Verrà cancellato quanto segue:"
$VMs | ForEach-Object { Write-Host "  - VM ${_}" }
Write-Host "  - unattend-seed.iso e dischi .vdi del lab in ${Dir}"
Write-Host "  (Windows.iso non viene toccata)"
Write-Host ""
$Conferma = Read-Host "Digita CANCELLA per continuare"
if ($Conferma -ne "CANCELLA") { Write-Host "Annullato."; exit 0 }

# 1. Spegne (se necessario) e cancella le VM
foreach ($VM in $VMs) {
    if ($Registrate -notcontains $VM) {
        Write-Host ">> ${VM} non registrata, salto"
        continue
    }

    Write-Host ">> Cancello ${VM}"

    $Info = (Invoke-VBox showvminfo $VM --machinereadable).Output
    $Stato = @($Info | ForEach-Object {
        if ($_ -match '^VMState="(.+)"') { $Matches[1] }
    })

    if ($Stato -in @('running', 'paused', 'saved', 'stuck')) {
        Invoke-VBox controlvm $VM poweroff | Out-Null
        Start-Sleep -Seconds 2
    }

    $r = Invoke-VBox unregistervm $VM --delete
    if ($r.Code -eq 0) {
        Write-Host "   VM rimossa"
    } else {
        Write-Warning "   Errore su ${VM} (codice $($r.Code)): $($r.Output -join ' ')"
    }
}

# 2. Rimuove la seed ISO dal registro
Invoke-VBox closemedium dvd (Join-Path $Dir "unattend-seed.iso") | Out-Null

# 3. Rimuove dal registro i dischi .vdi del lab rimasti (solo quelli dentro $Dir con nome di una VM del lab)
$Hdds = (Invoke-VBox list hdds).Output
foreach ($Riga in $Hdds) {
    if ($Riga -match '^Location:\s+(.+)$') {
        $Loc = $Matches[1].Trim()
        $Nome = [IO.Path]::GetFileNameWithoutExtension($Loc)
        $InDir = $Loc.StartsWith($Dir, [StringComparison]::OrdinalIgnoreCase)
        if ($InDir -and ($VMs -contains $Nome) -and $Loc -like '*.vdi') {
            Invoke-VBox closemedium disk $Loc --delete | Out-Null
            Write-Host ">> Rimosso dal registro: ${Nome}.vdi"
        }
    }
}

# 4. Elimina i file generati dal lab
$File = @("unattend-seed.iso") + ($VMs | ForEach-Object { "${_}.vdi" })
foreach ($F in $File) {
    $Path = Join-Path $Dir $F
    if (-not (Test-Path -LiteralPath $Path)) { continue }
    if ([IO.Path]::GetFullPath($Path) -eq $IsoProtetta) { continue }
    try {
        Remove-Item -LiteralPath $Path -Force -ErrorAction Stop
        Write-Host ">> Eliminato ${F}"
    } catch {
        Write-Warning "Impossibile eliminare ${F}: $($_.Exception.Message)"
    }
}

# 5. Rimuove le cartelle delle VM rimaste in "VirtualBox VMs"
$VBoxVMs = Join-Path $env:USERPROFILE "VirtualBox VMs"
foreach ($VM in $VMs) {
    $VmDir = Join-Path $VBoxVMs $VM
    if (Test-Path -LiteralPath $VmDir) {
        try {
            Remove-Item -LiteralPath ${VmDir} -Recurse -Force -ErrorAction Stop
            Write-Host ">> Rimossa cartella ${VmDir}"
        } catch {
            Write-Warning "Impossibile rimuovere ${VmDir}: $($_.Exception.Message)"
        }
    }
}

Write-Host ""
Write-Host "Fatto. Controlla con: & `"$VBox`" list vms"