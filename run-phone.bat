@echo off
REM Extra args are forwarded to `flutter run`, e.g.  run-phone.bat --release
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-phone.ps1" %*
pause
