# Vedlikehold av Geodata-forken (arcgis-powershell-dsc)

Denne siden er for den som vedlikeholder forken. Skal du bare installere og bruke modulen, se [OPPSKRIFT.md](OPPSKRIFT.md).

## Oppsett

| Gren / remote | Innhold | Regel |
|---|---|---|
| `upstream` | `https://github.com/Esri/arcgis-powershell-dsc` | Bare lesing |
| `master` | Ren kopi av Esri | Ingen egne commits |
| `geodata` | Esri-taggen + Geodata-commits | Det vi ruller ut |
| Tagger | `v5.2.0-geodata.1`, `v5.2.0-geodata.2`, `v5.3.0-geodata.1` … | Én per utrulling. Bygger `ArcGIS.zip` automatisk |

Geodata-endringene ligger som noen få commits øverst på `geodata`:

1. `ArcGIS_InstallPatch`: PatchFilter-logikken (`.psm1` + `.schema.mof`)
2. `ArcGISInstall.ps1`: sender `PatchFilter` videre (Install/InstallLicense)
3. `ArcGIS.psm1` + `Upgrades\*.ps1`: sender `PatchFilter` videre (Upgrade)
4. `ConfigurationSchemas\v5.2.0-geodata.json`
5. `Geodata\`, `.github\README.md`, `.github\workflows\geodata-release.yml`: dokumentasjon, verktøy og bygging

Se `git log --oneline v5.2.0..geodata`.

## Lokal kopi for vedlikehold

Samme mappestruktur som i [OPPSKRIFT.md](OPPSKRIFT.md), med Esri lagt til som `upstream`:

```powershell
cd <arbeidsmappe>\arcgisautomation
git clone -b geodata https://github.com/grumor/arcgis-powershell-dsc.git arcgis-powershell-dsc-main
cd arcgis-powershell-dsc-main
git config core.autocrlf false
git remote add upstream https://github.com/Esri/arcgis-powershell-dsc.git
git fetch upstream --tags
git branch --track master origin/master
```

## Når Esri gir ut en ny versjon (f.eks. v5.3.0)

Esri tagger versjonene sine (`v5.1.2`, `v5.2.0` …). Bygg alltid på en tagg, ikke på `upstream/main`.

```powershell
git fetch upstream --tags
git checkout master
git merge --ff-only v5.3.0                 # master = Esri-versjonen ("Sync fork" på GitHub gjør det samme)
git push origin master --tags

git checkout geodata
git rebase --onto v5.3.0 v5.2.0 geodata    # flytt Geodata-commitene til ny Esri-versjon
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
# Nytt Esri-skjema? Kopier det til ConfigurationSchemas\vX.Y.Z-geodata.json og legg til PatchFilter
# Oppdater Geodata\GEODATA-VERSJON.txt
git push origin geodata --force-with-lease
git tag v5.3.0-geodata.1
git push origin v5.3.0-geodata.1
```

GitHub Action (`.github\workflows\geodata-release.yml`) kjører `Test-GeodataPatch.ps1`, bygger `ArcGIS.zip` og legger den under Releases.

Si fra til kollegaene om at det finnes en ny Release, og at de må kjøre `git pull` i den lokale kopien.

## Endringer i Geodata-koden mellom Esri-versjoner

Gjør endringen på `geodata`, commit, og lag en ny tagg med neste nummer: `v5.2.0-geodata.2`.

## Regler

- Aldri commit til `master`.
- Aldri commit kundekonfigurasjoner (JSON med passord), lisenser eller installasjonsfiler.
- `ArcGIS.zip` lages av GitHub Action, ikke i repoet.
- Linjeskift håndteres av `.gitattributes` fra Esri. Ikke endre den.
- Trykk ikke «Compare & pull request» for `geodata` på GitHub. Den foreslår ofte å sende endringene til Esri.
- Vurder å sende PatchFilter til Esri som en bevisst pull request, med bare kodecommitene. Blir den tatt inn, kan Geodata-commitene fjernes.

## Tips

Sett `geodata` som standardgren i forken (Settings → General → Default branch). Da kloner kollegaene riktig gren automatisk, og forsiden viser Geodata-startsiden (`.github\README.md`) i stedet for Esri sin README.
