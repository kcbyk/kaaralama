@echo off
chcp 65001 >nul
title Karalama - Android 120FPS Calistir
start "Karalama Server" cmd /c "cd /d "%~dp0server" && node index.js"
timeout /t 2 /nobreak >nul
cd /d "%~dp0app"
echo [Karalama] Bagli Android cihaza / emulatore yukleniyor (Impeller GPU + 120Hz Aktif)...
flutter run --profile
pause
