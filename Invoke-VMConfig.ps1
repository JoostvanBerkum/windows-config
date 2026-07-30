# =================================================================
# Invoke-VMConfig.ps1 - Joost van Berkum (2026-07-03)
# =================================================================
# PC-kant trigger voor de VM-bootstrap van windows-config.
# Draait vanaf JOUW machine. Stuurt via 'az vm run-command' een bootstrap naar
# een Azure VM die:
#   1. windows-config als ZIP van GitHub haalt (geen git nodig op de VM),
#   2. uitpakt,
#   3. start-here.ps1 -Profile <naam> -Silent draait.
#
# De run-command draait op de VM als SYSTEM. Gebruik daarom een profiel dat
# geen WinGet/HKCU nodig heeft (bv. 'office-vm').
#
# Voorbeelden:
#   .\Invoke-VMConfig.ps1 -VMName NL-TM-JVBT01 -ResourceGroup NL-NONPRODUCTION-JVB-RG1 -Profile office-vm -DryRun
#   .\Invoke-VMConfig.ps1 -VMName NL-TM-JVBT01 -ResourceGroup NL-NONPRODUCTION-JVB-RG1 -Profile office-vm -StartVM
# =================================================================
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$VMName,
    [Parameter(Mandatory)] [string]$ResourceGroup,
    [Parameter(Mandatory)] [string]$Profile,
    [string]$Username = "JoostvanBerkum",
    [string]$Branch   = "v3.1",
    [switch]$StartVM,          # start de VM eerst (indien deallocated) en wacht tot hij draait
    [switch]$DryRun            # toon de bootstrap + az-opdracht, voer NIETS uit
)

$ErrorActionPreference = "Stop"

# --- az lokaliseren (op nieuwe PowerShell-sessies staat az soms niet op PATH) ---
$az = (Get-Command az -ErrorAction SilentlyContinue).Source
if (-not $az) {
    $fallback = "C:\Program Files\Microsoft SDKs\Azure\CLI2\wbin\az.cmd"
    if (Test-Path $fallback) { $az = $fallback }
}
if (-not $az) { throw "az (Azure CLI) niet gevonden. Installeer Azure CLI of herstart je terminal zodat az op PATH staat." }

# --- Bootstrap-script dat OP DE VM draait (als SYSTEM) ---
$zipUrl = "https://github.com/$Username/windows-config/archive/refs/heads/$Branch.zip"
$bootstrap = @"
`$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
`$work = 'C:\Temp\wc'
if (Test-Path `$work) { Remove-Item `$work -Recurse -Force }
New-Item -ItemType Directory -Path `$work -Force | Out-Null
`$zip = Join-Path `$work 'repo.zip'
Write-Host 'Downloaden windows-config ZIP...'
Invoke-WebRequest -Uri '$zipUrl' -OutFile `$zip -UseBasicParsing
Expand-Archive -Path `$zip -DestinationPath `$work -Force
`$root = (Get-ChildItem `$work -Directory | Where-Object { `$_.Name -like 'windows-config*' } | Select-Object -First 1).FullName
Write-Host ('Repo uitgepakt in: ' + `$root)
& (Join-Path `$root 'start-here.ps1') -Profile '$Profile' -Silent -Username '$Username' -Branch '$Branch'
"@

# Bootstrap naar tijdelijk bestand (az leest scripts betrouwbaar via @bestand).
$tempScript = Join-Path $env:TEMP "vmconfig-bootstrap-$VMName.ps1"
$bootstrap | Set-Content -Path $tempScript -Encoding UTF8

Write-Host "=== VM-config bootstrap ===" -ForegroundColor Cyan
Write-Host "VM           : $VMName ($ResourceGroup)"
Write-Host "Profiel      : $Profile"
Write-Host "ZIP-bron     : $zipUrl"
Write-Host "Bootstrap    : $tempScript"
Write-Host ""

if ($DryRun) {
    Write-Host "--- DRY RUN: bootstrap-inhoud ---" -ForegroundColor Yellow
    Get-Content $tempScript | ForEach-Object { Write-Host "  $_" }
    Write-Host ""
    Write-Host "--- DRY RUN: az-opdracht die zou draaien ---" -ForegroundColor Yellow
    Write-Host "  az vm run-command invoke -g $ResourceGroup -n $VMName --command-id RunPowerShellScript --scripts `"@$tempScript`""
    Write-Host ""
    Write-Host "Niets uitgevoerd (DryRun)." -ForegroundColor Green
    return
}

if ($StartVM) {
    Write-Host "VM starten (indien deallocated) en wachten..." -ForegroundColor Cyan
    & $az vm start -g $ResourceGroup -n $VMName | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "az vm start faalde (exit $LASTEXITCODE)." }
    Write-Host "VM draait." -ForegroundColor Green
}

Write-Host "Bootstrap versturen via az vm run-command (dit kan een paar minuten duren)..." -ForegroundColor Cyan
$result = & $az vm run-command invoke `
    -g $ResourceGroup `
    -n $VMName `
    --command-id RunPowerShellScript `
    --scripts "@$tempScript" `
    -o json
if ($LASTEXITCODE -ne 0) { throw "az vm run-command invoke faalde (exit $LASTEXITCODE)." }

Write-Host "=== Resultaat ===" -ForegroundColor Cyan
$parsed = $result | ConvertFrom-Json
foreach ($msg in $parsed.value) {
    Write-Host $msg.message
}
