@echo off
REM Stop the game server: run.ps1 sees this file and does not start it again.
type nul > "%~dp0STOP"
powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name='python.exe'\" | Where-Object { $_.CommandLine -like '*server.main*' -and $_.ExecutablePath -like '%~dp0*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }"
echo Stopped.
