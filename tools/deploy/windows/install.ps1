# Sets up the Windows server from this folder, as Administrator; safe to run again.
$Root = $PSScriptRoot
$Python = Join-Path $Root ".venv\Scripts\python.exe"
$Settings = Join-Path $Root "server\config\server.json"
$Task = "OpenPBRP Server"

if (-not (Test-Path $Python)) {
	& python -m venv (Join-Path $Root ".venv")
}
& $Python -m pip install -q --upgrade pip
& $Python -m pip install -q -r (Join-Path $Root "server\requirements.txt")

if (-not (Test-Path $Settings)) {
	Copy-Item (Join-Path $Root "server.production.example.json") $Settings
	"created ${Settings}: check its port and public https address"
}

$action = New-ScheduledTaskAction -Execute "powershell.exe" -WorkingDirectory $Root `
	-Argument "-NoProfile -ExecutionPolicy Bypass -File `"$Root\run.ps1`""
$trigger = New-ScheduledTaskTrigger -AtStartup
$limits = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) `
	-RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName $Task -Action $action -Trigger $trigger -Settings $limits `
	-User "SYSTEM" -RunLevel Highest -Force | Out-Null
$backup = New-ScheduledTaskAction -Execute $Python -WorkingDirectory $Root `
	-Argument "-X utf8 `"$Root\backup.py`""
$nightly = New-ScheduledTaskTrigger -Daily -At "04:00"
Register-ScheduledTask -TaskName "OpenPBRP Backup" -Action $backup -Trigger $nightly `
	-User "SYSTEM" -RunLevel Highest -Force | Out-Null
"installed: start.bat starts the server, stop.bat stops it, logs\server.log has what it said"
"backups: every night at 04:00 into backups\, the last 14 kept"
