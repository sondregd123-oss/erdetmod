# erdetmod

Modloader og modmeny for **erdetspill**, bygget på [Godot Mod Loader](https://wiki.godotmodding.com) 7.0.1,
så vanlige GML-mods (som ErdetSpeedrun) virker. Modmenyen henter mods rett fra
[GameBanana](https://gamebanana.com/games/26094).

## Last ned

Gå til **Releases** og last ned én av disse:

- `erdetmod-1.1.0.msi`: dobbeltklikk for å installere. Avinstaller fra spillet eller fra *Innstillinger → Apper* i Windows.
- `erdetmod-installer-1.1.0.zip`: pakk ut og kjør `Installer erdetmod.bat`.

Installeren finner erdetspill selv via Steam. Spillets egne filer (`erdetspill.pck`/`.exe`) blir aldri endret.

## Funksjoner

- **MODS-knapp** på tittelskjermen, eller **F10** hvor som helst i spillet:
  - slå mods PÅ/AV
  - slett mods
  - se etter oppdateringer
  - bla gjennom, søk og installer mods fra GameBanana med ett klikk
- **Innstillinger → Mods**: åpne modmenyen, se credits, eller **avinstaller erdetmod**.
- **ErdetShader** blir lastet ned fra forfatterens GitHub under installeringen.
- Mods kan utvide spillets autoloads (som `GameManager`), fordi GML lastes før dem.
- Etter en spilloppdatering lager modmenyen nødvendige filer på nytt av seg selv.
- `mods_AV.bat` / `mods_PA.bat` i spillmappa slår alle mods av/på.

## Credits

- **ErdetShader**: Monkamon ([Simonkamon11](https://github.com/Simonkamon11)) og ManjaFrons.
  <https://github.com/Simonkamon11/ErdetspillShaderMod>. erdetmod inneholder ikke ErdetShader.
  Installeren laster den ned fra repoet deres.
- **Godot Mod Loader**: [GodotModding](https://github.com/GodotModding/godot-mod-loader) (MIT, se `installer/filer/addons/mod_loader/LICENSE`).
- **ErdetSpeedrun** og de andre modsene på GameBanana: sine respektive forfattere.

## Innhold

| Mappe | Hva |
|---|---|
| `mod_src/mods-unpacked/erdetmod-ModMenu/` | Kildekoden til modmenyen (GML-mod) |
| `installer/` | Zip-installeren: `.bat`-filer + `filer/erdetmod.ps1` og GML |
| `lag_msi.py` | Bygger MSI-en med WiX 3: `python lag_msi.py <wix-bin-mappe>` |

Bygge modmeny-zip-en: zip `mod_src/mods-unpacked` (med mappa `mods-unpacked/` øverst) til
`installer/filer/mods/erdetmod-ModMenu-<versjon>.zip`.

Repoet inneholder ingen filer fra erdetspill. Klasselisten og annet som trengs leses fra
spillets egen `.pck` på brukerens maskin under installeringen.
