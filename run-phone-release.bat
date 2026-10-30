@echo off
REM Release build for the phone — use this one to judge the cold-start splash
REM or to demo. A debug build (plain run-phone.bat) pays JIT and shader
REM warm-up on the first frame, which holds the OS launch screen up far longer.
REM
REM First run compiles in release and takes a couple of minutes; after that it
REM is cached. No hot reload in release — edit code with run-phone.bat.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-phone.ps1" --release
pause
