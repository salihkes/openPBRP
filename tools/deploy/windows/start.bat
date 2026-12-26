@echo off
REM Start the game server through its scheduled task.
schtasks /run /tn "OpenPBRP Server"
