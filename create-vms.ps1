# Crea le VM Windows 11 su VirtualBox (PowerShell 7 o Windows PowerShell 5.1).
# Uso: .\Crea-VM-Windows11.ps1 [-Count N]
param(
    [int]$Count = 0
)

$ErrorActionPreference = "Stop"
$Dir = $PSScriptRoot

# ---------------------------------------------------------------------------
# Configurazione
# ---------------------------------------------------------------------------

# Lettura di config.env
$Config = @{}
Get-Content (Join-Path $Dir "config.env") | Where-Object { $_ -match '^\s*[A-Z_]+=' } | ForEach-Object {
    $k, $v = $_ -split '=', 2
    $Config[$k.Trim()] = $v.Trim().Trim('"')
}

# Firmware: efi (default) oppure bios
$Firmware = if ($Config.VM_FIRMWARE) { $Config.VM_FIRMWARE.ToLower() } else { "efi" }
if ($Firmware -notin @("efi", "bios")) { throw "VM_FIRMWARE non valido: $Firmware (usa efi o bios)" }

# Lista delle VM: da VM_NAMES, oppure generata con -Count
$Nomi = @($Config.VM_NAMES -split '\s+' | Where-Object { $_ })
if ($Nomi.Count -eq 0) { throw "VM_NAMES è vuoto in config.env" }

if ($Count -gt 0) {
    if ($Count -gt 26) { throw "-Count massimo 26 (lettere A-Z)" }
    $Base = $Nomi[0] -replace '-?[A-Z]$', ''   # es. "WIN11" da "WIN11-A"
    $Nomi = 1..$Count | ForEach-Object { "{0}-{1}" -f $Base, [char](64 + $_) }
}
$VMs = $Nomi

# ---------------------------------------------------------------------------
# Verifiche preliminari (prima di toccare qualsiasi file)
# ---------------------------------------------------------------------------

$VBox = "$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe"
if (-not (Test-Path $VBox)) { throw "VBoxManage non trovato in $VBox" }
if (-not (Test-Path $Config.ISO_PATH)) { throw "ISO non trovata: $($Config.ISO_PATH)" }

# Funzione che esegue VBoxManage e interrompe lo script se il codice di uscita è diverso da zero
function Invoke-VBox {
    & $VBox @args
    if ($LASTEXITCODE -ne 0) { throw "VBoxManage fallito ($LASTEXITCODE): $($args -join ' ')" }
}

# Controlla che nessuna VM del lab esista già
$Registrate = @(& $VBox list vms | ForEach-Object { if ($_ -match '^"(.+?)"') { $Matches[1] } })
foreach ($VM in $VMs) {
    if ($Registrate -contains $VM) {
        throw "$VM esiste già: cancellala con delete-vms.ps1 prima di rilanciare"
    }
}

# Controlla che non esistano cartelle o dischi residui con lo stesso nome
$VBoxVMs = Join-Path $env:USERPROFILE "VirtualBox VMs"
foreach ($VM in $VMs) {
    if (Test-Path (Join-Path $VBoxVMs $VM)) {
        throw "La cartella $(Join-Path $VBoxVMs $VM) esiste già: rimuovila prima di rilanciare"
    }
    if (Test-Path (Join-Path $Dir "$VM.vdi")) {
        throw "Il disco $(Join-Path $Dir "$VM.vdi") esiste già: rimuovilo prima di rilanciare"
    }
}

# ---------------------------------------------------------------------------
# ISO di installazione (autounattend.xml + setup.ps1 con i valori sostituiti)
# ---------------------------------------------------------------------------

$Work = Join-Path $env:TEMP "win11-seed-$([guid]::NewGuid())"
New-Item -ItemType Directory -Path "$Work\post-install" | Out-Null

try {
    $unattend = Get-Content (Join-Path $Dir "unattend\autounattend.xml") -Raw
    $unattend = $unattend `
        -replace '__USER__', $Config.VM_USER `
        -replace '__PASSWORD__', $Config.VM_PASSWORD `
        -replace '__TIMEZONE__', $Config.TIMEZONE `
        -replace '__LOCALE__', $Config.LOCALE `
        -replace '__APPS__', $Config.APPS
    Set-Content -Path "$Work\autounattend.xml" -Value $unattend -Encoding UTF8

    $setup = Get-Content (Join-Path $Dir "post-install\setup.ps1") -Raw
    $setup = $setup -replace '__APPS__', $Config.APPS
    Set-Content -Path "$Work\post-install\setup.ps1" -Value $setup -Encoding UTF8

    $SeedIso = Join-Path $Dir "unattend-seed.iso"
    if (Test-Path $SeedIso) { Remove-Item $SeedIso -Force }

    function New-SeedIso {
        param([string]$SourceDir, [string]$IsoPath)

        # 1) oscdimg, se presente (Windows ADK)
        $candidates = @(
            "${env:ProgramFiles(x86)}\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe",
            "$env:ProgramFiles\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe"
        )
        $oscdimg = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
        if (-not $oscdimg) {
            $cmd = Get-Command oscdimg.exe -ErrorAction SilentlyContinue
            if ($cmd) { $oscdimg = $cmd.Source }
        }
        if ($oscdimg) {
            & $oscdimg -n -m $SourceDir $IsoPath | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "oscdimg ha restituito errore $LASTEXITCODE" }
            return
        }

        # 2) Fallback: IMAPI2 (incluso in Windows)
        Write-Host "oscdimg non trovato: creo la ISO con IMAPI integrato in Windows"
        $fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
        $fsi.FileSystemsToCreate = 3   # ISO9660 + Joliet
        $fsi.VolumeName = "UNATTEND"
        $fsi.Root.AddTree($SourceDir, $false)
        $result = $fsi.CreateResultImage()

        $writer = @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
public static class IsoStreamWriter {
    public static void Write(object comStream, string path) {
        IStream s = (IStream)comStream;
        byte[] buf = new byte[4096];
        IntPtr read = Marshal.AllocHGlobal(sizeof(int));
        try {
            using (FileStream fs = File.Create(path)) {
                while (true) {
                    s.Read(buf, buf.Length, read);
                    int n = Marshal.ReadInt32(read);
                    if (n == 0) break;
                    fs.Write(buf, 0, n);
                }
            }
        } finally { Marshal.FreeHGlobal(read); }
    }
}
"@
        Add-Type -TypeDefinition $writer -Language CSharp
        [IsoStreamWriter]::Write($result.ImageStream, $IsoPath)
    }

    New-SeedIso -SourceDir $Work -IsoPath $SeedIso
}
finally {
    Remove-Item $Work -Recurse -Force -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------------------
# Creazione delle VM
# ---------------------------------------------------------------------------

for ($i = 0; $i -lt $VMs.Count; $i++) {
    $VM = $VMs[$i]
    $SshPort = [int]$Config.SSH_BASE_PORT + $i
    $Disk = Join-Path $Dir "$VM.vdi"

    Write-Host ">> Creo $VM (SSH host porta $SshPort, firmware $Firmware)"

    Invoke-VBox createvm --name $VM --ostype Windows11_64 --register

    # TPM 2.0 solo con UEFI
    $TpmArgs = if ($Firmware -eq "efi") { @("--tpm-type", "2.0") } else { @() }

    Invoke-VBox modifyvm $VM `
        --memory $Config.VM_RAM_MB --cpus $Config.VM_CPUS `
        --firmware $Firmware @TpmArgs `
        --graphicscontroller vmsvga --vram $Config.VM_VRAM_MB `
        --nic1 nat `
        --natpf1 "ssh,tcp,127.0.0.1,$SshPort,,22" `
        --clipboard-mode bidirectional `
        --draganddrop bidirectional `
        --boot1 dvd --boot2 disk --boot3 none --boot4 none

    Invoke-VBox createmedium disk --filename $Disk --size $Config.VM_DISK_MB --format VDI --variant Standard

    Invoke-VBox storagectl $VM --name SATA --add sata --controller IntelAhci
    Invoke-VBox storageattach $VM --storagectl SATA --port 0 --device 0 --type hdd --medium $Disk
    Invoke-VBox storageattach $VM --storagectl SATA --port 1 --device 0 --type dvddrive --medium $Config.ISO_PATH
    Invoke-VBox storageattach $VM --storagectl SATA --port 2 --device 0 --type dvddrive --medium $SeedIso

    Write-Host ">> $VM creata. Avviala con: & `"$VBox`" startvm `"$VM`" --type gui"
    Write-Host "   Connessione: ssh -p $SshPort $($Config.VM_USER)@127.0.0.1"
}

Write-Host "Fatto. Le VM si installano in automatico al primo avvio."