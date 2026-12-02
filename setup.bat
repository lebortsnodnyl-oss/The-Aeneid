@echo off
setlocal EnableExtensions
title Aeneid Setup

rem Set these after creating the public GitHub repository.
set "GITHUB_OWNER=OWNER"
set "GITHUB_REPO=REPOSITORY"
set "GITHUB_BRANCH=main"
set "REPO_BASE=https://raw.githubusercontent.com/%GITHUB_OWNER%/%GITHUB_REPO%/%GITHUB_BRANCH%/Aeneid"
set "SOURCES_API=https://api.github.com/repos/%GITHUB_OWNER%/%GITHUB_REPO%/contents/Aeneid/sources?ref=%GITHUB_BRANCH%"
set "INSTALL_DIR=%LOCALAPPDATA%\Aeneid"
set "STARTUP_DIR=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup"
set "AENEID_REPO_BASE=%REPO_BASE%"
set "AENEID_INSTALL_DIR=%INSTALL_DIR%"
set "AENEID_SOURCES_API=%SOURCES_API%"

if "%GITHUB_OWNER%"=="OWNER" (
  echo Configure GITHUB_OWNER, GITHUB_REPO, and GITHUB_BRANCH in setup.bat before publishing.
  exit /b 1
)
if "%GITHUB_REPO%"=="REPOSITORY" (
  echo Configure GITHUB_OWNER, GITHUB_REPO, and GITHUB_BRANCH in setup.bat before publishing.
  exit /b 1
)

echo Downloading Aeneid to "%INSTALL_DIR%"...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Stop'; $base=$env:AENEID_REPO_BASE; $dest=$env:AENEID_INSTALL_DIR; New-Item -ItemType Directory -Force -Path (Join-Path $dest 'sources') ^| Out-Null; foreach ($name in @('resume.bat','aeneid.ps1','savedata.json')) { Invoke-WebRequest -UseBasicParsing -Uri ($base+'/'+$name) -OutFile (Join-Path $dest $name) }; $items=@(Invoke-RestMethod -UseBasicParsing -Headers @{'User-Agent'='Aeneid-Setup'} -Uri $env:AENEID_SOURCES_API); $videos=@($items | Where-Object { $_.type -eq 'file' -and $_.name -match '\.(mp4|webm|ogv)$' }); if ($videos.Count -ne 1) { throw 'The repo sources folder must contain exactly one supported video file.' }; Invoke-WebRequest -UseBasicParsing -Uri $videos[0].download_url -OutFile (Join-Path (Join-Path $dest 'sources') $videos[0].name)"
if errorlevel 1 (
  echo Download failed. Check the GitHub URL and your internet connection.
  exit /b 1
)

copy /Y "%INSTALL_DIR%\resume.bat" "%STARTUP_DIR%\Aeneid_resume.bat" >nul
if errorlevel 1 (
  echo Could not add Aeneid to this user's Startup folder.
  exit /b 1
)

echo Download complete. Starting the video now.
call "%INSTALL_DIR%\resume.bat"
endlocal
