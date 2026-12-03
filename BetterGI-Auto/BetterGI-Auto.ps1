# BetterGI-Auto.ps1 - started by Task Scheduler (times and -RunMinutes are set in the desktop app
# GameAuto, C:\GameAuto\GameAuto.ps1, which registers these jobs via C:\GameAuto\Apply-Schedule.ps1):
#   "BetterGI OneDragon Morning"  normal run (default 08:00)
#   "BetterGI OneDragon Backup"   evening run with -Backup (default 22:30), only if today's run did not finish
# If a ZZZ run is still going (ZZZ scheduled first), waits for it to finish first.
# Starts BetterGI one-dragon (selected config), lets it run for $RunMinutes minutes,
# then closes BetterGI and the Genshin client. Log: C:\BetterGI-Auto\BetterGI-Auto.log
# Flags in this folder (old ones are deleted automatically):
#   skip-YYYY-MM-DD.flag  skip that day completely (one-dragon was run by hand)
#   done-YYYY-MM-DD.flag  written after a run in which one-dragon started at least one task
#                         (checked in BetterGI's own log); makes the evening backup skip
# Keep this file ASCII-only (Windows PowerShell 5.1 misreads UTF-8 without BOM).
param(
  [int]$RunMinutes = 30,
  [switch]$Backup,
  [switch]$DryRun
)
$ErrorActionPreference = 'Continue'
$log = Join-Path $PSScriptRoot 'BetterGI-Auto.log'
function Write-Log([string]$msg) {
  ('{0} {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $msg) | Out-File -FilePath $log -Append -Encoding ascii
}
$exe = 'C:\Program Files\BetterGI\BetterGI.exe'
$stopNames = 'BetterGI', 'GenshinImpact', 'YuanShen'

Write-Log "=== start: run $RunMinutes min (Backup=$Backup DryRun=$DryRun) ==="

$today = (Get-Date).ToString('yyyy-MM-dd')
foreach ($kind in 'skip', 'done') {
  Get-ChildItem -Path $PSScriptRoot -Filter "$kind-*.flag" -ErrorAction SilentlyContinue |
    Where-Object { $_.BaseName -lt "$kind-$today" } | Remove-Item -Force -ErrorAction SilentlyContinue
}
$skipFlag = Join-Path $PSScriptRoot "skip-$today.flag"
$doneFlag = Join-Path $PSScriptRoot "done-$today.flag"

if (Test-Path $skipFlag) {
  Write-Log "skip flag found ($skipFlag): not running today"
  Write-Log "=== end (skipped) ==="
  return
}
if ($Backup -and (Test-Path $doneFlag)) {
  Write-Log "backup run: today's run already finished ($doneFlag), nothing to do"
  Write-Log "=== end (skipped) ==="
  return
}
# The lock screen (LogonUI) blocks all input to the game, so a run would only fail.
if (Get-Process -Name LogonUI -ErrorAction SilentlyContinue) {
  Write-Log "screen is locked (LogonUI running): BetterGI cannot control the game, not running now"
  Write-Log "=== end (locked) ==="
  return
}

# ZZZ first, then Genshin: if a ZZZ run is still going, wait for it (at most $ZzzWaitMax min),
# so the two games never run at the same time. Genshin then still gets its full $RunMinutes.
# ZZZ-Auto.ps1 closes ZZZ after at most 180 min, so this wait ends by then.
$zzzTasks = 'ZZZ OneDragon Daily 2330', 'ZZZ OneDragon Backup'
function Test-ZzzRunning {
  foreach ($n in $zzzTasks) { if ((Get-ScheduledTask -TaskName $n -ErrorAction SilentlyContinue).State -eq 'Running') { return $true } }
  $false
}
$ZzzWaitMax = 190
if (Test-ZzzRunning) {
  Write-Log "ZZZ is still running: waiting for it to finish (at most $ZzzWaitMax min)"
  $giveUp = (Get-Date).AddMinutes($ZzzWaitMax)
  while ((Test-ZzzRunning) -and ((Get-Date) -lt $giveUp)) { if ($DryRun) { break }; Start-Sleep -Seconds 30 }
  if (Test-ZzzRunning) { Write-Log "WARNING: ZZZ still running after $ZzzWaitMax min, starting BetterGI anyway" } else { Write-Log 'ZZZ finished, starting BetterGI now' }
}

if ($DryRun) {
  Write-Log "DryRun: would run '$exe startOneDragon', wait $RunMinutes min, stop: $($stopNames -join ', '), then write $doneFlag"
  foreach ($n in $stopNames) { Get-Process -Name $n -ErrorAction SilentlyContinue | ForEach-Object { Write-Log "DryRun: currently running $($_.ProcessName) pid $($_.Id)" } }
  Write-Log "=== end (dry run) ==="
  return
}

# Did one-dragon actually run tasks? BetterGI writes "<one-dragon> task run: x/N" to its daily log
# (log\better-genshin-impactYYYYMMDD.log) for each task it starts. If the game never reaches the
# main screen (seen with the monitor switched off), no task starts, and the run must not count as done.
$bgiLogDir = Join-Path (Split-Path $exe) 'log'
function Get-BgiLogPath([datetime]$d) { Join-Path $bgiLogDir ('better-genshin-impact' + $d.ToString('yyyyMMdd') + '.log') }
$runStart = Get-Date
$bgiLogStart = 0L
$p = Get-BgiLogPath $runStart
if (Test-Path $p) { $bgiLogStart = (Get-Item $p).Length }
$taskPattern = '\u4e00\u6761\u9f99\u4efb\u52a1\u6267\u884c: (\d+)/(\d+)'
function Read-LogFrom([string]$path, [long]$offset) {
  if (-not (Test-Path $path)) { return '' }
  try {
    $fs = [System.IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
      if ($offset -gt $fs.Length) { $offset = 0 }
      [void]$fs.Seek($offset, 'Begin')
      $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)
      $sr.ReadToEnd()
    } finally { $fs.Dispose() }
  } catch { '' }
}
# Returns the last "x/N" task line of this run, or $null when no task started.
function Get-LastTaskRun {
  $text = Read-LogFrom (Get-BgiLogPath $runStart) $bgiLogStart
  $now = Get-Date
  if ($now.Date -ne $runStart.Date) { $text += Read-LogFrom (Get-BgiLogPath $now) 0 }
  $m = [regex]::Matches($text, $taskPattern)
  if ($m.Count -eq 0) { return $null }
  $m[$m.Count - 1].Groups[1].Value + '/' + $m[$m.Count - 1].Groups[2].Value
}
# Number of monitors Windows sees as on (0 = switched off / disconnected; -1 = could not tell).
function Get-ActiveMonitorCount {
  try { @(Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBasicDisplayParams -ErrorAction Stop | Where-Object { $_.Active }).Count }
  catch { if ($_.Exception.Message -match 'Not supported' -or "$($_.Exception.NativeErrorCode)" -eq 'NotSupported') { 0 } else { -1 } }
}
$monitors = Get-ActiveMonitorCount
Write-Log ('active monitors at start: ' + $monitors)
if ($monitors -eq 0) { Write-Log 'WARNING: no monitor is on: Genshin may not get past the start screen. Leave the monitor on (or let Windows turn the display off) instead of switching it off.' }

try {
  Start-Process -FilePath $exe -ArgumentList 'startOneDragon' -WorkingDirectory (Split-Path $exe) -ErrorAction Stop
  Write-Log "started BetterGI startOneDragon"
} catch {
  Write-Log "ERROR starting BetterGI: $($_.Exception.Message)"
  return
}

$end = (Get-Date).AddMinutes($RunMinutes)
$lockedSeen = $false
while ((Get-Date) -lt $end) {
  Start-Sleep -Seconds 30
  if (-not $lockedSeen -and (Get-Process -Name LogonUI -ErrorAction SilentlyContinue)) {
    $lockedSeen = $true
    Write-Log "WARNING: screen got locked during the run"
  }
}

Write-Log "time is up ($RunMinutes min): closing BetterGI and Genshin"
foreach ($n in $stopNames) {
  Get-Process -Name $n -ErrorAction SilentlyContinue | ForEach-Object {
    Write-Log "stopping $($_.ProcessName) pid $($_.Id)"
    Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
  }
}
$lastTask = Get-LastTaskRun
if ($lastTask) { Write-Log "one-dragon got to task $lastTask" }
if ($lockedSeen) {
  Write-Log "screen was locked during the run: not writing the done flag (the evening backup will run again)"
} elseif (-not $lastTask) {
  Write-Log "one-dragon did not start any task (the game never reached the main screen?): not writing the done flag (the evening backup will run again)"
} else {
  Set-Content -Path $doneFlag -Value ("finished " + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) -Encoding ascii
  Write-Log "wrote $doneFlag"
}
Write-Log "=== end ==="
