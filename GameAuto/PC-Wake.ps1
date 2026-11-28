# PC-Wake.ps1 - started by Task Scheduler "GameAuto Wake Morning" (-Slot Morning) and
# "GameAuto Wake Evening" (-Slot Evening). Both tasks have WakeToRun, so they wake the PC from sleep
# a few minutes before that slot's first game run. Times come from C:\GameAuto\schedule.json
# (edited in the desktop app "GameAuto" / C:\GameAuto\GameAuto.ps1).
# Keeps the PC and the screen awake while the game runs need it, then, if this task woke the PC
# from sleep, or "sleep when done" (sleepAfter in schedule.json) is on, and nobody has used it
# for 5 minutes, puts it to sleep. Evening runs may go past midnight.
#   Morning: BetterGI run, HoYoLAB sync, ZZZ run (always, unless a skip flag exists)
#   Evening: backup runs, only for a game whose run did not finish today
# "Finished" = done-YYYY-MM-DD.flag in C:\BetterGI-Auto / C:\ZZZ-Auto; skip-YYYY-MM-DD.flag skips a day.
# Log: C:\GameAuto\PC-Wake.log. Keep this file ASCII-only (Windows PowerShell 5.1).
param(
  [ValidateSet('Morning', 'Evening')][string]$Slot = 'Morning',
  [switch]$DryRun
)
$ErrorActionPreference = 'Continue'
$log = Join-Path $PSScriptRoot 'PC-Wake.log'
function Write-Log([string]$msg) {
  ('{0} {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $msg) | Out-File -FilePath $log -Append -Encoding ascii
}

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class PcWake {
  [DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int dx, int dy, uint data, UIntPtr extra);
  [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
  public static uint IdleSeconds() {
    LASTINPUTINFO l = new LASTINPUTINFO(); l.cbSize = (uint)Marshal.SizeOf(l);
    if (!GetLastInputInfo(ref l)) return 0;
    return unchecked((uint)Environment.TickCount - l.dwTime) / 1000;
  }
}
'@
$ES_CONTINUOUS = [uint32]2147483648; $ES_SYSTEM = [uint32]1; $ES_DISPLAY = [uint32]2

$now = Get-Date
$today = $now.ToString('yyyy-MM-dd')
$evening = ($Slot -eq 'Evening')

# Schedule (defaults if the file is missing or broken)
$s = if ($evening) { [pscustomobject]@{ bgiEnabled = $true; bgiStart = '22:30'; bgiMinutes = 30; zzzEnabled = $true; zzzStart = '23:05'; sleepAfter = $true } }
     else { [pscustomobject]@{ bgiEnabled = $true; bgiStart = '08:00'; bgiMinutes = 30; zzzEnabled = $true; zzzStart = '08:30'; sleepAfter = $true } }
try {
  $cfg = Get-Content (Join-Path $PSScriptRoot 'schedule.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  $c = if ($evening) { $cfg.evening } else { $cfg.morning }
  foreach ($p in 'bgiEnabled', 'bgiStart', 'bgiMinutes', 'zzzEnabled', 'zzzStart', 'sleepAfter') { if ($null -ne $c.$p) { $s.$p = $c.$p } }
} catch { Write-Log "WARNING: could not read schedule.json, using defaults: $($_.Exception.Message)" }
function At([string]$hhmm) { $p = $hhmm.Split(':'); $now.Date.AddHours([int]$p[0]).AddMinutes([int]$p[1]) }
$bgiStart = At $s.bgiStart
$bgiEnd = $bgiStart.AddMinutes([int]$s.bgiMinutes)
$zzzStart = At $s.zzzStart

function Test-Need([string]$dir) {
  if (Test-Path "$dir\skip-$today.flag") { return $false }
  if ($evening -and (Test-Path "$dir\done-$today.flag")) { return $false }
  return $true
}
$needBgi = [bool]$s.bgiEnabled -and (Test-Need 'C:\BetterGI-Auto')
$needZzz = [bool]$s.zzzEnabled -and (Test-Need 'C:\ZZZ-Auto')
$zzzTask = if ($evening) { 'ZZZ OneDragon Backup' } else { 'ZZZ OneDragon Daily 2330' }

$wakeEvt = Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Power-Troubleshooter'; Id = 1; StartTime = $now.AddMinutes(-10) } -MaxEvents 1 -ErrorAction SilentlyContinue
$justWoke = [bool]$wakeEvt
Write-Log "=== start ($Slot, DryRun=$DryRun) woke from sleep in last 10 min=$justWoke needBetterGI=$needBgi needZZZ=$needZzz idle=$([PcWake]::IdleSeconds())s ==="

function Enter-Sleep {
  Write-Log 'putting the PC back to sleep'
  if ($DryRun) { Write-Log 'DryRun: would sleep now'; return }
  Add-Type -AssemblyName System.Windows.Forms
  [void][System.Windows.Forms.Application]::SetSuspendState([System.Windows.Forms.PowerState]::Suspend, $false, $false)
}

if (-not ($needBgi -or $needZzz)) {
  Write-Log 'nothing to run in this slot'
  if ($justWoke) {
    if (-not $DryRun) { Start-Sleep -Seconds 60 }
    if ([PcWake]::IdleSeconds() -ge 60) { Enter-Sleep } else { Write-Log 'someone is using the PC: staying awake' }
  }
  Write-Log '=== end ==='
  return
}

$waitUntil = $now
if ($needBgi -and $bgiEnd.AddMinutes(1) -gt $waitUntil) { $waitUntil = $bgiEnd.AddMinutes(1) }
if ($needZzz -and $zzzStart.AddMinutes(2) -gt $waitUntil) { $waitUntil = $zzzStart.AddMinutes(2) }
$hardStop = $waitUntil.AddHours(3)
Write-Log "keeping PC and screen awake until $($waitUntil.ToString('HH:mm'))$(if ($needZzz) { " and while task '$zzzTask' runs (at most until $($hardStop.ToString('HH:mm')))" })"
if ($DryRun) { Write-Log '=== end (dry run) ==='; return }

[void][PcWake]::SetThreadExecutionState($ES_CONTINUOUS -bor $ES_SYSTEM -bor $ES_DISPLAY)
# A tiny mouse move counts as user input: it turns the screen on and ends the "unattended wake" state.
[PcWake]::mouse_event(1, 1, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 200; [PcWake]::mouse_event(1, -1, 0, 0, [UIntPtr]::Zero)
Start-Sleep -Seconds 5
if (Get-Process -Name LogonUI -ErrorAction SilentlyContinue) {
  Write-Log 'WARNING: the lock screen is showing, so BetterGI/ZZZ cannot control the games. Set Settings > Accounts > Sign-in options > "If you have been away, when should Windows require you to sign in again?" to Never.'
}

while ((Get-Date) -lt $waitUntil) { Start-Sleep -Seconds 30 }
# Keep waiting while either game job still runs (Genshin may start late when it waits for ZZZ).
$bgiTask = if ($evening) { 'BetterGI OneDragon Backup' } else { 'BetterGI OneDragon Morning' }
function Test-Running([string]$n) { (Get-ScheduledTask -TaskName $n -ErrorAction SilentlyContinue).State -eq 'Running' }
while (((Get-Date) -lt $hardStop) -and (($needZzz -and (Test-Running $zzzTask)) -or ($needBgi -and (Test-Running $bgiTask)))) { Start-Sleep -Seconds 30 }
[void][PcWake]::SetThreadExecutionState($ES_CONTINUOUS)
Write-Log 'runs are over: released keep-awake'

$sleepAfter = [bool]$s.sleepAfter
if ($justWoke -or $sleepAfter) {
  # "Sleep when done" is on, or this task woke the PC: put it to sleep once nobody has touched it
  # for 5 minutes (wait up to 20 min; if someone keeps using it, leave it on).
  Write-Log "sleep after the runs: sleepAfter=$sleepAfter woke=$justWoke"
  $giveUp = (Get-Date).AddMinutes(20)
  while (((Get-Date) -lt $giveUp) -and ([PcWake]::IdleSeconds() -lt 300)) { Start-Sleep -Seconds 30 }
  if ([PcWake]::IdleSeconds() -ge 300) { Enter-Sleep } else { Write-Log 'someone is using the PC: staying awake' }
} else {
  Write-Log 'the PC was already on before this run and "sleep when done" is off: leaving it on'
}
Write-Log '=== end ==='
