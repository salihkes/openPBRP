# Keeps the game server running: starts it, and starts it again if it exits, until STOP appears.
$Root = $PSScriptRoot
$Python = Join-Path $Root ".venv\Scripts\python.exe"
$Stop = Join-Path $Root "STOP"
$Log = Join-Path $Root "logs\server.log"
$Pause = 5
$LogLimit = 20MB
$LogsKept = 3

New-Item -ItemType Directory -Force (Join-Path $Root "logs") | Out-Null
Remove-Item $Stop -ErrorAction SilentlyContinue
Set-Location $Root
# Each start of the server begins a new log once the last one has grown large.
function Rotate-Log {
	if (-not (Test-Path $Log) -or (Get-Item $Log).Length -lt $LogLimit) { return }
	for ($n = $LogsKept - 1; $n -ge 1; $n--) {
		if (Test-Path "$Log.$n") { Move-Item -Force "$Log.$n" "$Log.$($n + 1)" }
	}
	Move-Item -Force $Log "$Log.1"
}

while (-not (Test-Path $Stop)) {
	Rotate-Log
	# Through cmd so the log stays plain UTF-8 (PowerShell 5 redirection writes UTF-16).
	cmd /c "`"$Python`" -X utf8 -m server.main >> `"$Log`" 2>&1"
	Start-Sleep -Seconds $Pause
}
Remove-Item $Stop -ErrorAction SilentlyContinue
