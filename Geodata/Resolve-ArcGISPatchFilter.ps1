<#
.SYNOPSIS
    Geodata: preview / no-fork variant of PatchFilter. Uses the same Esri patch manifest as the module
    and writes PatchInstallOrder with every patch EXCEPT older SEC patches and excluded codes (e.g. UN).

.DESCRIPTION
    Same rules as the modified ArcGIS_InstallPatch resource:
      - all patches for ConfigData.Version and the component, in release-date order (Esri's method)
      - SEC<yyyy>U<n>: only the highest year/update/revision per product  (PatchFilter.SecurityLatestOnly)
      - entries in PatchFilter.Exclude are matched (-like) against the patch code AND the whole file name:
        "UN" skips all UN patches, "ArcGIS-115-S-PRRH-Patch1.msp" skips exactly that file
    Installer.PatchFilter replaces ConfigData.PatchFilter. An explicit PatchInstallOrder is left unchanged.
    Use -WhatIf to only print what would be installed.

.EXAMPLE
    .\Resolve-ArcGISPatchFilter.ps1 -ConfigPath .\app005_BaseDeployment-Patche_115.json -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$ConfigPath,
    [string]$OutputPath,
    [string]$PatchManifestUrl = "https://content.esri.com/patch_notification/patches.json"
)
$ErrorActionPreference = 'Stop'

$ProductNames = @{
    Server     = @('ArcGIS Server')
    Portal     = @('Portal for ArcGIS')
    DataStore  = @('ArcGIS Data Store')
    WebAdaptor = @('ArcGIS Web Adaptor (IIS)')
}

function Select-PatchFileNames {
    param([string[]]$FileNames, [string]$Version, [bool]$SecurityLatestOnly, [string[]]$Exclude)
    $min = $Version.Replace('.', '')
    $fileRx = "^ArcGIS-(?<ver>\d+)-(?<prod>[A-Za-z]+)-(?<code>[^-]+)-Patch\w*?(?<rev>[A-Za-z]?)\.msp$"
    $secRx  = "^SEC(?<year>\d{4})U(?<upd>\d+)(?<rev>[A-Za-z]?)$"
    $latest = @{}
    foreach ($f in $FileNames) {
        if ($f -imatch $fileRx -and $Matches.ver -eq $min) {
            $prod = $Matches.prod.ToUpper(); $frev = $Matches.rev; $code = $Matches.code
            if ($code -imatch $secRx) {
                $key = '{0:D4}{1:D3}{2}' -f [int]$Matches.year, [int]$Matches.upd, "$($Matches.rev)$frev".ToUpper()
                if (-not $latest.ContainsKey($prod) -or [string]::CompareOrdinal($key, $latest[$prod].Key) -gt 0) {
                    $latest[$prod] = @{ Key = $key; File = $f }
                }
            }
        }
    }
    foreach ($f in $FileNames) {
        if ($f -inotmatch $fileRx) { $f; continue }
        $ver = $Matches.ver; $prod = $Matches.prod.ToUpper(); $code = $Matches.code
        if ($ver -ne $min) { continue }
        if (@($Exclude | Where-Object { $code -ilike $_ -or $f -ilike $_ }).Count -gt 0) { Write-Host "  skip  $f (excluded)"; continue }
        if ($SecurityLatestOnly -and $code -imatch $secRx -and $latest[$prod].File -ine $f) { Write-Host "  skip  $f (superseded by $($latest[$prod].File))"; continue }
        $f
    }
}

$config  = Get-Content $ConfigPath -Raw | ConvertFrom-Json
$version = $config.ConfigData.Version
$manifest = Invoke-RestMethod -Uri $PatchManifestUrl -UseBasicParsing
$versionEntry = $manifest.Product | Where-Object { $_.version -eq $version }
if (-not $versionEntry) { throw "No patches for version $version in patches.json" }

foreach ($component in $ProductNames.Keys) {
    $inst = $config.ConfigData.$component.Installer
    if (-not $inst -or -not $inst.PatchesDir -or $inst.PatchInstallOrder) { continue }
    $filter = if ($inst.PatchFilter) { $inst.PatchFilter } else { $config.ConfigData.PatchFilter }
    if (-not $filter) { continue }

    $patches = $versionEntry.patches | Where-Object {
        @($_.Products.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $ProductNames[$component] -contains $_ }).Count -gt 0
    } | Sort-Object { [datetime]::ParseExact($_.ReleaseDate, 'MM/dd/yyyy', $null) }
    $files = @($patches | ForEach-Object { $_.PatchFiles } | Where-Object { $_ -like '*.msp' } | ForEach-Object { Split-Path $_ -Leaf } | Select-Object -Unique)

    Write-Host "$component $($version):"
    $kept = @(Select-PatchFileNames -FileNames $files -Version $version -SecurityLatestOnly ([bool]$filter.SecurityLatestOnly) -Exclude @($filter.Exclude))
    $kept | ForEach-Object { Write-Host "  keep  $_" }

    if ($kept.Count -eq 0) {
        $inst.PSObject.Properties.Remove('PatchesDir')   # nothing to install -> module skips patching for this component
    } else {
        $inst | Add-Member -NotePropertyName PatchInstallOrder -NotePropertyValue $kept -Force
    }
}
foreach ($component in $ProductNames.Keys) { if ($config.ConfigData.$component.Installer) { $config.ConfigData.$component.Installer.PSObject.Properties.Remove('PatchFilter') } }
$config.ConfigData.PSObject.Properties.Remove('PatchFilter')

if (-not $OutputPath) { $OutputPath = [IO.Path]::ChangeExtension($ConfigPath, '.resolved.json') }
if ($PSCmdlet.ShouldProcess($OutputPath, 'Write resolved config')) {
    $config | ConvertTo-Json -Depth 20 | Set-Content -Path $OutputPath -Encoding UTF8
    Write-Host "Written: $OutputPath"
}
