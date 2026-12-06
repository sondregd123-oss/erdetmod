@echo off
if exist "%~dp0override.cfg.av" (
  ren "%~dp0override.cfg.av" override.cfg
  echo Mods er slatt PA igjen.
) else (
  echo Mods er allerede pa.
)
pause
