# Oppskrift: ArcGIS DSC med Geodata PatchFilter

Denne grenen (`geodata`) er Esri sin ArcGIS PowerShell DSC-modul med ett tillegg: **PatchFilter**. Med det installerer modulen bare den nyeste sikkerhetspatchen (`SEC…`) og hopper over patcher vi ikke vil ha, for eksempel Utility Network (`UN`). Alt annet virker som i Esri sin modul.

| Hva | Hvor |
| --- | --- |
| Kildekode | Dette repoet, grenen `geodata` |
| Ferdig modul | `ArcGIS.zip` under **Releases**, én per tagg `vX.Y.Z-geodata.N` |
| Esri-original | Grenen `master`. Den er alltid lik Esri og skal aldri endres |
| Lokal kopi | `<arbeidsmappe>\arcgisautomation\arcgis-powershell-dsc-main` (se under) |
| Vedlikehold av forken | [VEDLIKEHOLD.md](VEDLIKEHOLD.md) |
| Teknisk beskrivelse | [README-PatchSelection.md](README-PatchSelection.md), [PatchFilter-ArcGIS-DSC-5.2.0.docx](PatchFilter-ArcGIS-DSC-5.2.0.docx) |

Geodata-endringene er noen få commits oppå en Esri-tagg. Bare åtte filer i modulen er endret, og alle andre er Esri sine originaler.

## 1. Hente modulen

Du trenger bare `ArcGIS.zip` for å installere. Du trenger ikke git.

1. Åpne **Releases** i repoet og velg den nyeste `vX.Y.Z-geodata.N`.
2. Last ned `ArcGIS.zip`, og gjerne `ArcGIS.zip.sha256` for kontroll.
3. Øverst i zip-filen ligger mappen `ArcGIS`, med `ArcGIS.psd1`, `ArcGIS.psm1`, `Configurations-*`, `DSCResources` og `Modules`.

`ArcGIS.zip` har samme innhold som `Modules\ArcGIS` i Esri sin `arcgis-powershell-dsc-master.zip`, men med Geodata-filene lagt oppå. Modulversjonen er den samme som hos Esri, for eksempel `5.2.0`, fordi `-ModuleVersion` er hardkodet i Esri sine konfigurasjonsfiler.

## 2. Lokal kopi av repoet (for skript, skjema og vedlikehold)

Bruk samme mappestruktur som resten av teamet:

```powershell
cd <arbeidsmappe>\arcgisautomation
git clone -b geodata https://github.com/grumor/arcgis-powershell-dsc.git arcgis-powershell-dsc-main
cd arcgis-powershell-dsc-main
git config core.autocrlf false
```

Senere oppdaterer du med `git pull` på grenen `geodata`. Endre aldri `master`.

## 3. Installere på maskin og noder

Modulen må ligge på **maskinen som kjører `Invoke-ArcGISConfiguration`** og på **hver målnode**, fordi DSC-ressursene kjører på noden.

1. Finn ut hvor modulen ligger i dag (som administrator):
   ```powershell
   Get-Module ArcGIS -ListAvailable | Select-Object Version, ModuleBase
   ```
   Vanlig er `C:\Program Files\WindowsPowerShell\Modules\ArcGIS\5.2.0` eller `C:\Program Files\WindowsPowerShell\Modules\ArcGIS`.
2. Ta en kopi av den mappen. Kopien skal ligge **utenfor** `Modules`-mappen.
3. Pakk ut `ArcGIS.zip`, og erstatt **innholdet** i `ModuleBase` med innholdet i den utpakkede `ArcGIS`-mappen.
4. Fjern nedlastingsmerket:
   ```powershell
   Get-ChildItem '<ModuleBase>' -Recurse | Unblock-File
   ```
5. Tving DSC til å laste modulen på nytt (eller start noden på nytt):
   ```powershell
   $p = (Get-CimInstance msft_providers | Where-Object { $_.Provider -like 'dsctimer' }).HostProcessIdentifier
   if ($p) { Stop-Process -Id $p -Force }
   ```
6. Kontroller at Geodata-versjonen er på plass. Dette skal gi ett treff:
   ```powershell
   Select-String "<ModuleBase>\DSCResources\ArcGIS_InstallPatch\ArcGIS_InstallPatch.psm1" -Pattern 'FileName -ilike'
   ```

**Azure Automation:** Importer `ArcGIS.zip` som modul. Noder som allerede har samme versjonsnummer, henter ikke ny kode av seg selv, så bytt filene på nodene som beskrevet over.

## 4. Konfigurere PatchFilter i JSON

Legg `PatchFilter` inn én gang under `ConfigData`. Den gjelder for alle komponenter.

```json
"ConfigData": {
    "Version": "11.5",
    "DownloadPatches": true,
    "SkipPatchInstalls": false,
    "PatchFilter": {
        "SecurityLatestOnly": true,
        "Exclude": [ "UN", "PF*", "*PRRH-Patch[1-3].msp", "*-DS-R-Patch*", "*-WAI-*" ]
    },
    "Server":     { "Installer": { "PatchesDir": "G:\\...\\PatcheDir\\Server" } },
    "Portal":     { "Installer": { "PatchesDir": "G:\\...\\PatcheDir\\Portal" } },
    "DataStore":  { "Installer": { "PatchesDir": "G:\\...\\PatcheDir\\DataStore" } },
    "WebAdaptor": { "Installer": { "PatchesDir": "G:\\...\\PatcheDir\\WebAdaptor" } }
}
```

| Felt | Betydning |
| --- | --- |
| `SecurityLatestOnly: true` | Bare den nyeste `SEC<år>U<n>`-patchen per produkt. Den er kumulativ og inneholder de eldre |
| `Exclude` | Patcher som hoppes over. Hvert element sammenlignes med **koden** og med **hele filnavnet** (`-like`, uten hensyn til store og små bokstaver) |
| `<Komponent>.Installer.PatchFilter` | Valgfritt. Erstatter det globale filteret helt for én komponent |
| Uten `PatchFilter` | Modulen oppfører seg nøyaktig som Esri sin |

Koden er feltet mellom produktet og `Patch` i filnavnet: `ArcGIS-115-S-`**`UN`**`-Patch2.msp`. Et mønster som skal treffe en del av filnavnet, må begynne med `*`.

| Exclude-verdi | Hopper over | Virker |
| --- | --- | --- |
| `"UN"` | Alle Utility Network-patcher | Ja |
| `"PF*"` | `PFBE`-patchene. Portal (`PFA`) er produktet, ikke koden, og treffes ikke | Ja |
| `"*PRRH-Patch[1-3].msp"` | PRRH Patch 1–3. Patch 4 installeres | Ja |
| `"*-DS-R-Patch*"` | `ArcGIS-115-DS-R-Patch.msp`. `DS-RSU` på 12.1 beholdes | Ja |
| `"*-WAI-*"` | Web Adaptor IIS-patchen | Ja |
| `"*-DS-*"` | Alle DataStore-patcher, også `DS-RSU` på 12.1 | Fjerner for mye |
| `"PRRH"` | Alle PRRH-patcher, også Patch 4 | Fjerner for mye |
| `"PRRH-Patch1"`, `"DS-*"`, `"WAI-*"` | Ingenting. Mangler `*` foran | Nei |

PRRH-patchene er i praksis kumulative. Hver ny patch tar med rettelsene fra de forrige under «To avoid conflicts», så det holder med den nyeste.

## 5. Forhåndsvise og kjøre

Se alltid hva filteret velger før du kjører mot en server. Skriptet ligger i den lokale kopien (punkt 2) og trenger internettilgang mot `content.esri.com`:

```powershell
cd <arbeidsmappe>\arcgisautomation\arcgis-powershell-dsc-main
.\Geodata\Resolve-ArcGISPatchFilter.ps1 -ConfigPath "<sti>\konfig.json" -WhatIf
```

Når utvalget ser riktig ut, kjører du som vanlig:

```powershell
Invoke-ArcGISConfiguration -ConfigurationParametersFile "<sti>\konfig.json" -Mode InstallLicense -Credential $cred -Verbose
```

| Modus | Bruker filteret |
| --- | --- |
| `Install`, `InstallLicense`, `InstallLicenseConfigure` | Ja, gjennom `ArcGISInstall.ps1` |
| `Upgrade` | Ja, gjennom upgrade-konfigurasjonene |

I `-Verbose`-loggen skal du se `Skipping … superseded by …` for eldre SEC-patcher og `Skipping … excluded (code … or file name …)` for utelatte patcher. Patcher som allerede er installert, blir ikke avinstallert.

Valider JSON mot `ConfigurationSchemas\v5.2.0-geodata.json`. Esri sitt skjema avviser `PatchFilter`.

## 6. Feilsøking

| Symptom | Årsak | Løsning |
| --- | --- | --- |
| `The term '…ps1' is not recognized` | Skriptet kalles uten sti, eller vinduet står i en annen mappe | Bruk `.\skript.ps1` eller full sti med `&`, og sjekk med `Test-Path` |
| `running scripts is disabled` eller `not digitally signed` | Kjøringspolicyen eller nedlastingsmerket stopper skriptet | `Set-ExecutionPolicy -Scope Process Bypass` og `Unblock-File` |
| Filnavnmønster i `Exclude` virker ikke | Gammel kopi av skript eller modul | `git pull`, og sjekk modulen med `Select-String … 'FileName -ilike'` |
| Alle PRRH- eller SEC-patcher lastes fortsatt ned | Noden kjører gammel `ArcGIS_InstallPatch` eller har den i minnet | Bytt modulen og stopp DSC-prosessen (punkt 3.5) |
| Knappen «Compare & pull request» på GitHub | GitHub foreslår å flette `geodata`, ofte inn i Esri sitt repo | Ikke trykk. `geodata` skal leve som egen gren |
| Ingen Release etter en ny tagg | GitHub Actions er slått av i forken | Slå dem på under Settings → Actions, eller lag zip-filen manuelt fra `Modules\ArcGIS` |

Når du ber om hjelp, legg ved `-Verbose`-loggen og JSON-filen (uten passord).
