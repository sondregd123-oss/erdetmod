"""Bygger erdetmod-<versjon>.msi med WiX 3.
Bruk: python lag_msi.py <wix-bin-mappe>
"""
import os, re, subprocess, sys, uuid
from xml.sax.saxutils import quoteattr

VERSJON = "1.1.0"
UPGRADE_CODE = "6B0E3F2A-8C51-4D7E-9A43-2F1C7E5D9B10"   # må aldri endres
NS = uuid.UUID("0c7d3a52-5e0f-4f2b-8d0e-6a1b9c3e4f21")
KILDE = "installer/filer"
UT = "erdetmod-%s.msi" % VERSJON
WIX = sys.argv[1]


def wid(prefiks, sti):
    s = re.sub(r"[^A-Za-z0-9_.]", "_", sti)
    s = "%s_%s" % (prefiks, s)
    if len(s) > 70:
        s = "%s_%s" % (prefiks, uuid.uuid5(NS, sti).hex[:24])
    return s


komponenter = []


def mappe(rel, innrykk):
    abs_ = os.path.join(KILDE, rel)
    linjer = []
    filer = sorted(f for f in os.listdir(abs_) if os.path.isfile(os.path.join(abs_, f)))
    under = sorted(d for d in os.listdir(abs_) if os.path.isdir(os.path.join(abs_, d)))
    dir_id = "INSTALLFOLDER" if rel == "" else wid("dir", rel)
    komp_id = wid("cmp", rel or "rot")
    komponenter.append(komp_id)
    p = " " * innrykk
    linjer.append('%s<Component Id="%s" Guid="%s">' % (p, komp_id, str(uuid.uuid5(NS, "komp:" + rel)).upper()))
    linjer.append('%s  <RegistryValue Root="HKCU" Key="Software\\erdetmod\\Komponenter" Name="%s" Type="integer" Value="1" KeyPath="yes"/>' % (p, komp_id))
    linjer.append('%s  <RemoveFolder Id="rm_%s" On="uninstall"/>' % (p, komp_id))
    for f in filer:
        frel = os.path.join(rel, f)
        linjer.append('%s  <File Id="%s" Name=%s Source=%s/>' % (p, wid("fil", frel), quoteattr(f), quoteattr((KILDE + "/" + frel).replace("/", "\\"))))
    linjer.append('%s</Component>' % p)
    for d in under:
        drel = os.path.join(rel, d)
        linjer.append('%s<Directory Id="%s" Name=%s>' % (p, wid("dir", drel), quoteattr(d)))
        linjer.extend(mappe(drel, innrykk + 2))
        linjer.append('%s</Directory>' % p)
    return linjer


innhold = "\n".join(mappe("", 10))
ps = '"[SystemFolder]WindowsPowerShell\\v1.0\\powershell.exe" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "[INSTALLFOLDER]erdetmod.ps1"'

wxs = f'''<?xml version="1.0" encoding="UTF-8"?>
<Wix xmlns="http://schemas.microsoft.com/wix/2006/wi">
  <Product Id="*" Name="erdetmod (Godot Mod Loader for erdetspill)" Language="1044" Codepage="1252"
           Version="{VERSJON}" Manufacturer="erdetmod" UpgradeCode="{UPGRADE_CODE}">
    <Package InstallerVersion="500" Compressed="yes" InstallScope="perUser" InstallPrivileges="limited"
             Description="erdetmod {VERSJON} – modloader og modmeny for erdetspill" Comments="https://gamebanana.com/games/26094"/>
    <MajorUpgrade AllowSameVersionUpgrades="yes" DowngradeErrorMessage="En nyere versjon av erdetmod er allerede installert."/>
    <MediaTemplate EmbedCab="yes"/>

    <Property Id="ARPURLINFOABOUT" Value="https://gamebanana.com/games/26094"/>
    <Property Id="ARPCOMMENTS" Value="Godot Mod Loader 7.0.1 + modmeny for erdetspill"/>
    <Property Id="ARPNOMODIFY" Value="1"/>
    <Property Id="ARPNOREPAIR" Value="1"/>

    <Directory Id="TARGETDIR" Name="SourceDir">
      <Directory Id="LocalAppDataFolder">
        <Directory Id="INSTALLFOLDER" Name="erdetmod">
{innhold}
        </Directory>
      </Directory>
    </Directory>

    <Feature Id="Hoved" Title="erdetmod" Level="1">
{chr(10).join('      <ComponentRef Id="%s"/>' % k for k in komponenter)}
    </Feature>

    <!-- Selve jobben gjøres av erdetmod.ps1 (samme skript som zip-installeringen bruker) -->
    <CustomAction Id="InstallerISpillet" Directory="INSTALLFOLDER" Execute="deferred" Impersonate="yes" Return="check"
                  ExeCommand='{ps} -Msi -UiNivaa [UILevel]'/>
    <CustomAction Id="FjernFraSpillet" Directory="INSTALLFOLDER" Execute="deferred" Impersonate="yes" Return="check"
                  ExeCommand='{ps} -Msi -UiNivaa [UILevel] -Avinstaller'/>
    <InstallExecuteSequence>
      <Custom Action="InstallerISpillet" After="InstallFiles">NOT REMOVE</Custom>
      <Custom Action="FjernFraSpillet" Before="RemoveFiles">REMOVE~="ALL"</Custom>
    </InstallExecuteSequence>
  </Product>
</Wix>
'''

os.makedirs("msi_bygg", exist_ok=True)
with open("msi_bygg/erdetmod.wxs", "w", encoding="utf-8") as f:
    f.write(wxs)
subprocess.run([os.path.join(WIX, "candle.exe"), "-nologo", "-out", "msi_bygg/erdetmod.wixobj", "msi_bygg/erdetmod.wxs"], check=True)
subprocess.run([os.path.join(WIX, "light.exe"), "-nologo", "-sice:ICE91", "-sice:ICE64", "-cultures:nb-NO",
                "-out", UT, "msi_bygg/erdetmod.wixobj"], check=True)
print("Laget", UT, os.path.getsize(UT) // 1024, "KB")
