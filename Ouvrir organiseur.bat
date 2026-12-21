@echo off
rem Ouvre l'organiseur via un petit serveur local (http://localhost:8000) au lieu de file://,
rem pour que les notifications et les jaquettes de vinyles fonctionnent.
rem Toujours le meme port : les donnees du navigateur sont liees a l'adresse exacte (port compris).
cd /d "%~dp0"
powershell -NoProfile -Command "if(Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue){exit 0}else{exit 1}"
if errorlevel 1 (
  start "Organiseur - serveur local (fermer pour arreter)" /min py -m http.server 8000 --bind 127.0.0.1
  ping -n 3 127.0.0.1 >nul
)
rem Chrome de preference (navigateur habituel ; le navigateur par defaut de Windows peut etre Edge)
set "CHROME=%ProgramFiles%\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME%" set "CHROME=%LocalAppData%\Google\Chrome\Application\chrome.exe"
if exist "%CHROME%" (
  start "" "%CHROME%" "http://localhost:8000/organiseur.html"
) else (
  start "" "http://localhost:8000/organiseur.html"
)