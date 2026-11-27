# Sync-Backup.ps1 - started by Task Scheduler "auto-zzz HoYoLAB sync Backup" (evening, default 23:00,
# 5 min before the evening ZZZ backup; time set in the desktop app GameAuto).
# Runs the HoYoLAB sync (same command as the morning job "auto-zzz HoYoLAB sync 2300")
# only when today's ZZZ run has not finished, so the 23:05 backup ZZZ run gets fresh data.
# Uses the day flags of ZZZ-Auto.ps1 in this folder (skip-/done-YYYY-MM-DD.flag).
# Log: C:\ZZZ-Auto\Sync-Backup.log. Keep this file ASCII-only.
param([switch]$DryRun)
$log = Join-Path $PSScriptRoot 'Sync-Backup.log'
function Write-Log([string]$msg) {
    ('{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg) | Out-File -FilePath $log -Append -Encoding ascii
}
$root = 'C:\ZZZ-OneDragon-antece'
$py = "$root\.venv\Scripts\python.exe"
$sync = "$root\tools\planner\hoyolab_sync.py"
$today = (Get-Date).ToString('yyyy-MM-dd')

Write-Log "=== sync backup start (DryRun=$DryRun) ==="
if (Test-Path (Join-Path $PSScriptRoot "skip-$today.flag")) { Write-Log 'ZZZ skip flag for today: not syncing'; exit 0 }
if (Test-Path (Join-Path $PSScriptRoot "done-$today.flag")) { Write-Log "today's ZZZ run already finished: backup sync not needed"; exit 0 }
if (-not ((Test-Path $py) -and (Test-Path $sync))) { Write-Log "ERROR: $py or $sync not found"; exit 1 }
if ($DryRun) { Write-Log "DryRun: would run $py -I $sync"; exit 0 }

Set-Location $root
& $py -I $sync *> $null
$code = $LASTEXITCODE
Write-Log "hoyolab_sync.py exit code $code (details: $root\.log\planner\hoyolab_sync.log)"
exit $code
