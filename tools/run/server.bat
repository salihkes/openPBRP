@echo off
rem Starts the game server from the project root.
cd /d "%~dp0..\.."
.venv\Scripts\python -m server.main %*
