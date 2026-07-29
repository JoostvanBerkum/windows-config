# =================================================================
# MASTER SETUP SCRIPT - Joost van Berkum (Versie 3.0 2026-07-03)
# =================================================================
# Dit script automatiseert de initiele setup van een Windows 10/11 systeem.
# Het voert de volgende stappen uit:
# 0. Voorbereiding en installatie van basisgereedschap (Windows Terminal, Git)
# 1. Instellen van taal en regio (Nederlands en Engels)
# 2. Toepassen van systeemvoorkeuren via een extern script
# 3. Installeren van software via WinGet recepten + Office (ODT)
#
# TWEE MANIEREN OM TE DRAAIEN:
#   A) Interactief (zoals altijd): pas de booleans hieronder aan en run het script.
#   B) Profiel / stil (nieuw in 3.0): -Profile <naam> -Silent
#      -> leest profiles\<naam>.json (lokaal of van GitHub), geen prompts, geschikt
#         voor onbeheerd draaien via 'az vm run-command' (draait als SYSTEM).
#
# Let op: draai in een PowerShell venster met Administrator rechten,
# ExecutionPolicy op 'Bypass'. Bronbestanden worden anders van GitHub gehaald.
#
# Versiegeschiedenis:
# - 3.0 2026-07-03): -Profile/-Silent toegevoegd (profiel = data in profiles\*.json).
#                    Office-modi: vm-minimal (Word+Excel, Shared Licensing) / full / full-legacy.
#                    WinGet-stappen worden overgeslagen als een profiel ze niet nodig heeft
#                    (veiliger onder SYSTEM). Lokale Settings/-bestanden krijgen voorrang op GitHub.
# - 2.6 2026-01-14): Toegevoegd functie voor aangepaste Office installatie (E3 Shared Licensing).
# - 2.5 2026-01-14): Toegevoegd AOfficeSuite recept optie in start-here.ps1.
# - 2.4 2026-01-01): Toegevoegd --verbose aan winget configure opdrachten voor betere logging.
# - 2.3 2026-01-01): Verwijderd onnodige --accept-source-agreements bij winget configure opdrachten.
# - 2.2 2026-01-01): Toegevoegd --silent aan winget installaties in Stap 0.
# - 2.1 2026-01-01) : Toegevoegd pauze na winget configure om stabiliteit te verbeteren.
# - 2.0 2026-01-01) : Overgeschakeld naar winget configure voor recepteninstallatie.
# - 1.0 2026-01-01) : Eerste versie van het setup script.
# =================================================================
param(
    [string]$Profile,                    # profiel-naam (bestand profiles\<naam>.json). Leeg = interactief.
    [switch]$Silent,                     # geen prompts (geen afsluitende Read-Host)
    [string]$Username = "JoostvanBerkum",
    [string]$Branch   = "main"
)

# Nieuwere TLS forceren zodat downloads op oudere/kale images niet falen.
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}

# =================================================================
# CONFIGURATIE (A) INTERACTIEF - gebruikt wanneer GEEN -Profile is opgegeven
# =================================================================
$InstallDutch = $true     # $true om Nederlands als extra taal toe te voegen
$Business     = $true     # $true voor Business recept
$OfficeSuite  = $true     # $true voor Aangepaste Office (Word/Excel/PP - legacy config)
$DevTools     = $true     # $true voor Dev-tools recept
$Personal     = $false    # $true voor Personal recept
$Spotify      = $false    # $true voor Spotify recept

# --- Vertaal de booleans naar de "unified" config die de rest van het script gebruikt ---
$criticalApps     = @("Microsoft.WindowsTerminal", "Git.Git", "Google.Chrome.EXE", "Citrix.Workspace.LTSR")
$selectedRecipes  = @()
if ($Business) { $selectedRecipes += "business" }
if ($DevTools) { $selectedRecipes += "dev-tools" }
if ($Personal) { $selectedRecipes += "personal" }
if ($Spotify)  { $selectedRecipes += "spotify" }
$officeMode       = if ($OfficeSuite) { "full-legacy" } else { "none" }
$applyPreferences = $true

# =================================================================
# CONFIGURATIE (B) PROFIEL - overschrijft bovenstaande wanneer -Profile is opgegeven
# =================================================================
if ($Profile) {
    Write-Host "Profiel laden: $Profile" -ForegroundColor Cyan
    $localProfile = if ($PSScriptRoot) { Join-Path $PSScriptRoot "profiles\$Profile.json" } else { $null }
    if ($localProfile -and (Test-Path $localProfile)) {
        Write-Host "  bron: lokaal ($localProfile)" -ForegroundColor DarkGray
        $p = Get-Content $localProfile -Raw | ConvertFrom-Json
    } else {
        $url = "https://raw.githubusercontent.com/$Username/windows-config/$Branch/profiles/$Profile.json"
        Write-Host "  bron: GitHub ($url)" -ForegroundColor DarkGray
        $p = Invoke-RestMethod -Uri $url
    }

    $InstallDutch     = [bool]$p.installDutch
    $officeMode       = "$($p.office)"
    $applyPreferences = [bool]$p.applyPreferences
    # @()-guards: lege of ontbrekende JSON-arrays mogen geen $null-element opleveren.
    $criticalApps     = @(); if ($p.criticalApps) { $criticalApps    = @($p.criticalApps) }
    $selectedRecipes  = @(); if ($p.recipes)      { $selectedRecipes = @($p.recipes) }
}

# WinGet is onbetrouwbaar onder SYSTEM (run-command). Sla WinGet-stappen over als
# het profiel ze niet nodig heeft (geen critical apps EN geen recepten).
$usesWinget = ($criticalApps.Count -gt 0) -or ($selectedRecipes.Count -gt 0)

Write-Host "Versie 3.0 van start-here.ps1 wordt gestart (Silent=$Silent, Winget=$usesWinget)..." -ForegroundColor Cyan

# --- FUNCTIE VOOR OFFICE (ODT) ---
function Install-OfficeCustom {
    param(
        [string]$ConfigFile = "OfficeConfig.xml",
        [bool]$IncludeDutch = $true   # 1 bron van waarheid: stuurt de Office-taal, gelijk aan Windows.
    )
    Write-Host "Bezig met Office installatie (config: $ConfigFile, NL-taal: $IncludeDutch)..." -ForegroundColor Cyan
    $workDir = "C:\Temp\OfficeSetup"
    New-Item -ItemType Directory -Path $workDir -Force | Out-Null

    $odtUrl = "https://download.microsoft.com/download/2/7/A/27AF1BE6-DD20-4CB4-B154-EBAB8A7D4A7E/officedeploymenttool_17328-20162.exe"

    # Lokaal Settings-bestand krijgt voorrang (repo staat op de machine); anders van GitHub halen.
    $localXml = if ($PSScriptRoot) { Join-Path $PSScriptRoot "Settings\$ConfigFile" } else { $null }
    if ($localXml -and (Test-Path $localXml)) {
        Copy-Item $localXml "$workDir\configuration.xml" -Force
    } else {
        $xmlUrl = "https://raw.githubusercontent.com/$Username/windows-config/$Branch/Settings/$ConfigFile"
        Invoke-WebRequest -Uri $xmlUrl -OutFile "$workDir\configuration.xml" -UseBasicParsing
    }

    # FIX (3.0): vroeger zat nl-nl hardcoded in de XML -> Office kreeg altijd de NL-taalpack
    # bovenop het Engelse pakket, ook als InstallDutch $false was. Nu snoeien we nl-nl weg
    # wanneer NL niet gewenst is, zodat 1 variabele (InstallDutch) de taal bepaalt.
    if (-not $IncludeDutch) {
        try {
            [xml]$cfg = Get-Content "$workDir\configuration.xml" -Raw
            $nl = $cfg.SelectNodes("//Language[@ID='nl-nl']")
            foreach ($node in $nl) { [void]$node.ParentNode.RemoveChild($node) }
            $cfg.Save("$workDir\configuration.xml")
            Write-Host "  nl-nl uit Office-config verwijderd (Engels-only)." -ForegroundColor DarkGray
        } catch {
            Write-Host "  Waarschuwing: kon nl-nl niet uit config snoeien: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    Invoke-WebRequest -Uri $odtUrl -OutFile "$workDir\odt.exe" -UseBasicParsing
    Start-Process -FilePath "$workDir\odt.exe" -ArgumentList "/extract:$workDir /quiet" -Wait
    Start-Process -FilePath "$workDir\setup.exe" -ArgumentList "/configure `"$workDir\configuration.xml`"" -Wait
    Write-Host "Office installatie voltooid!" -ForegroundColor Green
}

# Stap 0: Voorbereiding en "Moeilijke" Apps (alleen als WinGet nodig is)
Set-WinHomeLocation -GeoId 176  # Nederland
if ($usesWinget) {
    Write-Host "Stap 0: Voorbereiding en installatie van kritieke apps..." -ForegroundColor Cyan
    winget configure --enable
    winget source reset --force
    foreach ($app in $criticalApps) {
        Write-Host "Bezig met $app..." -ForegroundColor White
        winget install --id $app -e --source winget --accept-package-agreements --accept-source-agreements --silent
    }
    Start-Sleep -Seconds 5  # Korte pauze voor stabiliteit
} else {
    Write-Host "Stap 0: WinGet niet nodig voor dit profiel - overgeslagen." -ForegroundColor DarkGray
}

# Stap 1: Taal en Toetsenbord (Beide US-International)
Write-Host "Stap 1: Taal instellen met US-International toetsenbord..." -ForegroundColor Cyan
$LanguageList = New-WinUserLanguageList -Language "en-US"
$LanguageList[0].InputMethodTips.Clear()
$LanguageList[0].InputMethodTips.Add('0409:00020409') # en-US met US-Intl

if ($InstallDutch) {
    $LanguageList.Add("nl-NL")
    $LanguageList[1].InputMethodTips.Clear()
    $LanguageList[1].InputMethodTips.Add('0413:00020409') # nl-NL met US-Intl
}
Set-WinUserLanguageList -LanguageList $LanguageList -Force

# Stap 2: Systeemvoorkeuren (HKCU - werkt NIET zinvol onder SYSTEM, daarom profiel-gestuurd)
if ($applyPreferences) {
    Write-Host "Stap 2: Systeemvoorkeuren toepassen..." -ForegroundColor Yellow
    $prefScript = "https://raw.githubusercontent.com/$Username/windows-config/$Branch/Scripts/set-preferences.ps1"
    Invoke-RestMethod -Uri $prefScript | PowerShell -ExecutionPolicy Bypass
} else {
    Write-Host "Stap 2: Voorkeuren overgeslagen (applyPreferences=false; HKCU-tweaks werken niet onder SYSTEM)." -ForegroundColor DarkGray
}

# Stap 3: Office + WinGet Recepten
Write-Host "Stap 3: Office en recepten uitvoeren..." -ForegroundColor Yellow
switch ($officeMode) {
    "vm-minimal"  { Install-OfficeCustom -ConfigFile "OfficeConfig-VM.xml"   -IncludeDutch $InstallDutch }
    "full"        { Install-OfficeCustom -ConfigFile "OfficeConfig-Full.xml" -IncludeDutch $InstallDutch }
    "full-legacy" { Install-OfficeCustom -ConfigFile "OfficeConfig.xml"      -IncludeDutch $InstallDutch }
    "none"        { Write-Host "Geen Office-installatie voor dit profiel." -ForegroundColor DarkGray }
    default       { Write-Host "Onbekende office-modus '$officeMode' - overgeslagen." -ForegroundColor Yellow }
}

foreach ($recept in $selectedRecipes) {
    $file = "$recept.dsc.yaml"
    $url  = "https://raw.githubusercontent.com/$Username/windows-config/$Branch/Recipes/$file"
    Write-Host "Bezig met $file..." -ForegroundColor White
    winget configure -f $url --accept-configuration-agreements --verbose
}

Write-Host "INSTALLATIE VOLTOOID!" -ForegroundColor Green
if (-not $Silent) { Read-Host "Druk op Enter om dit venster te sluiten..." }
