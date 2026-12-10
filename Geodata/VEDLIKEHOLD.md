# Vedlikehold av Geodata-forken (arcgis-powershell-dsc)

## Oppsett

| Gren / remote | Innhold | Regel |
|---|---|---|
| `upstream` | `https://github.com/Esri/arcgis-powershell-dsc` | Bare lesing |
| `main` | Ren kopi av Esri | Ingen egne commits |
| `geodata` | Esri-taggen + Geodata-commits | Det vi ruller ut |
| Tagger | `v5.2.0-geodata.1`, `v5.2.0-geodata.2`, `v5.3.0-geodata.1` … | Én per utrulling. Bygger `ArcGIS.zip` automatisk |

Geodata-endringene ligger som noen få commits øverst på `geodata`:

1. `ArcGIS_InstallPatch`: PatchFilter-logikken (`.psm1` + `.schema.mof`)
2. `ArcGISInstall.ps1`: sender `PatchFilter` videre (Install/InstallLicense)
3. `ArcGIS.psm1` + `Upgrades\*.ps1`: sender `PatchFilter` videre (Upgrade)
4. `ConfigurationSchemas\v5.2.0-geodata.json`
5. `Geodata\` + `.github\workflows\geodata-release.yml`: dokumentasjon, verktøy og bygging

Se `git log --oneline v5.2.0..geodata`.

## Første gang (engangsjobb)

```powershell
git clone https://github.com/<bruker>/arcgis-powershell-dsc.git
cd arcgis-powershell-dsc
git remote add upstream https://github.com/Esri/arcgis-powershell-dsc.git
git fetch upstream --tags

# Hent Geodata-grenen fra bundelen Claude laget
git fetch C:\sti\til\geodata.bundle geodata:geodata
git checkout geodata
git push -u origin geodata
git tag v5.2.0-geodata.1
git push origin v5.2.0-geodata.1      # GitHub Action bygger ArcGIS.zip som Release
```

## Når Esri gir ut en ny versjon (f.eks. v5.3.0)

Esri tagger versjonene sine (`v5.1.2`, `v5.2.0` …). Bygg alltid på en tagg, ikke på `upstream/main`.

```powershell
git fetch upstream --tags
git checkout main
git merge --ff-only v5.3.0            # main = Esri-versjonen
git push origin main --tags

git checkout geodata
git rebase --onto v5.3.0 v5.2.0 geodata   # flytt Geodata-commitene til ny Esri-versjon
```

Får du konflikter, gjelder de nesten alltid `ArcGIS.psm1`, `ArcGISInstall.ps1` eller `Upgrades\*.ps1`. Endringene våre er bare to ekstra linjer rett etter hver `PatchInstallOrder = …`:

```powershell
SecurityPatchLatestOnly = <...PatchFilter.SecurityLatestOnly...>
ExcludePatchCodes       = <...PatchFilter.Exclude...>
```

Behold Esri sin versjon av filen, og legg de to linjene inn igjen der det trengs. Se `Geodata\patchselection.diff` for eksakt kode. Fortsett deretter med `git add <fil>; git rebase --continue`.

Etter rebasen:

```powershell
.\Geodata\Test-GeodataPatch.ps1          # sjekker at alt PatchFilter-oppsett er på plass
# Oppdater ConfigurationSchemas\v5.3.0-geodata.json hvis Esri har nytt skjema (kopier og legg til PatchFilter)
# Oppdater ModuleVersion-teksten i Geodata\GEODATA-VERSJON.txt
git push origin geodata --force-with-lease
git tag v5.3.0-geodata.1
git push origin v5.3.0-geodata.1
```

## Endringer i Geodata-koden mellom Esri-versjoner

Gjør endringen på `geodata`, commit, og lag en ny tagg med neste nummer: `v5.2.0-geodata.2`.

## Utrulling

1. Last ned `ArcGIS.zip` fra GitHub Release for taggen.
2. Pakk ut innholdet til `C:\Program Files\WindowsPowerShell\Modules\ArcGIS\<versjon>\` på maskinen som kjører `Invoke-ArcGISConfiguration` og på alle målnoder.
3. Start DSC-prosessen på nytt på nodene:
   ```powershell
   $p = (Get-CimInstance msft_providers | Where-Object { $_.Provider -like 'dsctimer' }).HostProcessIdentifier
   if ($p) { Stop-Process -Id $p -Force }
   ```
4. Kontroller: `Select-String "C:\Program Files\WindowsPowerShell\Modules\ArcGIS\*\DSCResources\ArcGIS_InstallPatch\ArcGIS_InstallPatch.psm1" -Pattern 'FileName -ilike'`

`ModuleVersion` er alltid lik Esri sin. Det må være slik, fordi `-ModuleVersion` er hardkodet i `Import-DscResource` i mange filer. Azure Automation og noder som allerede har samme versjonsnummer, henter derfor ikke ny kode av seg selv. Filene må byttes slik det er beskrevet over.

## Regler

- Aldri commit til `main`.
- Aldri commit kundekonfigurasjoner (JSON med passord), lisenser eller installasjonsfiler.
- `ArcGIS.zip` lages av GitHub Action, ikke i repoet.
- Linjeskift håndteres av `.gitattributes` fra Esri. Ikke endre den.
- Vurder å sende PatchFilter til Esri som pull request. Blir den tatt inn, kan Geodata-commitene fjernes.
