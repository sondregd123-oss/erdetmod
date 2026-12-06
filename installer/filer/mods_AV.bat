@echo off
if exist "%~dp0override.cfg" (
  ren "%~dp0override.cfg" override.cfg.av
  echo Mods er slatt AV. Spillet starter na uten Godot Mod Loader.
) else (
  echo Mods er allerede av.
)
pause
