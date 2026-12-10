# PatchFilter – Esri sin patchmetode, men bare siste SEC-patch og uten UN (forslag, Geodata)

## Mål

Behold Esri sin måte å gjøre det på: `DownloadPatches: true` henter patchlisten (`patches.json`) for komponent og `Version`, tester hver patch mot QFE-ID i registeret, og laster ned og installerer de som mangler, i rekkefølge etter utgivelsesdato. To unntak:

1. **Sikkerhetspatcher (`SEC<år>U<n>`)** er kumulative. Bare den nyeste per produkt testes og installeres. Eldre SEC-patcher hoppes over.
2. **Utility Network-patcher (`UN`)** hoppes over helt.

Alle andre patcher (PRRH, PFBE, GC, BVL, FSS, WA, DS-R osv.) håndteres akkurat som i dag.

## JSON

```json
"ConfigData": {
    "Version": "11.5",
    "DownloadPatches": true,
    "SkipPatchInstalls": false,
    "PatchFilter": {
        "SecurityLatestOnly": true,
        "Exclude": [ "UN" ]
    },
    "Server":    { "Installer": { "PatchesDir": "G:\\Install_Folder\\Programvare\\ArcGIS115\\PatcheDir\\Server" } },
    "Portal":    { "Installer": { "PatchesDir": "G:\\Install_Folder\\Programvare\\ArcGIS115\\PatcheDir\\Portal" } },
    "DataStore": { "Installer": { "PatchesDir": "G:\\Install_Folder\\Programvare\\ArcGIS115\\PatcheDir\\DataStore" } }
}
```

| Felt | Virkning |
|---|---|
| `PatchFilter.SecurityLatestOnly` | `true`: bare høyeste `SEC<år>U<n>` + revisjonsbokstav per produkt. Standard `false` (som modulen gjør i dag). |
| `PatchFilter.Exclude` | Patchkoder **eller filnavn** som hoppes over (`-like`, uten hensyn til store/små bokstaver). Kode = feltet mellom produkt og `Patch`: `ArcGIS-115-S-`**`UN`**`-Patch2.msp`. Eksempler: `"UN"`, `"PF*"`, `"ArcGIS-115-S-PRRH-Patch1.msp"`, `"ArcGIS-115-S-PRRH-Patch[1-3].msp"`. |
| `<Komponent>.Installer.PatchFilter` | Overstyrer `ConfigData.PatchFilter` **helt** for den ene komponenten. |
| `PatchInstallOrder` | Uendret. Er den satt, gjelder den foran filteret, som i dag. |
| Uten `PatchFilter` | Modulen oppfører seg nøyaktig som Esri sin 5.2.0. |

Filteret gjelder både med nedlasting (`DownloadPatches: true`) og uten (`false`, filer i `PatchesDir`). Versjonen holdes riktig: med `"Version": "12.1"` vurderes bare `ArcGIS-121-…`.

## Resultat mot dagens `patches.json` (26.11.2026)

| Versjon | Komponent | I dag | Med filter | Hoppes over |
|---|---|---|---|---|
| 11.5 | Server | 20 | 13 | UN-Patch1/2/3, SEC2025U2, SEC2026U1/U2/U3 |
| 11.5 | Portal | 9 | 6 | SEC2026U1 (PatchD), U2, U3 → beholder `SEC2026U4-PatchB` |
| 11.5 | DataStore | 1 | 1 | – (`DS-R`) |
| 11.5 | Web Adaptor IIS | 1 | 1 | – (`WAI-S`) |
| 12.1 | Server | 5 | 4 | SEC2026U3 → beholder AT, CDF, MFPS, `SEC2026U4` |
| 12.1 | Portal | 3 | 1 | SEC2026U2, U3 → beholder `SEC2026U4-PatchB` |
| 12.1 | DataStore | 1 | 1 | – (`DS-RSU`, Relational Store Upgrade) |

## Slik ser filnavnene ut

`ArcGIS-<ver>-<produkt>-<kode>-Patch[<nr>][<rev>].msp`, for eksempel:

- `ArcGIS-115-PFA-SEC2026U4-PatchB.msp`: kode `SEC2026U4`, revisjon `B`. Revisjonsbokstaven står etter `Patch`. `SEC2026U4B` godtas også.
- `ArcGIS-115-S-UN-Patch2.msp`: kode `UN`.
- Filer som ikke følger dette mønsteret (GeoEvent, Workflow Manager, Mapping & Charting) blir ikke filtrert. De håndteres som i dag.

## Endringer i modulen (fork av 5.2.0)

| Fil | Endring |
|---|---|
| `DSCResources/ArcGIS_InstallPatch/ArcGIS_InstallPatch.psm1` | Nye parametre `SecurityPatchLatestOnly` og `ExcludePatchCodes` i Get/Set/Test. Nye funksjoner `Select-ArcGISPatchFileNames` og `Select-ArcGISPatchManifest`. Patchlisten filtreres rett etter `Get-PatchManifestFromESRIDownloads`. Det gjelder både Set (nedlasting og installasjon) og Test, slik at DSC ikke krever eldre SEC- eller UN-patcher. Det samme filteret brukes på filene i `PatchesDir`. |
| `DSCResources/ArcGIS_InstallPatch/ArcGIS_InstallPatch.schema.mof` | `Boolean SecurityPatchLatestOnly`, `String ExcludePatchCodes[]` |
| `Configurations-OnPrem/ArcGISInstall.ps1` | 10 `ArcGIS_InstallPatch`-blokker leser `PatchFilter` (Installer → ConfigData) |
| `Configurations-OnPrem/Upgrades/{Server,Portal,DataStoreUpgradeInstall,WebAdaptor}Upgrade.ps1` | Nye parametre og videreføring (inkl. GeoEvent/WFM) |
| `ArcGIS.psm1` | Argumenter til upgrade-jobbene |
| `ConfigurationSchemas/v5.2.0-geodata.json` | Godtar `PatchFilter`. Esri-skjemaet har `additionalProperties: false`. |

Hele diffen ligger i `patchselection.diff`. Fordi dette er en fork, må endringene legges inn på nytt når Esri gir ut en ny modulversjon. Den endrede modulen må også importeres i Azure Automation.

## Forhåndsvisning uten å endre modulen

`Resolve-ArcGISPatchFilter.ps1 -ConfigPath <fil>.json -WhatIf` henter `patches.json` og viser hvilke patcher som beholdes og hvilke som hoppes over (og hvorfor), med de samme reglene. Uten `-WhatIf` skrives en `*.resolved.json` der `PatchInstallOrder` er fylt ut. Den kan brukes med den uendrede Esri-modulen, men valget gjøres da bare når skriptet kjøres.

## Forbehold

1. Filteret bygger på at SEC-patcher er kumulative. `ArcGIS-115-S-FSS-Patch.msp` (Feature Services Security) er ikke en SEC-patch og blir fortsatt installert, slik som i dag.
2. Når Esri gir ut en ny revisjon (`PatchC`) eller U5, får den ny QFE-ID. Test melder da avvik, og den nye patchen installeres ved neste kjøring.
3. Eldre SEC- eller UN-patcher som allerede er installert, blir **ikke** avinstallert. Modulen har ikke støtte for å fjerne patcher.
4. PowerShell-koden er ikke kjørt. Utvelgelsen er testet i en Python-kopi med samme regex og sortering mot ekte `patches.json`. Test med `-Verbose` på en testnode først. Loggen viser `Skipping … superseded by …` og `Skipping … excluded`.
