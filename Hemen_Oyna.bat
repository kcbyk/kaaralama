@echo off
chcp 65001 >nul
title Karalama - Hemen Oyna (Sunucu + Web Istemci)
for /f "tokens=5" %%a in ('netstat -aon ^| findstr ":3001" ^| findstr "LISTENING"') do taskkill /F /PID %%a >nul 2>&1
start "Karalama Server" cmd /c "cd /d "%~dp0server" && node index.js"
timeout /t 1 /nobreak >nul
start "" "http://localhost:3001"
echo [Karalama] Yeni sunucu baslatildi ve oyun tarayicida acildi: http://localhost:3001
