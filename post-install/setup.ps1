# Eseguito al primo accesso dentro la VM: installa gli applicativi base via winget.
$ErrorActionPreference = "Continue"
$Log = "C:\win11-setup.log"

function Log($msg) {
    "$(Get-Date -Format s) $msg" | Tee-Object -FilePath $Log -Append
}

Log "Avvio setup"

# Attende la rete (NAT di VirtualBox)
for ($i = 0; $i -lt 30; $i++) {
    if (Test-Connection -ComputerName 8.8.8.8 -Count 1 -Quiet) { break }
    Start-Sleep -Seconds 5
}

# winget può mancare nelle installazioni fresche: lo installa se serve
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Log "winget non trovato, installo App Installer"
    Add-AppxPackage -RegisterByUserInstallMode "https://aka.ms/getwinget" -ErrorAction SilentlyContinue
}

$Apps = "__APPS__" -split '\s+' | Where-Object { $_ }
foreach ($App in $Apps) {
    Log "Installo $App"
    winget install --id $App --exact --silent --accept-package-agreements --accept-source-agreements
    Log "Esito $App: $LASTEXITCODE"
}

# Impostazioni base: estensioni visibili, nessun account Microsoft richiesto
Set-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name HideFileExt -Value 0
Set-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name Hidden -Value 1

# OpenSSH Server
$cap = Get-WindowsCapability -Online -Name 'OpenSSH.Server*'
if ($cap.State -ne 'Installed') {
    Add-WindowsCapability -Online -Name $cap.Name | Out-Null
}
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd

if (-not (Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -DisplayName 'OpenSSH Server (sshd)' `
        -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 | Out-Null
}

# PowerShell 7 come shell predefinita per SSH, solo se installato
$Pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
if (Test-Path $Pwsh) {
    New-Item -Path 'HKLM:\SOFTWARE\OpenSSH' -Force | Out-Null
    New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell `
        -Value $Pwsh -PropertyType String -Force | Out-Null
    Log "DefaultShell impostata su pwsh"
} else {
    Log "pwsh non trovato: la shell SSH resta cmd"
}

Log "Setup completato"
