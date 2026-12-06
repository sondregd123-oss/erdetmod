# erdetmod – installerer/avinstallerer Godot Mod Loader + modmeny i erdetspill.
# Brukes via «Installer erdetmod.bat» og «Avinstaller erdetmod.bat».
param(
    [switch]$Avinstaller,
    [string]$Spillmappe = "",
    [switch]$Stille,
    [switch]$Msi,     # kjøres fra MSI-installeringen: ingen spørsmål, bare feilmeldinger
    [int]$UiNivaa = 5, # MSI sitt UILevel – 2 eller lavere betyr stille installering
    [int]$VentPaa = 0,  # PID: vent til denne prosessen (spillet) er avsluttet
    [switch]$FraSpillet # startet fra «Avinstaller erdetmod»-knappen i spillet
)

$ErrorActionPreference = "Stop"
$VERSJON = "1.1.0"
# ErdetShader av Monkamon (Simonkamon11) og ManjaFrons – lastes ned fra forfatterens GitHub
$SHADER_URL = "https://github.com/Simonkamon11/ErdetspillShaderMod/raw/main/releases/ErdetShader-1.3.5.zip"
$STEAM_APP_ID = "4887360"
$Her = Split-Path -Parent $MyInvocation.MyCommand.Path
Add-Type -AssemblyName System.Windows.Forms

function Melding([string]$tekst, [string]$tittel = "erdetmod", $ikon = "Information") {
    Write-Host $tekst
    if (-not $Stille -and $UiNivaa -gt 2) {
        [void][System.Windows.Forms.MessageBox]::Show($tekst, $tittel, "OK", $ikon)
    }
}

function Sporsmal([string]$tekst) {
    if ($Stille -or $Msi -or $FraSpillet) { return $true }
    $svar = [System.Windows.Forms.MessageBox]::Show($tekst, "erdetmod", "YesNo", "Question")
    return $svar -eq "Yes"
}

# ---------------------------------------------------------------- finn spillet

function Finn-Spillmappe {
    $kandidater = @()
    $steam = $null
    foreach ($nokkel in @("HKCU:\Software\Valve\Steam", "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam", "HKLM:\SOFTWARE\Valve\Steam")) {
        try {
            $p = Get-ItemProperty -Path $nokkel -ErrorAction Stop
            if ($p.SteamPath) { $steam = $p.SteamPath; break }
            if ($p.InstallPath) { $steam = $p.InstallPath; break }
        } catch {}
    }
    if ($steam) {
        $steam = $steam -replace "/", "\"
        $kandidater += $steam
        $vdf = Join-Path $steam "steamapps\libraryfolders.vdf"
        if (Test-Path $vdf) {
            foreach ($linje in Get-Content $vdf) {
                if ($linje -match '"path"\s+"(.+)"') {
                    $kandidater += ($Matches[1] -replace "\\\\", "\")
                }
            }
        }
    }
    $kandidater += "C:\Program Files (x86)\Steam"
    foreach ($bibliotek in ($kandidater | Select-Object -Unique)) {
        $acf = Join-Path $bibliotek "steamapps\appmanifest_$STEAM_APP_ID.acf"
        $mappe = Join-Path $bibliotek "steamapps\common\erdetspill"
        if (Test-Path $acf) {
            foreach ($linje in Get-Content $acf) {
                if ($linje -match '"installdir"\s+"(.+)"') {
                    $mappe = Join-Path $bibliotek ("steamapps\common\" + $Matches[1])
                }
            }
        }
        if (Test-Path (Join-Path $mappe "erdetspill.pck")) { return $mappe }
    }
    return $null
}

function Velg-Spillmappe {
    if ($Stille -or $Msi) { return $null }
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = "Fant ikke erdetspill automatisk. Velg mappa der erdetspill.exe ligger."
    if ($dlg.ShowDialog() -eq "OK") { return $dlg.SelectedPath }
    return $null
}

# ---------------------------------------------------------------- les spillets .pck

function Les-PckFiler([string]$pck, [string[]]$onsket) {
    $ut = @{}
    $fs = [System.IO.File]::OpenRead($pck)
    $r = New-Object System.IO.BinaryReader($fs)
    try {
        $magi = [System.Text.Encoding]::ASCII.GetString($r.ReadBytes(4))
        if ($magi -ne "GDPC") { throw "erdetspill.pck er ikke en Godot-pakke." }
        $versjon = $r.ReadUInt32(); [void]$r.ReadUInt32(); [void]$r.ReadUInt32(); [void]$r.ReadUInt32()
        $flagg = 0; $base = [UInt64]0; $katalog = $null
        if ($versjon -ge 2) { $flagg = $r.ReadUInt32(); $base = $r.ReadUInt64() }
        if ($versjon -ge 3) { $katalog = $r.ReadUInt64() }
        [void]$r.ReadBytes(64)
        if ($flagg -band 1) { throw "erdetspill.pck er kryptert – erdetmod støtter ikke denne versjonen av spillet." }
        if ($null -ne $katalog) { [void]$fs.Seek([Int64]$katalog, "Begin") }
        $antall = $r.ReadUInt32()
        $poster = @{}
        for ($i = 0; $i -lt $antall; $i++) {
            $lengde = $r.ReadUInt32()
            $sti = [System.Text.Encoding]::UTF8.GetString($r.ReadBytes($lengde)).TrimEnd([char]0)
            $offset = $r.ReadUInt64(); $storrelse = $r.ReadUInt64()
            [void]$r.ReadBytes(16)
            if ($versjon -ge 2) { [void]$r.ReadUInt32() }
            $sti = $sti -replace "^res://", ""
            $poster[$sti] = @($offset, $storrelse)
        }
        foreach ($navn in $onsket) {
            if ($poster.ContainsKey($navn)) {
                [void]$fs.Seek([Int64]($base + $poster[$navn][0]), "Begin")
                $ut[$navn] = $r.ReadBytes([int]$poster[$navn][1])
            }
        }
    } finally {
        $r.Close(); $fs.Close()
    }
    return $ut
}

# Lager <spill>/godot/ (prosjektdata som override.cfg peker Godot til).
function Lag-Prosjektdata([string]$spill) {
    $filer = Les-PckFiler (Join-Path $spill "erdetspill.pck") @(".godot/global_script_class_cache.cfg", ".godot/uid_cache.bin", ".godot/extension_list.cfg")
    if (-not $filer.ContainsKey(".godot/global_script_class_cache.cfg")) { throw "Fant ikke klasselisten i erdetspill.pck." }
    $godot = Join-Path $spill "godot"
    New-Item -ItemType Directory -Force -Path $godot | Out-Null
    foreach ($navn in @(".godot/uid_cache.bin", ".godot/extension_list.cfg")) {
        if ($filer.ContainsKey($navn)) {
            [System.IO.File]::WriteAllBytes((Join-Path $godot ($navn -replace "^\.godot/", "")), $filer[$navn])
        }
    }
    # Slå sammen GML sine klasser med spillets
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $spillTekst = $utf8.GetString($filer[".godot/global_script_class_cache.cfg"]).Trim()
    $mlTekst = [System.IO.File]::ReadAllText((Join-Path $spill "addons\mod_loader\setup\global_script_class_cache_mod_loader.cfg"), $utf8).Trim()
    $spillListe = $spillTekst.Substring($spillTekst.IndexOf("[") + 1, $spillTekst.LastIndexOf("]") - $spillTekst.IndexOf("[") - 1).Trim()
    $mlListe = $mlTekst.Substring($mlTekst.IndexOf("([") + 2, $mlTekst.LastIndexOf("])") - $mlTekst.IndexOf("([") - 2).Trim()
    # Godot 4.6 krever is_abstract/is_tool, som GML sin liste mangler
    $mlListe = $mlListe.Replace("`"icon`": `"`",", "`"icon`": `"`",`n`"is_abstract`": false,`n`"is_tool`": false,")
    $samlet = "list=[" + $mlListe + ", " + $spillListe + "]`n"
    [System.IO.File]::WriteAllText((Join-Path $godot "global_script_class_cache.cfg"), $samlet, $utf8)
}

# Leser autoload-lista fra spillets project.binary (ECFG).
function Les-Autoloads([byte[]]$data) {
    $liste = New-Object System.Collections.Generic.List[object]
    $ms = New-Object System.IO.MemoryStream(,$data)
    $r = New-Object System.IO.BinaryReader($ms)
    if ([System.Text.Encoding]::ASCII.GetString($r.ReadBytes(4)) -ne "ECFG") { throw "Ukjent project.binary." }
    $antall = $r.ReadUInt32()
    for ($i = 0; $i -lt $antall; $i++) {
        $nokkel = [System.Text.Encoding]::UTF8.GetString($r.ReadBytes([int]$r.ReadUInt32()))
        $verdi = $r.ReadBytes([int]$r.ReadUInt32())
        if ($nokkel.StartsWith("autoload/") -and [BitConverter]::ToUInt32($verdi, 0) -eq 4) {
            $lengde = [BitConverter]::ToUInt32($verdi, 4)
            $liste.Add(@($nokkel.Substring(9), [System.Text.Encoding]::UTF8.GetString($verdi, 8, $lengde)))
        }
    }
    return ,$liste
}

# override.cfg: GML må lastes FØR spillets autoloads for at mods skal kunne utvide dem
# (f.eks. GameManager). Derfor fjernes spillets autoloads og legges til igjen etter GML.
function Lag-Override([string]$spill) {
    $filer = Les-PckFiler (Join-Path $spill "erdetspill.pck") @("project.binary")
    $autoloads = @()
    if ($filer.ContainsKey("project.binary")) { $autoloads = Les-Autoloads $filer["project.binary"] }
    $l = New-Object System.Collections.Generic.List[string]
    $l.Add("; erdetmod: laster Godot Mod Loader (https://wiki.godotmodding.com) i erdetspill.")
    $l.Add("; Slett denne fila (eller kjør mods_AV.bat) for å starte spillet uten mods.")
    $l.Add("")
    $l.Add("[application]")
    $l.Add("")
    $l.Add("config/use_hidden_project_data_directory=false")
    $l.Add("run/is_loader_set_up=true")
    $l.Add("run/is_loader_setup_applied=true")
    $l.Add("")
    $l.Add("[autoload]")
    $l.Add("")
    foreach ($a in $autoloads) { $l.Add("$($a[0])=null") }
    $l.Add('ModLoaderStore="*res://addons/mod_loader/mod_loader_store.gd"')
    $l.Add('ModLoader="*res://addons/mod_loader/mod_loader.gd"')
    foreach ($a in $autoloads) { $l.Add("$($a[0])=`"$($a[1])`"") }
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path $spill "override.cfg"), ($l -join "`n") + "`n", $utf8)
}

function Finn-MsiProdukter {
    $ut = @()
    foreach ($r in @("HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall",
                     "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall",
                     "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall")) {
        $ut += @(Get-ChildItem $r -ErrorAction SilentlyContinue | Get-ItemProperty -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -like "erdetmod (*" -and $_.PSChildName -like "{*}" } | ForEach-Object { $_.PSChildName })
    }
    return @($ut | Select-Object -Unique)
}

function Sjekk-SkriveTilgang([string]$spill) {
    $test = Join-Path $spill ".erdetmod_test"
    try {
        [System.IO.File]::WriteAllText($test, "x")
        Remove-Item $test -Force
        return $true
    } catch { return $false }
}

# ---------------------------------------------------------------- hovedprogram

try {
    if ($Spillmappe -eq "") { $Spillmappe = Finn-Spillmappe }
    if (-not $Spillmappe) { $Spillmappe = Velg-Spillmappe }
    if (-not $Spillmappe -or -not (Test-Path (Join-Path $Spillmappe "erdetspill.pck"))) {
        if ($Avinstaller -and $Msi) { exit 0 }   # ingenting å rydde
        Melding "Fant ikke erdetspill. Installer spillet fra Steam først, eller velg mappa der erdetspill.exe ligger." "erdetmod" "Error"
        exit 1
    }
    Write-Host "Spillmappe: $Spillmappe"

    if ($VentPaa -gt 0) {
        try { Wait-Process -Id $VentPaa -Timeout 60 -ErrorAction SilentlyContinue } catch {}
        Start-Sleep -Milliseconds 500
    }

    # Avinstaller utenfor MSI, men erdetmod er installert med MSI: la Windows fjerne den først
    if ($Avinstaller -and -not $Msi) {
        $produkter = @(Finn-MsiProdukter)
        if ($produkter.Count -gt 0 -and -not (Sporsmal "Fjerne erdetmod fra erdetspill?")) { exit 0 }
        foreach ($produkt in $produkter) {
            $p = Start-Process "msiexec.exe" -ArgumentList "/x $produkt /qn" -Wait -PassThru
            if ($p.ExitCode -ne 0 -and $p.ExitCode -ne 1605) { throw "Windows Installer feilet (kode $($p.ExitCode))." }
        }
    }

    if (Get-Process -Name "erdetspill" -ErrorAction SilentlyContinue) {
        Melding "erdetspill kjører. Lukk spillet og prøv igjen." "erdetmod" "Warning"
        exit 1
    }

    if (-not (Sjekk-SkriveTilgang $Spillmappe)) {
        if (-not $Stille -and -not $Msi) {
            # Prøv igjen som administrator
            $argumenter = "-NoProfile -ExecutionPolicy Bypass -File `"$($MyInvocation.MyCommand.Path)`" -Spillmappe `"$Spillmappe`""
            if ($Avinstaller) { $argumenter += " -Avinstaller" }
            Start-Process powershell -Verb RunAs -ArgumentList $argumenter
            exit 0
        }
        throw "Har ikke skrivetilgang til $Spillmappe"
    }

    $modsMappe = Join-Path $Spillmappe "mods"

    if ($Avinstaller) {
        if (-not (Sporsmal "Fjerne erdetmod (Godot Mod Loader og modmenyen) fra erdetspill?`n`nModsene dine i mods-mappa blir liggende.")) { exit 0 }
        foreach ($f in @("override.cfg", "override.cfg.av", "mods_AV.bat", "mods_PA.bat", "LESMEG.txt")) {
            $p = Join-Path $Spillmappe $f
            if (Test-Path $p) { Remove-Item $p -Force }
        }
        foreach ($d in @("godot", "addons\mod_loader", "addons\JSON_Schema_Validator")) {
            $p = Join-Path $Spillmappe $d
            if (Test-Path $p) { Remove-Item $p -Recurse -Force }
        }
        $addons = Join-Path $Spillmappe "addons"
        if ((Test-Path $addons) -and -not (Get-ChildItem $addons -Force)) { Remove-Item $addons -Force }
        if (Test-Path $modsMappe) {
            Get-ChildItem $modsMappe -Filter "erdetmod-ModMenu-*.zip" | Remove-Item -Force
            $merke = Join-Path $modsMappe ".erdetshader_fra_erdetmod"
            if (Test-Path $merke) {
                Get-ChildItem $modsMappe -Filter "ErdetShader-*.zip" | Remove-Item -Force
                Remove-Item $merke -Force
            }
            if (-not (Get-ChildItem $modsMappe -Force)) { Remove-Item $modsMappe -Force }
        }
        if ($FraSpillet) {
            Melding "erdetmod er fjernet. erdetspill starter nå uten mods."
            Start-Process "steam://rungameid/$STEAM_APP_ID"
        } elseif (-not $Msi) { Melding "erdetmod er fjernet. erdetspill starter nå som vanlig." }
        exit 0
    }

    # --- installer ---
    Write-Host "Kopierer Godot Mod Loader..."
    foreach ($d in @("addons\mod_loader", "addons\JSON_Schema_Validator")) {
        $p = Join-Path $Spillmappe $d
        if (Test-Path $p) { Remove-Item $p -Recurse -Force }
    }
    New-Item -ItemType Directory -Force -Path (Join-Path $Spillmappe "addons") | Out-Null
    Copy-Item (Join-Path $Her "addons\*") (Join-Path $Spillmappe "addons") -Recurse -Force

    Write-Host "Kopierer modmenyen..."
    New-Item -ItemType Directory -Force -Path $modsMappe | Out-Null
    Get-ChildItem $modsMappe -Filter "erdetmod-ModMenu-*.zip" | Remove-Item -Force
    Copy-Item (Join-Path $Her "mods\*.zip") $modsMappe -Force
    foreach ($f in @("mods_AV.bat", "mods_PA.bat", "LESMEG.txt")) {
        Copy-Item (Join-Path $Her $f) $Spillmappe -Force
    }

    # ErdetShader av Monkamon (Simonkamon11) og ManjaFrons – hentes fra forfatterens GitHub
    if (-not (Get-ChildItem $modsMappe -Filter "ErdetShader-*.zip")) {
        Write-Host "Laster ned ErdetShader av Monkamon og ManjaFrons..."
        $mal = Join-Path $modsMappe ($SHADER_URL.Split("/")[-1])
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest -Uri $SHADER_URL -OutFile "$mal.part" -UseBasicParsing -TimeoutSec 60
            Move-Item "$mal.part" $mal -Force
            [System.IO.File]::WriteAllText((Join-Path $modsMappe ".erdetshader_fra_erdetmod"), $SHADER_URL)
        } catch {
            Write-Host "Kunne ikke laste ned ErdetShader: $($_.Exception.Message)"
            Remove-Item "$mal.part" -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Host "Leser klasselisten fra erdetspill.pck..."
    Lag-Prosjektdata $Spillmappe
    # kopi brukes av «Avinstaller erdetmod»-knappen i spillet
    Copy-Item $MyInvocation.MyCommand.Path (Join-Path $Spillmappe "godot\erdetmod.ps1") -Force

    $av = Join-Path $Spillmappe "override.cfg.av"
    if (Test-Path $av) { Remove-Item $av -Force }
    Lag-Override $Spillmappe

    Write-Host "Ferdig!"
    if ($Msi) {
        Melding "erdetmod $VERSJON er installert i erdetspill!`n`nTrykk MODS på tittelskjermen eller F10 i spillet for å åpne modmenyen.`n`nAvinstaller i spillet (Innstillinger -> Mods) eller via Innstillinger -> Apper i Windows."
        exit 0
    }
    if (Sporsmal "erdetmod $VERSJON er installert!`n`nTrykk MODS på tittelskjermen eller F10 i spillet for å åpne modmenyen.`n`nVil du starte erdetspill nå?") {
        if (-not $Stille) { Start-Process "steam://rungameid/$STEAM_APP_ID" }
    }
    exit 0
} catch {
    Melding ("Noe gikk galt:`n`n" + $_.Exception.Message) "erdetmod" "Error"
    exit 1
}
