<#
.SYNOPSIS
    Geodata: checks that the PatchFilter changes are still in place after a rebase onto a new Esri version.

.DESCRIPTION
    For every file that passes PatchInstallOrder to ArcGIS_InstallPatch, there must be a matching
    SecurityPatchLatestOnly / ExcludePatchCodes line. If Esri has added a new ArcGIS_InstallPatch block
    (new product, new upgrade path), the counts will differ and the block must be updated by hand.

.EXAMPLE
    .\Geodata\Test-GeodataPatch.ps1
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = (Split-Path -Parent $PSScriptRoot)
)

$m = Join-Path $RepoRoot 'Modules\ArcGIS'
$ok = $true

function Report([string]$Name, [bool]$Pass, [string]$Detail) {
    $status = if ($Pass) { 'OK  ' } else { 'FEIL'; $script:ok = $false }
    Write-Host ("[{0}] {1} {2}" -f $status, $Name, $Detail)
}

# 1. The resource itself
$res = Get-Content (Join-Path $m 'DSCResources\ArcGIS_InstallPatch\ArcGIS_InstallPatch.psm1') -Raw
Report 'ArcGIS_InstallPatch.psm1' ($res -match 'function Select-ArcGISPatchFileNames' -and $res -match 'function Select-ArcGISPatchManifest' -and $res -match 'FileName -ilike') 'filterfunksjoner'
$mof = Get-Content (Join-Path $m 'DSCResources\ArcGIS_InstallPatch\ArcGIS_InstallPatch.schema.mof') -Raw
Report 'ArcGIS_InstallPatch.schema.mof' ($mof -match 'SecurityPatchLatestOnly' -and $mof -match 'ExcludePatchCodes') 'MOF-egenskaper'

# 2. Every PatchInstallOrder hand-off must have the two Geodata lines
$files = @(
    'Configurations-OnPrem\ArcGISInstall.ps1',
    'Configurations-OnPrem\Upgrades\ServerUpgrade.ps1',
    'Configurations-OnPrem\Upgrades\PortalUpgrade.ps1',
    'Configurations-OnPrem\Upgrades\DataStoreUpgradeInstall.ps1',
    'Configurations-OnPrem\Upgrades\WebAdaptorUpgrade.ps1',
    'ArcGIS.psm1'
)
foreach ($f in $files) {
    $lines = Get-Content (Join-Path $m $f)
    $pio  = @($lines | Where-Object { $_ -match '^\s*PatchInstallOrder\s*=' -or $_ -match '\.Add\("\w*PatchInstallOrder"' }).Count
    $spl  = @($lines | Where-Object { $_ -match '^\s*SecurityPatchLatestOnly\s*=' -or $_ -match '\.Add\("\w*SecurityPatchLatestOnly"' }).Count
    $exc  = @($lines | Where-Object { $_ -match '^\s*ExcludePatchCodes\s*=' -or $_ -match '\.Add\("\w*ExcludePatchCodes"' }).Count
    Report $f ($pio -gt 0 -and $pio -eq $spl -and $pio -eq $exc) "PatchInstallOrder=$pio SecurityPatchLatestOnly=$spl ExcludePatchCodes=$exc"
}

# 3. Upgrade configurations must declare the parameters
foreach ($f in $files | Where-Object { $_ -like '*Upgrades*' }) {
    $txt = Get-Content (Join-Path $m $f) -Raw
    $declPio = ([regex]::Matches($txt, '\$\w*PatchInstallOrder,')).Count
    $declSpl = ([regex]::Matches($txt, '\$\w*SecurityPatchLatestOnly\s*=\s*\$False,')).Count
    Report "$f (param)" ($declPio -eq $declSpl) "param PatchInstallOrder=$declPio SecurityPatchLatestOnly=$declSpl"
}

# 4. Module version for information
$psd = Import-PowerShellDataFile (Join-Path $m 'ArcGIS.psd1')
Write-Host "ModuleVersion: $($psd.ModuleVersion)"

if ($ok) { Write-Host 'Alle PatchFilter-endringer er paa plass.' -ForegroundColor Green }
else { Write-Host 'Noe mangler - se FEIL over og Geodata\patchselection.diff.' -ForegroundColor Red; exit 1 }
