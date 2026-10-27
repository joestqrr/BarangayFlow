@echo off
title BarangayFlow - Cloudflare Tunnel
set CLOUDFLARED="C:\Program Files (x86)\cloudflared\cloudflared.exe"

echo ============================================================
echo  BarangayFlow - Cloudflare Quick Tunnel
echo ============================================================
echo.
echo  Public URL --^> http://localhost:5000  (the backend)
echo.
echo  BEFORE THIS: start the backend in another window:
echo      cd /d "%~dp0backend" ^&^& python app.py
echo.
echo  Copy the https://....trycloudflare.com URL printed below,
echo  then paste it into the app's sign-in server control
echo  (or pass it as --dart-define=API_BASE_URL=...).
echo.
echo  Press Ctrl+C in this window to STOP the tunnel.
echo ============================================================
echo.

%CLOUDFLARED% tunnel --url http://localhost:5000

echo.
echo Tunnel stopped.
pause
