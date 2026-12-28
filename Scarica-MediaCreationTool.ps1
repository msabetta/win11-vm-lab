# Scarica Media Creation Tool di Microsoft nella cartella del progetto,
# verifica la firma digitale e lo avvia per creare Windows.iso.
# Uso: .\Scarica-MediaCreationTool.ps1 [-Url "https://..."] [-NonAvviare] [-Forza]
param(
    [string]$Url = "https://go.microsoft.com/fwlink/?linkid=2156295",
    [switch]$NonAvviare,
    [switch]$Forza
)

$ErrorActionPreference = "Stop"

# Variabili: devono essere definite prima di qualsiasi uso
$Dir  = $PSScriptRoot
$Dest = Join-Path $Dir "MediaCreationToolW11.exe"
$Tmp  = "$Dest.part"

if ($Url -notmatch '^https://') { throw "Il link deve iniziare con https://" }

function Test-FirmaMicrosoft {
    param([string]$Percorso)
    $Sig = Get-AuthenticodeSignature -LiteralPath $Percorso
    $ok = $Sig.Status -eq 'Valid' -and $Sig.SignerCertificate.Subject -match 'O=Microsoft Corporation'
    return [pscustomobject]@{ Ok = $ok; Stato = $Sig.Status }
}

# 1. Download, solo se il tool non e' gia' presente con firma valida
$Gia = $false
if ((-not $Forza) -and (Test-Path -LiteralPath $Dest)) {
    $Gia = (Test-FirmaMicrosoft -Percorso $Dest).Ok
}

if ($Gia) {
    Write-Host ">> $Dest gia' presente con firma Microsoft valida: salto il download"
} else {
    if (Test-Path -LiteralPath $Dest) {
        Write-Host ">> Riscarico $Dest (forzato o firma non valida)"
        Remove-Item -LiteralPath $Dest -Force
    }

    Write-Host ">> Scarico Media Creation Tool..."
    try {
        Invoke-WebRequest -Uri $Url -OutFile $Tmp -UseBasicParsing
    } catch {
        Remove-Item -LiteralPath $Tmp -ErrorAction SilentlyContinue
        throw "Download fallito: $($_.Exception.Message). Copia il link aggiornato dalla pagina Microsoft e usa -Url."
    }

    # 2. Dimensione minima: una pagina HTML e' molto piu' piccola del tool
    $Size = (Get-Item -LiteralPath $Tmp).Length
    if ($Size -lt 1MB) {
        Remove-Item -LiteralPath $Tmp -Force
        throw "File troppo piccolo ($([math]::Round($Size / 1KB)) KB): probabilmente e' una pagina HTML, non il tool."
    }

    # 3. Verifica firma digitale
    $Check = Test-FirmaMicrosoft -Percorso $Tmp
    if (-not $Check.Ok) {
        Remove-Item -LiteralPath $Tmp -Force
        throw "Firma non valida o non Microsoft (stato: $($Check.Stato)). File scartato."
    }
    Write-Host ">> Firma Microsoft verificata"

    Move-Item -LiteralPath $Tmp -Destination $Dest -Force
    Write-Host ">> Salvato: $Dest"
}

if ($NonAvviare) { exit 0 }

# 4. Avvio del tool
Write-Host ""
Write-Host "Nel programma scegli:"
Write-Host "  1. Crea supporti di installazione per un altro PC"
Write-Host "  2. Lingua: Italiano, Edizione: Windows 11, Architettura: 64 bit"
Write-Host "  3. Supporto: File ISO"
Write-Host "  4. Salva come: $(Join-Path $Dir 'Windows.iso')"
Write-Host ""
Start-Process -FilePath $Dest -Wait

# 5. Controllo finale
$Iso = Join-Path $Dir "Windows.iso"
if (Test-Path -LiteralPath $Iso) {
    Write-Host ">> Trovato Windows.iso ($([math]::Round((Get-Item -LiteralPath $Iso).Length / 1GB, 2)) GB)"
    Write-Host "   Verifica ISO_PATH in config.env: $Iso"
} else {
    Write-Host "Windows.iso non trovato in $Dir. Ripeti il tool e salva il file con quel nome."
}