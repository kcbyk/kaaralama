@echo off
chcp 65001 >nul
title Karalama - Gercek Zamanli Oyun Sunucusu (Port 3001)
for /f "tokens=5" %%a in ('netstat -aon ^| findstr ":3001" ^| findstr "LISTENING"') do taskkill /F /PID %%a >nul 2>&1
cd /d "%~dp0server"
echo [Karalama] Gercek zamanli WebSocket sunucusu baslatiliyor...
node index.js
pause
