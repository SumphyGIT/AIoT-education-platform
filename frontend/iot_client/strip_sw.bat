@echo off
REM Post-build: strip Flutter service worker from flutter_bootstrap.js
REM Run this from Windows CMD after "flutter build web"
set "BOOTSTRAP=E:\AIoT_platform\frontend\flutter_web\flutter_bootstrap.js"
if not exist "%BOOTSTRAP%" (
    echo flutter_bootstrap.js not found, skip.
    exit /b 0
)
powershell -NoProfile -Command "$c=Get-Content '%BOOTSTRAP%' -Raw; $c=$c -replace '(?s)_flutter\.loader\.load\(\{.*?\}\);?\s*$','_flutter.loader.load({});'; Set-Content '%BOOTSTRAP%' -Value $c -NoNewline"
echo Service worker stripped
