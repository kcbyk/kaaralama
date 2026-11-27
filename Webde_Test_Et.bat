@echo off
chcp 65001 >nul
title CizBil - Web & Sunucu Hizli Test
start "CizBil Server" cmd /c "cd /d "%~dp0server" && node index.js"
timeout /t 2 /nobreak >nul
cd /d "%~dp0app"
echo [CizBil] Tarayicida aciliyor (Iki sekme acarak karsilikli deneyebilirsin!)...
flutter run -d chrome
pause
