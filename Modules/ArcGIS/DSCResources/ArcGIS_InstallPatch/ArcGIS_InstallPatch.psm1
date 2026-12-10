$modulePath = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'Modules'

# Import the ArcGIS Common Modules
Import-Module -Name (Join-Path -Path $modulePath `
        -ChildPath (Join-Path -Path 'ArcGIS.Common' `
            -ChildPath 'ArcGIS.Common.psm1'))

<#
    .SYNOPSIS
        Installs a given component of the ArcGIS Enterprise Stack.
    .PARAMETER Ensure
        Indicates if the Component is to be installed or uninstalled if not present. Take the values Present or Absent. 
        - "Present" ensures that component is installed, if not already installed. 
        - "Absent" ensures that component is uninstalled or removed, if installed.
    .PARAMETER Name
        Name of ArcGIS Enterprise Component to be installed.
    .PARAMETER DownloadPatches
        Download patches from Esri patch downloads endpoint
    .PARAMETER PatchesDir
        Path to Installer for patches for the Component - Can be a Physical Location or Network Share Address.
    .PARAMETER PatchInstallOrder
        Array of Patch Installer file names to specify the Installation order of Patch and the patches to install
    .PARAMETER SecurityPatchLatestOnly
        (Geodata) When true, only the newest cumulative security patch (ArcGIS-<ver>-<prod>-SEC<yyyy>U<n>-Patch[<rev>].msp)
        is tested/downloaded/installed. Older SEC patches are ignored. All other patches are handled as before.
    .PARAMETER ExcludePatchCodes
        (Geodata) Patch codes or file names to skip. Each entry is matched (-like, case-insensitive) against
        the code segment AND the whole file name: "UN" skips ArcGIS-115-S-UN-Patch2.msp,
        "ArcGIS-115-S-PRRH-Patch1.msp" skips exactly that file, "ArcGIS-115-S-PRRH-Patch[1-3].msp" skips 1-3.
    .PARAMETER Version
        Version of the Component being Installed.
#>

function Get-TargetResource
{
	[CmdletBinding()]
	[OutputType([System.Collections.Hashtable])]
	param
	(
		[parameter(Mandatory = $true)]
		[System.String]
		$Name,

        [parameter(Mandatory = $false)]
		[System.Boolean]
		$DownloadPatches = $False,

		[parameter(Mandatory = $true)]
		[System.String]
		$PatchesDir,

        [parameter(Mandatory = $false)]
		[System.Array]
		$PatchInstallOrder,

        [parameter(Mandatory = $false)]
		[System.Boolean]
		$SecurityPatchLatestOnly = $False,

        [parameter(Mandatory = $false)]
		[System.Array]
		$ExcludePatchCodes,

		[parameter(Mandatory = $true)]
		[System.String]
        $Version,

        [parameter(Mandatory = $false)]
		[System.String]
		$ProductId,

		[ValidateSet("Present","Absent")]
		[System.String]
		$Ensure
	)

	@{}
}

function Set-TargetResource
{
	[CmdletBinding()]
	param
	(
        [parameter(Mandatory = $true)]
		[System.String]
		$Name,

        [parameter(Mandatory = $false)]
		[System.Boolean]
		$DownloadPatches = $False,

		[parameter(Mandatory = $true)]
		[System.String]
		$PatchesDir,

        [parameter(Mandatory = $false)]
		[System.Array]
		$PatchInstallOrder,

        [parameter(Mandatory = $false)]
		[System.Boolean]
		$SecurityPatchLatestOnly = $False,

        [parameter(Mandatory = $false)]
		[System.Array]
		$ExcludePatchCodes,

		[parameter(Mandatory = $true)]
		[System.String]
        $Version,

        [parameter(Mandatory = $false)]
		[System.String]
		$ProductId,

		[ValidateSet("Present","Absent")]
		[System.String]
		$Ensure
	)

    if($Ensure -eq 'Present') {
        if($DownloadPatches){
            if(-not(Test-Path $PatchesDir) -and -not($PatchesDir.StartsWith('\'))){
                Write-Verbose "Creating Directory $PatchesDir"
                New-Item $PatchesDir -ItemType directory
            }	
            $PatchManifest = Get-PatchManifestFromESRIDownloads -ProductName $Name -Version $Version
            $PatchManifest = Select-ArcGISPatchManifest -PatchManifest $PatchManifest -Version $Version -PatchInstallOrder $PatchInstallOrder -SecurityPatchLatestOnly $SecurityPatchLatestOnly -ExcludePatchCodes $ExcludePatchCodes -Verbose
            if($PatchInstallOrder.Count -eq 0) {
                foreach($Patch in $PatchManifest.GetEnumerator()){
                    Invoke-TestDownloadInstallPatch -Patch $Patch.Value -PatchesDir $PatchesDir -Verbose 
                }
            }else{
				foreach($PatchFileName in $PatchInstallOrder){
					if($PatchManifest.Contains($PatchFileName.ToLower())){
                        Invoke-TestDownloadInstallPatch -Patch $PatchManifest[$PatchFileName.ToLower()] -PatchesDir $PatchesDir -Verbose 
                    }
                }
            }
        }else{
            if($PatchInstallOrder.Length -eq 0){
                $PatchInstallOrder = ( Get-ChildItem $PatchesDir | Sort-Object { $_.CreationTime } ).FullName
                if($SecurityPatchLatestOnly -or $ExcludePatchCodes.Count -gt 0){
                    $KeptPatchNames = Select-ArcGISPatchFileNames -FileNames @($PatchInstallOrder | ForEach-Object { Split-Path $_ -Leaf }) -Version $Version -SecurityPatchLatestOnly $SecurityPatchLatestOnly -ExcludePatchCodes $ExcludePatchCodes -Verbose
                    $PatchInstallOrder = @($PatchInstallOrder | Where-Object { $KeptPatchNames -icontains (Split-Path $_ -Leaf) })
                }
            }

            foreach($Patch in $PatchInstallOrder) {
                $PatchFileName = Split-Path $Patch -leaf
                if ($PatchFileName -like "*.msp") {
                    $PatchLocation = (Join-Path $PatchesDir $PatchFileName)
                    Write-Verbose "Checking Patch File at $($PatchLocation)"
                    $QFEId = Get-QFEId -PatchLocation $PatchLocation # Extract the QFE-ID from the *.msp
                    if (Test-PatchInstalled -QFEId $QFEId) {
                        Write-Verbose "Patch File at $($PatchLocation) with QFE Id $QFEId installed"
                    }else{
                        Write-Verbose "Patch File at $($PatchLocation) with QFE Id $QFEId not installed"
                        if(Install-Patch -mspPath $PatchLocation -Verbose){
                            Write-Verbose "Installation was successful for patch file at $($PatchLocation) with QFE Id $QFEId"
                        }else{
                            Write-Verbose "Installation failed for patch file at $($PatchLocation) with QFE Id $QFEId not installed"
                        }
                    }
                }
            }
        }
    }
    elseif($Ensure -eq 'Absent') {
        #Uninstall Patch not implemented
    }
}

function Invoke-TestDownloadInstallPatch
{
    param
	(
        $Patch,

        [System.String]
        $PatchesDir
    )

    $QFEId = $Patch.QFE_ID
    if(Test-PatchInstalled -QFEId $QFEId){
        Write-Verbose "Patch with QFE Id $QFEId installed."
    }else{
        Write-Verbose "Patch with QFE Id $QFEId not installed"
        $PatchLocation = Join-Path $PatchesDir $Patch.FileName
        try {
            Write-Verbose "Downloading Patch $($Patch.Name) with QFE Id $QFEId"
            Get-RemoteFile -RemoteFileUrl $Patch.PatchFileUrl -DestinationFilePath $PatchLocation -Verbose
        }
        catch {
            throw "Error downloading remote file. Error - $_"
        }
        if(Install-Patch -mspPath $PatchLocation -Verbose){
            Write-Verbose "Installation was successful for patch file at $($PatchLocation) with QFE Id $QFEId"
        }else{
            Write-Verbose "Installation failed for patch file at $($PatchLocation) with QFE Id $QFEId not installed"
        }
    }
}

function Test-TargetResource
{
	[CmdletBinding()]
	[OutputType([System.Boolean])]
	param
	(
        [parameter(Mandatory = $true)]
		[System.String]
		$Name,

        [parameter(Mandatory = $false)]
		[System.Boolean]
		$DownloadPatches = $False,

		[parameter(Mandatory = $true)]
		[System.String]
		$PatchesDir,

        [parameter(Mandatory = $false)]
		[System.Array]
		$PatchInstallOrder,

        [parameter(Mandatory = $false)]
		[System.Boolean]
		$SecurityPatchLatestOnly = $False,

        [parameter(Mandatory = $false)]
		[System.Array]
		$ExcludePatchCodes,

		[parameter(Mandatory = $true)]
		[System.String]
        $Version,

        [parameter(Mandatory = $false)]
		[System.String]
		$ProductId,

		[ValidateSet("Present","Absent")]
		[System.String]
		$Ensure
	)

    $result = $false
    if(-not($ProductId)){
        $FullProductName = Get-ArcGISProductName -Name $Name -Version $Version
        $InstallObject = (Get-ArcGISProductDetails -ProductName $FullProductName)
        if($Name -ieq 'WebAdaptorIIS'){
            if($InstallObject.Length -gt 1){
                Write-Verbose "Multiple Instances of Web Adaptor are already installed - $($InstallObject.Version)"
            }
            foreach($wa in $InstallObject){
                $result = Test-Install -Name $Name -Version $Version -ProductId $wa.IdentifyingNumber.TrimStart("{").TrimEnd("}") -Verbose
                if($result -ieq $True){
                    Write-Verbose "Found Web Adaptor Installed for Version $Version"
                    break
                }else{
                    $result = $False
                }
            }
        }else{
            Write-Verbose "Installed Version $($InstallObject.Version)"
            $result = Test-Install -Name $Name -Version $Version
        }
    }else{
        $result = Test-Install -Name $Name -ProductId $ProductId
    }

    if($result){
        if($DownloadPatches){
            $PatchManifest = Get-PatchManifestFromESRIDownloads -ProductName $Name -Version $Version
            $PatchManifest = Select-ArcGISPatchManifest -PatchManifest $PatchManifest -Version $Version -PatchInstallOrder $PatchInstallOrder -SecurityPatchLatestOnly $SecurityPatchLatestOnly -ExcludePatchCodes $ExcludePatchCodes -Verbose
            if($PatchInstallOrder.Count -eq 0) {
                foreach($Patch in $PatchManifest.GetEnumerator()){
                    $QFEId = $Patch.Value.QFE_ID
                    if(Test-PatchInstalled -QFEId $QFEId){
                        Write-Verbose "Patch with QFE Id $QFEId installed"
                    }else{
                        Write-Verbose "Patch with QFE Id $QFEId not installed"
                        $result = $false
                        break;
                    }
                }
            }else{
                foreach($PatchFileName in $PatchInstallOrder){
                    if($PatchManifest.Contains($PatchFileName.ToLower())){
                        $Patch = $PatchManifest[$PatchFileName.ToLower()]
						$QFEId = $Patch.QFE_ID
                        if(Test-PatchInstalled -QFEId $QFEId){
                            Write-Verbose "Patch with QFE Id $QFEId installed"
                        }else{
                            Write-Verbose "Patch with QFE Id $QFEId not installed"
                            $result = $false
                            break;
                        }
                    }
                }
            }
        }else{
            if($PatchInstallOrder.Length -eq 0){
                $PatchInstallOrder = ( Get-ChildItem $PatchesDir | Sort-Object { $_.CreationTime } ).FullName
                if($SecurityPatchLatestOnly -or $ExcludePatchCodes.Count -gt 0){
                    $KeptPatchNames = Select-ArcGISPatchFileNames -FileNames @($PatchInstallOrder | ForEach-Object { Split-Path $_ -Leaf }) -Version $Version -SecurityPatchLatestOnly $SecurityPatchLatestOnly -ExcludePatchCodes $ExcludePatchCodes -Verbose
                    $PatchInstallOrder = @($PatchInstallOrder | Where-Object { $KeptPatchNames -icontains (Split-Path $_ -Leaf) })
                }
            }

            foreach($Patch in $PatchInstallOrder) {
                $PatchFileName = Split-Path $Patch -leaf
                if ($PatchFileName -like "*.msp") {
                    $PatchLocation = (Join-Path $PatchesDir $PatchFileName)
                    Write-Verbose "Checking Patch File at $($PatchLocation)"
                    $QFEId = Get-QFEId -PatchLocation $PatchLocation # Extract the QFE-ID from the *.msp
                    if (Test-PatchInstalled -QFEId $QFEId) {
                        Write-Verbose "Patch File at $($PatchLocation) with QFE Id $QFEId installed"
                    }else{
                        Write-Verbose "Patch File at $($PatchLocation) with QFE Id $QFEId not installed"
                        $result = $false
                        break;
                    }
                }
            }
        }
    }

    if($Ensure -ieq 'Present') {
	    $result   
    }
    elseif($Ensure -ieq 'Absent') {        
        (-not($result))
    }
}

function Get-PatchManifestFromESRIDownloads
{
    param(
        [System.String]
        $ProductName,

        [System.String]
        $Version        
    )

    #TODO - Tackle multiple patches for a installer
    $ProductNameArray = @()
    if($ProductName -ieq "DataStore"){
        $ProductNameArray += "ArcGIS Data Store"
    }elseif($ProductName -ieq "Portal"){
        $ProductNameArray += "Portal for ArcGIS"
    }elseif($ProductName -ieq "Server"){
        $ProductNameArray += "ArcGIS Server"
    }elseif($ProductName -ieq "WebAdaptorIIS"){
        $ProductNameArray += "ArcGIS Web Adaptor (IIS)"
    }elseif($ProductName -ieq "WebAdaptorJava"){
        $ProductNameArray += "ArcGIS Web Adaptor (Java Platform)"
    }elseif($ProductName -ieq "WorkflowManagerServer"){
        $ProductNameArray += "ArcGIS Workflow Manager Server"
    }elseif($ProductName -ieq "MissionServer"){
        $ProductNameArray += "ArcGIS Mission Server"
    }elseif($ProductName -ieq "VideoServer"){
        $ProductNameArray += "ArcGIS Video Server"
    }elseif($ProductName -ieq "NotebookServer"){
        $ProductNameArray += "ArcGIS Notebook Server"
    }elseif($ProductName -ieq "GeoEvent"){
        $ProductNameArray += "ArcGIS GeoEvent Server"
        $ProductNameArray += "GeoEvent"
   }elseif($ProductName -ieq "DataPipelinesServer"){
        $ProductNameArray += "ArcGIS Data Pipelines Server"
    }elseif($ProductName -ieq "VelocityServer"){
        $ProductNameArray += "ArcGIS Velocity for ArcGIS Enterprise"
    }

    $MinifiedVersion = $Version.Replace(".","")
    $PatchNotificationToolUrl = "https://content.esri.com/patch_notification/patches.json"
    $AllPatches = Invoke-ArcGISWebRequest -Url $PatchNotificationToolUrl -Referer $null -HttpFormParameters @{} -HttpMethod "GET"
	$ParsedPatchesObject = [ordered]@{}
	$AllPatchesForVersion = ($AllPatches.Product | Where-Object { $_.Version -ieq $Version })
	if($null -ne $AllPatchesForVersion){
        $PatchesForProduct = $AllPatchesForVersion.patches | Where-Object { @(Compare-Object -ReferenceObject ($_.Products.Split(",") | % { $_.Trim() }) -DifferenceObject $ProductNameArray -IncludeEqual -excludedifferent).count -gt 0 }
		if($null -ne $PatchesForProduct){
			$PatchesForProductSorted = $PatchesForProduct | Sort-Object {[System.DateTime]::ParseExact($_.ReleaseDate, "MM/dd/yyyy", $null)}
			foreach($Patch in $PatchesForProductSorted){
                Write-Verbose "Processing Patch $($Patch.Name)"
				if($Patch.PatchFiles.Length -gt 0){
					try{ 
						foreach($PatchFileUrl in $Patch.PatchFiles){
							if($PatchFileUrl.Contains(".msp") -and $PatchFileUrl.Contains($MinifiedVersion)){
								$PatchFileName = Split-Path "$(($PatchFileUrl -split ".msp")[0]).msp" -leaf
                                $ParsedPatchesObject[$PatchFileName.ToLower()] = @{
									"Name" = $Patch.name
									"FileName" = $PatchFileName
									"QFE_ID" = $Patch.QFE_ID
									"ReleaseDate" = $Patch.ReleaseDate
									"PatchFileUrl" = $PatchFileUrl
									"Critical" = $Patch.Critical
									#"SHA256sum" = ($Patch.SHA256sums | Where-Object { $_.StartsWith($PatchFileName)} | Select-Object -First 1 ).Split(':')[1]
								}
							}
						}
					}catch{
						Write-Verbose "$($Patch.Name) $_"
						throw $_
					}
				}
			}
		}
	}
    return $ParsedPatchesObject
}

<#
    Geodata: filters a list of patch file names (order is kept).
    Esri naming (patches.json, Nov 2026):  ArcGIS-<ver>-<prod>-<code>-Patch[<n>][<rev>].msp
        ArcGIS-115-PFA-SEC2026U4-PatchB.msp   code SEC2026U4, revision B
        ArcGIS-115-S-SEC2026U4-Patch.msp      code SEC2026U4
        ArcGIS-115-S-UN-Patch2.msp            code UN
    Rules
      - Files of the form ArcGIS-<other version>-... are dropped (guards against the URL Contains("115") match).
      - Code or file name in ExcludePatchCodes (case-insensitive, -like) -> dropped.
      - SecurityPatchLatestOnly: SEC<yyyy>U<n>[rev] -> only the highest year/update/revision per product is kept.
        The revision letter may follow U<n> (SEC2026U4B) or Patch (PatchB).
      - Everything else, including files that do not follow the ArcGIS-<ver>- pattern (GeoEvent, WFM, ...), is kept.
#>
function Select-ArcGISPatchFileNames
{
    [CmdletBinding()]
    [OutputType([System.String[]])]
    param
    (
        [System.String[]]
        $FileNames,

        [parameter(Mandatory = $true)]
        [System.String]
        $Version,

        [System.Boolean]
        $SecurityPatchLatestOnly = $False,

        [System.Array]
        $ExcludePatchCodes
    )

    $MinifiedVersion = $Version.Replace(".","")
    $FileRegex = "^ArcGIS-(?<ver>\d+)-(?<prod>[A-Za-z]+)-(?<code>[^-]+)-Patch\w*?(?<rev>[A-Za-z]?)\.msp$"
    $SecRegex  = "^SEC(?<year>\d{4})U(?<upd>\d+)(?<rev>[A-Za-z]?)$"

    # 1. Newest security patch per product
    $LatestSec = @{}
    if($SecurityPatchLatestOnly){
        foreach($FileName in $FileNames){
            if($FileName -imatch $FileRegex -and $Matches['ver'] -eq $MinifiedVersion){
                $Product = $Matches['prod'].ToUpper()
                $FileRev = $Matches['rev']
                $Code    = $Matches['code']
                if($Code -imatch $SecRegex){
                    $Key = '{0:D4}{1:D3}{2}' -f [int]$Matches['year'], [int]$Matches['upd'], "$($Matches['rev'])$FileRev".ToUpper()
                    if(-not $LatestSec.ContainsKey($Product) -or [string]::CompareOrdinal($Key, $LatestSec[$Product].Key) -gt 0){
                        $LatestSec[$Product] = @{ Key = $Key; FileName = $FileName }
                    }
                }
            }
        }
        foreach($Entry in $LatestSec.GetEnumerator()){
            Write-Verbose "Latest security patch for $($Entry.Key) $($Version): $($Entry.Value.FileName)"
        }
    }

    # 2. Filter, keep original order
    $Kept = @()
    foreach($FileName in $FileNames){
        if($FileName -inotmatch $FileRegex){
            $Kept += $FileName      # unknown naming - leave to module default behaviour
            continue
        }
        $FileVersion = $Matches['ver']
        $Product     = $Matches['prod'].ToUpper()
        $Code        = $Matches['code']

        if($FileVersion -ne $MinifiedVersion){
            Write-Verbose "Skipping $FileName - not for version $Version"
            continue
        }
        if(@($ExcludePatchCodes | Where-Object { $Code -ilike $_ -or $FileName -ilike $_ }).Count -gt 0){
            Write-Verbose "Skipping $FileName - excluded (code '$Code' or file name in ExcludePatchCodes)"
            continue
        }
        if($SecurityPatchLatestOnly -and $Code -imatch $SecRegex -and $LatestSec[$Product].FileName -ine $FileName){
            Write-Verbose "Skipping $FileName - superseded by $($LatestSec[$Product].FileName)"
            continue
        }
        $Kept += $FileName
    }
    return [System.String[]]$Kept
}

<#
    Geodata: applies Select-ArcGISPatchFileNames to the ordered manifest from Get-PatchManifestFromESRIDownloads.
    Not applied when PatchInstallOrder is set (explicit list always wins) or when no filter is configured.
#>
function Select-ArcGISPatchManifest
{
    [CmdletBinding()]
    param
    (
        $PatchManifest,

        [System.String]
        $Version,

        [System.Array]
        $PatchInstallOrder,

        [System.Boolean]
        $SecurityPatchLatestOnly = $False,

        [System.Array]
        $ExcludePatchCodes
    )

    if($PatchInstallOrder.Count -gt 0 -or (-not $SecurityPatchLatestOnly -and $ExcludePatchCodes.Count -eq 0)){
        return $PatchManifest
    }

    $KeptNames = Select-ArcGISPatchFileNames -FileNames @($PatchManifest.Values | ForEach-Object { $_.FileName }) -Version $Version -SecurityPatchLatestOnly $SecurityPatchLatestOnly -ExcludePatchCodes $ExcludePatchCodes

    $Filtered = [ordered]@{}
    foreach($Entry in $PatchManifest.GetEnumerator()){
        if($KeptNames -icontains $Entry.Value.FileName){
            $Filtered[$Entry.Key] = $Entry.Value
        }
    }
    return $Filtered
}

#TODO - Logic is flawed. doesn't cover all products, use product name, patch name and version. Needs optimizations
function Test-PatchInstalled 
{ 
    [OutputType([System.Boolean])]
    Param(
        [System.String]
        $QFEId
    )
    
    $RegPaths = @(
       "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*" ,
        "HKLM:\SOFTWARE\ESRI\Portal for ArcGIS\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\ArcGIS Data Store\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\ArcGIS Notebook Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Mission Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Video Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\Server10.9\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\Server11.0\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\Server11.1\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\Server11.2\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\Server11.3\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\Server11.4\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\Server11.5\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\Server12.0\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\Server12.1\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\Server12.2\Updates\*" ,
        "HKLM:\SOFTWARE\ESRI\GeoEvent10.9\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\GeoEvent11.0\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\GeoEvent11.1\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\GeoEvent11.2\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\GeoEvent11.3\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\GeoEvent11.4\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\GeoEvent11.5\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\GeoEvent12.0\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\GeoEvent12.1\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\GeoEvent12.2\Server\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGISPro\Updates\*" ,
        "HKLM:\SOFTWARE\WOW6432Node\ESRI\ArcGIS Web Adaptor (IIS) 10.9.1\Updates\*",
        "HKLM:\SOFTWARE\WOW6432Node\ESRI\ArcGIS Web Adaptor (IIS) 11.0\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Web Adaptor (IIS) 11.1\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Web Adaptor (IIS) 11.2\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Web Adaptor (IIS) 11.3\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Web Adaptor (IIS) 11.4\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Web Adaptor (IIS) 11.5\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Web Adaptor (IIS) 12.0\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Web Adaptor (IIS) 12.1\Updates\*",
        "HKLM:\SOFTWARE\ESRI\ArcGIS Web Adaptor (IIS) 12.2\Updates\*"
    )
    
    foreach($RegPath in $RegPaths){
        if(Test-Path -PathType Container -Path $RegPath){
            #  Search the Registry path for all 'QFE_ID' Objects
            $Reg_QFE_IDs = Get-ItemProperty $RegPath | Sort-Object -Property QFE_ID | Select-Object QFE_ID
            foreach($Reg_QFE_ID in $Reg_QFE_IDs){
                if(-not([string]::IsNullOrEmpty($Reg_QFE_ID.QFE_ID))){
                    Write-Verbose -Message "Comparing QFE ID $QFEId against ID $($Reg_QFE_ID.QFE_ID)"
                    $QFEIdsArray = ($Reg_QFE_ID.QFE_ID.Split(",") | % { $_.Trim() }) 
                    if($QFEIdsArray -iContains $QFEId)
                    {
                        # The patch is installed, skip further processing
                        Write-Verbose -Message "Patch with QFE Id $QFEId already installed"
                        return $true
                    }
                }
            }
        }
    }
    return $false
}

function Install-Patch
{
    [OutputType([System.Boolean])]
	param
    (
        [System.String]
        $mspPath
    )

    if(Test-Path $mspPath){
        $arguments = "/update "+ '"' + $mspPath +'"' + " /quiet"
        Write-Verbose $arguments
        try {
            $PatchInstallProc = Start-Process -FilePath msiexec.exe -ArgumentList $Arguments -Wait -Verbose -PassThru
            if($PatchInstallProc.ExitCode -ne 0){
                Write-Verbose "Error while installing patch :- exited with status code $($PatchInstallProc.ExitCode)"
                return $false
            }else{
                Write-Verbose "Patch Installation successful."
                return $true
            }
        } catch {
            Write-Verbose "Error in Install-Patch :-$_"
            return $false
        }
    }else{
        Write-Verbose "Patch '$mspPath' path doesn't exist"
        return $false
    }
}

# http://www.andreasnick.com/85-reading-out-an-msp-product-code-with-powershell.html
# Get a Patch Code from an Microsoft Installer Patch MSP (Andreas Nick 2015)
function Get-QFEId
{
    param (
        [System.String]
        $PatchLocation
    )
    if(-not(Test-Path $PatchLocation)){
        throw "Patch File $PatchLocation is not accessible"
    }
    try{
        $wi = New-Object -com WindowsInstaller.Installer
        $mspdb = $wi.GetType().InvokeMember("OpenDatabase", "InvokeMethod", $Null, $wi, $($PatchLocation, 32))
        $su = $mspdb.GetType().InvokeMember("SummaryInformation", "GetProperty", $Null, $mspdb, $Null)
        #$pc = $su.GetType().InvokeMember("PropertyCount", "GetProperty", $Null, $su, $Null)
        [string] $qfeID = $su.GetType().InvokeMember("Property", "GetProperty", $Null, $su, 3)
        return $qfeID
    }
    catch
    {
        throw "Unable to extract the QFE-ID from the Patch file at location $PatchLocation - $($_.Exception.Message)"
    }
}

Export-ModuleMember -Function *-TargetResource