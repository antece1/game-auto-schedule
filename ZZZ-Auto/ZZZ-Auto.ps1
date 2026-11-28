# ZZZ AutoBetterZZZ
# 1) close BetterGI and Genshin Impact, 2) close leftover OneDragon windows,
# 3) push today's farming plan into the OneDragon charge plan (planner\daily\push_plan.py),
# 4) run the ZZZ OneDragon daily run (-o) and close ZZZ when done (-c).
# Started by the Task Scheduler job "ZZZ OneDragon Daily 2330" (morning run, default 08:30; name kept),
# 5 minutes after "auto-zzz HoYoLAB sync 2300" refreshes config\planner\state,
# and by the desktop shortcut "ZZZ AutoBetterZZZ" (which just runs that job).
# Backup: "ZZZ OneDragon Backup" runs this with -Backup in the evening (default 23:05, after
# "auto-zzz HoYoLAB sync Backup", C:\ZZZ-Auto\Sync-Backup.ps1); it only runs if today's run did not finish.
# The times are set in the desktop app GameAuto (C:\GameAuto\GameAuto.ps1 -> Apply-Schedule.ps1).
# Flags in this folder (old ones are deleted automatically):
#   skip-YYYY-MM-DD.flag  skip that day completely
#   done-YYYY-MM-DD.flag  written when the one-dragon exits with code 0; makes the backups skip
# Since 2026-11-22 everything runs from the antece edition in C:\ZZZ-OneDragon-antece.
# Keep this file ASCII-only (Windows PowerShell 5.1 misreads UTF-8 without BOM).
param([switch]$Backup, [switch]$DryRun)

try { $Host.UI.RawUI.WindowTitle = 'ZZZ AutoBetterZZZ - do not touch mouse/keyboard while it runs' } catch {}

$root = 'C:\ZZZ-OneDragon-antece'
$log  = Join-Path $PSScriptRoot 'ZZZ-Auto.log'
$genshinNames = @('BetterGI', 'GenshinImpact', 'YuanShen')

function Write-Log([string]$msg) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    Write-Host $line
    if (-not $DryRun) { try { Add-Content -Path $log -Value $line -Encoding UTF8 } catch {} }
}

function Close-Process($proc) {
    Write-Log ('Closing {0} (pid {1})' -f $proc.Name, $proc.Id)
    if (-not $DryRun) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
}

Write-Log ('===== ZZZ AutoBetterZZZ start' + $(if ($Backup) { ' (backup run)' } else { '' }) + $(if ($DryRun) { ' (dry run, nothing is closed or started)' } else { '' }) + ' =====')

# 0. Day flags and lock screen check (before anything is closed)
$today = (Get-Date).ToString('yyyy-MM-dd')
foreach ($kind in 'skip', 'done') {
    Get-ChildItem -Path $PSScriptRoot -Filter "$kind-*.flag" -ErrorAction SilentlyContinue |
        Where-Object { $_.BaseName -lt "$kind-$today" } | Remove-Item -Force -ErrorAction SilentlyContinue
}
$skipFlag = Join-Path $PSScriptRoot "skip-$today.flag"
$doneFlag = Join-Path $PSScriptRoot "done-$today.flag"
if (Test-Path $skipFlag) {
    Write-Log "skip flag found ($skipFlag): not running today"
    exit 0
}
if ($Backup -and (Test-Path $doneFlag)) {
    Write-Log "backup run: today's run already finished ($doneFlag), nothing to do"
    exit 0
}
if (Get-Process -Name LogonUI -ErrorAction SilentlyContinue) {
    Write-Log 'screen is locked (LogonUI running): OneDragon cannot control the game, not running now'
    exit 1
}

# 1. BetterGI first, so it cannot keep driving or reopen Genshin; then Genshin itself
foreach ($name in $genshinNames) {
    foreach ($p in @(Get-Process -Name $name -ErrorAction SilentlyContinue)) { Close-Process $p }
}

# 2. Leftover OneDragon processes (control panel GUI, commission assistant, ...)
$odProcs = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.ExecutablePath -like "$root\*" })
foreach ($p in $odProcs) {
    Write-Log ('Closing old OneDragon process {0} (pid {1})' -f $p.Name, $p.ProcessId)
    if (-not $DryRun) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
}

# 3. Push today's farming plan (planner\daily\push_plan.py) into config\01\one_dragon\charge_plan.yml.
#    A failure here is logged and the run goes on with the charge plan as it was.
$push = "$root\tools\planner\push_plan.py"
$py = "$root\.venv\Scripts\python.exe"
if ((Test-Path $push) -and (Test-Path $py)) {
    $pushArgs = @('-I', $push)
    if ($DryRun) { $pushArgs += '--dry-run' }
    try {
        $out = & $py @pushArgs 2>&1 | Out-String
        foreach ($l in ($out -split "`r?`n")) { if ($l.Trim()) { Write-Log ('push_plan: ' + $l.Trim()) } }
        if ($LASTEXITCODE -ne 0) { Write-Log ('WARNING: push_plan exited with code ' + $LASTEXITCODE + '; charge plan left as it was') }
    } catch { Write-Log ('WARNING: push_plan failed: ' + $_) }
} else {
    Write-Log 'push_plan.py or OneDragon python not found; charge plan left as it was'
}

# Time limit for the one-dragon run, so a stuck run (e.g. world patrol walking in circles) can not
# block the PC or the Genshin run forever. If Genshin is scheduled after ZZZ in this slot
# (C:\GameAuto\schedule.json), ZZZ must be closed by Genshin's start time; otherwise at most
# $MaxRunMinutes. When the limit is reached, OneDragon and the game are closed and no done flag is written.
$MaxRunMinutes = 120
$stopAt = (Get-Date).AddMinutes($MaxRunMinutes)
$stopWhy = "max $MaxRunMinutes min"
try {
    $cfg = Get-Content 'C:\GameAuto\schedule.json' -Raw -Encoding UTF8 | ConvertFrom-Json
    $c = if ($Backup) { $cfg.evening } else { $cfg.morning }
    if ($c -and $c.bgiEnabled -and $c.bgiStart -and $c.zzzStart) {
        $bp = ([string]$c.bgiStart).Split(':'); $zp = ([string]$c.zzzStart).Split(':')
        $bMin = [int]$bp[0] * 60 + [int]$bp[1]; $zMin = [int]$zp[0] * 60 + [int]$zp[1]
        if ($bMin -lt $zMin) { $bMin += 1440 }   # evening slot past midnight
        $gap = $bMin - $zMin
        if ($gap -gt 0 -and $gap -lt 720) {
            $zAt = (Get-Date).Date.AddMinutes($zMin)
            if ($zAt -gt (Get-Date).AddMinutes(60)) { $zAt = $zAt.AddDays(-1) }   # started after midnight
            $bAt = $zAt.AddMinutes($gap)
            # Only when Genshin's start is still at least 10 min away (a late manual start keeps the max limit).
            if ($bAt -gt (Get-Date).AddMinutes(10) -and $bAt -lt $stopAt) { $stopAt = $bAt; $stopWhy = "Genshin starts at $($bAt.ToString('HH:mm'))" }
        }
    }
} catch { Write-Log ('WARNING: could not read C:\GameAuto\schedule.json, using the max time limit: ' + $_.Exception.Message) }
Write-Log ('time limit: OneDragon is closed at {0} if it has not finished ({1})' -f $stopAt.ToString('HH:mm'), $stopWhy)

if ($DryRun) {
    Write-Log 'Dry run: would now start python -m zzz_od.application.zzz_application_launcher --close-game'
    exit 0
}

# Wait up to 30 seconds for everything to exit
$deadline = (Get-Date).AddSeconds(30)
while ((Get-Process -Name $genshinNames -ErrorAction SilentlyContinue) -and ((Get-Date) -lt $deadline)) {
    Start-Sleep -Seconds 1
}
$left = @(Get-Process -Name $genshinNames -ErrorAction SilentlyContinue)
if ($left.Count -gt 0) {
    Write-Log ('WARNING: still running after 30s: ' + (($left | ForEach-Object { $_.Name }) -join ', '))
} else {
    Write-Log 'Genshin Impact and BetterGI are closed.'
}
Start-Sleep -Seconds 3

# 4. Run the ZZZ one-dragon (it starts the game itself) and close the game afterwards.
#    Do NOT use OneDragon-Launcher.exe here: it is the official launcher and syncs code from the
#    official repo, which resets the antece edition (happened 2026-11-22 23:05). Run the same entry
#    module the launcher would run (zzz_od.application.zzz_application_launcher), with the antece
#    venv. The scheduled task already runs elevated, which the game needs for input.
Set-Location $root
$env:PYTHONPATH = "$root\src"
Write-Log 'Starting ZZZ OneDragon (antece): python -m zzz_od.application.zzz_application_launcher --close-game'
$od = Start-Process -FilePath "$root\.venv\Scripts\python.exe" -ArgumentList '-m', 'zzz_od.application.zzz_application_launcher', '--close-game' -WorkingDirectory $root -NoNewWindow -PassThru
$null = $od.Handle   # keep the handle, so ExitCode can be read after the process ends
$timedOut = $false
while (-not $od.HasExited) {
    if ((Get-Date) -ge $stopAt) { $timedOut = $true; break }
    Start-Sleep -Seconds 10
}
if ($timedOut) {
    Write-Log ('TIME LIMIT reached ({0}): closing OneDragon and the game' -f $stopWhy)
    & taskkill.exe /PID $od.Id /T /F 2>&1 | Out-Null
    foreach ($p in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.ExecutablePath -like "$root\*" })) {
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 2
    foreach ($p in @(Get-Process -Name 'ZenlessZoneZero' -ErrorAction SilentlyContinue)) { Close-Process $p }
    $code = 1
    Write-Log 'ZZZ OneDragon stopped by the time limit (not finished)'
} else {
    $od.WaitForExit()
    $code = $od.ExitCode
    Write-Log ('ZZZ OneDragon finished, exit code ' + $code)
}
if ($code -eq 0) {
    Set-Content -Path $doneFlag -Value ('finished ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')) -Encoding ascii
    Write-Log "wrote $doneFlag"
} else {
    Write-Log 'not writing the done flag (exit code not 0), so the evening backup will run again'
}
exit $code
