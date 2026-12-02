@echo off
setlocal
title Aeneid
set "AENEID_DIR=%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%AENEID_DIR%aeneid.ps1"
endlocal
