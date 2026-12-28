#Requires -RunAsAdministrator

# Pulizia app preinstallate Windows 11 (app superflue, widget, Copilot)
# Crea un punto di ripristino prima di eseguire lo script



Write-Host "Creazione punto di ripristino..." -ForegroundColor Cyan
try {
    Enable-ComputerRestore -Drive "C:\" -ErrorAction SilentlyContinue
    Checkpoint-Computer -Description "Prima pulizia app Windows 11" -RestorePointType "MODIFY_SETTINGS" -ErrorAction Stop
    Write-Host "Punto di ripristino creato." -ForegroundColor Green
} catch {
    Write-Host "Impossibile creare il punto di ripristino: $($_.Exception.Message)" -ForegroundColor Yellow
}



# Disattiva i widget (pannello Widget nella barra delle applicazioni)
Write-Host "`nDisattivazione widget..." -ForegroundColor Cyan
$advKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
Set-ItemProperty -Path $advKey -Name "TaskbarDa" -Value 0 -Type DWord -ErrorAction SilentlyContinue
Write-Host "Widget disattivati." -ForegroundColor Green



# Elenco app da rimuovere
$apps = @(
    "Microsoft.BingNews",
    "Microsoft.BingWeather",
    "Microsoft.GetHelp",
    "Microsoft.Getstarted",
    "Microsoft.MicrosoftOfficeHub",
    "Microsoft.MicrosoftSolitaireCollection",
    "Microsoft.People",
    "Microsoft.PowerAutomateDesktop",
    "Microsoft.Todos",
    "Microsoft.WindowsAlarms",
    "Microsoft.WindowsFeedbackHub",
    "Microsoft.WindowsMaps",
    "Microsoft.ZuneMusic",
    "Microsoft.ZuneVideo",
    "Microsoft.YourPhone",
    "Microsoft.Clipchamp",
    "Microsoft.549981C3F5F10",
    "Microsoft.Copilot",
    "MicrosoftTeams",
    "Microsoft.XboxApp",
    "Microsoft.Xbox.TCUI",
    "Microsoft.XboxGamingOverlay",
    "Microsoft.XboxIdentityProvider",
    "Microsoft.XboxSpeechToTextOverlay",
    "Microsoft.GamingApp"
)



Write-Host "`nRimozione app..." -ForegroundColor Cyan
foreach ($app in $apps) {
    $installed = Get-AppxPackage -AllUsers -Name $app -ErrorAction SilentlyContinue
    if ($installed) {
        $installed | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue
        Write-Host "Rimossa: $app" -ForegroundColor Green
    } else {
        Write-Host "Non presente: $app" -ForegroundColor DarkGray
    }
    Get-AppxProvisionedPackage -Online |
        Where-Object DisplayName -eq $app |
        Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Out-Null
}



Write-Host "`nCompletato. Riavvia il PC per applicare tutte le modifiche." -ForegroundColor Cyan
