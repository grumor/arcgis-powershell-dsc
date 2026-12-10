# ArcGIS PowerShell DSC – Geodata

Dette er Geodata sin fork av [Esri/arcgis-powershell-dsc](https://github.com/Esri/arcgis-powershell-dsc). Grenen `geodata` er Esri sin modul med **PatchFilter**. Med det installerer modulen bare den nyeste sikkerhetspatchen og hopper over patcher vi ikke vil ha, for eksempel Utility Network.

| Jeg vil … | Gå til |
| --- | --- |
| Installere modulen | **Releases** → siste `vX.Y.Z-geodata.N` → `ArcGIS.zip`, og [Geodata/OPPSKRIFT.md](../Geodata/OPPSKRIFT.md) |
| Sette opp `PatchFilter` i JSON | [Geodata/OPPSKRIFT.md](../Geodata/OPPSKRIFT.md#4-konfigurere-patchfilter-i-json) |
| Se hvilke patcher som blir valgt | `Geodata\Resolve-ArcGISPatchFilter.ps1 -WhatIf` |
| Forstå endringene i koden | [Geodata/README-PatchSelection.md](../Geodata/README-PatchSelection.md) |
| Oppdatere forken når Esri gir ut ny versjon | [Geodata/VEDLIKEHOLD.md](../Geodata/VEDLIKEHOLD.md) |

Lokal kopi (samme mappestruktur for alle):

```powershell
cd <arbeidsmappe>\arcgisautomation
git clone -b geodata https://github.com/grumor/arcgis-powershell-dsc.git arcgis-powershell-dsc-main
```

Esri sin originale README ligger i [README.md](../README.md). Grenen `master` er alltid en ren kopi av Esri.
