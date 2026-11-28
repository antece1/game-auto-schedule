# Apply-Schedule.ps1 - run elevated (UAC) by the desktop app GameAuto.ps1 when you click "save and apply".
# Reads C:\GameAuto\schedule.pending.json, (re)registers the 8 Task Scheduler jobs below, removes
# old-named jobs, and on full success makes the pending file the live C:\GameAuto\schedule.json.
# Result (one line per job, first line OK or FAIL n): C:\GameAuto\apply-result.txt
#   GameAuto Wake Morning / Evening     C:\GameAuto\PC-Wake.ps1 -Slot Morning|Evening (wakes the PC)
#   BetterGI OneDragon Morning / Backup C:\BetterGI-Auto\BetterGI-Auto.ps1 -RunMinutes N [-Backup]
#   auto-zzz HoYoLAB sync 2300          existing job (name kept), morning sync, only its time changes
#   auto-zzz HoYoLAB sync Backup        C:\ZZZ-Auto\Sync-Backup.ps1
#   ZZZ OneDragon Daily 2330            existing job (name kept, used by the desktop shortcut), morning ZZZ
#   ZZZ OneDragon Backup                C:\ZZZ-Auto\ZZZ-Auto.ps1 -Backup
# Wake = 5 min before the slot's first enabled game; sync = 5 min before ZZZ.
# Keep this file ASCII-only (Windows PowerShell 5.1).
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$pending = Join-Path $root 'schedule.pending.json'
$live = Join-Path $root 'schedule.json'
$out = Join-Path $root 'apply-result.txt'
$ns = 'http://schemas.microsoft.com/windows/2004/02/mit/task'
$ps = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
$conhost = 'C:\Windows\System32\conhost.exe'
$antece = 'C:\ZZZ-OneDragon-antece'
$res = New-Object System.Collections.Generic.List[string]
$script:fail = 0

function Get-Min([string]$t) { $p = $t.Split(':'); [int]$p[0] * 60 + [int]$p[1] }
function Get-Hm([int]$m) { '{0:00}:{1:00}' -f [math]::Floor($m / 60), ($m % 60) }
function Get-Boundary([int]$m) { (Get-Date).ToString('yyyy-MM-dd') + 'T' + (Get-Hm $m) + ':00' }
function Get-Esc([string]$s) { [System.Security.SecurityElement]::Escape($s) }
function Get-Bool([bool]$b) { if ($b) { 'true' } else { 'false' } }

function New-TaskXml($sid, $runLevel, $cmd, $arguments, $wd, [int]$min, [bool]$enabled, $limit, $priority, $desc) {
@"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.3" xmlns="$ns">
  <RegistrationInfo>
    <Description>$(Get-Esc $desc)</Description>
  </RegistrationInfo>
  <Principals>
    <Principal id="Author">
      <UserId>$sid</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>$runLevel</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>false</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <IdleSettings>
      <StopOnIdleEnd>false</StopOnIdleEnd>
      <RestartOnIdle>false</RestartOnIdle>
    </IdleSettings>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <RunOnlyIfIdle>false</RunOnlyIfIdle>
    <WakeToRun>true</WakeToRun>
    <ExecutionTimeLimit>$limit</ExecutionTimeLimit>
    <Priority>$priority</Priority>
  </Settings>
  <Triggers>
    <CalendarTrigger>
      <StartBoundary>$(Get-Boundary $min)</StartBoundary>
      <Enabled>$(Get-Bool $enabled)</Enabled>
      <ScheduleByDay>
        <DaysInterval>1</DaysInterval>
      </ScheduleByDay>
    </CalendarTrigger>
  </Triggers>
  <Actions Context="Author">
    <Exec>
      <Command>$(Get-Esc $cmd)</Command>
      <Arguments>$(Get-Esc $arguments)</Arguments>
      <WorkingDirectory>$(Get-Esc $wd)</WorkingDirectory>
    </Exec>
  </Actions>
</Task>
"@
}

function Register-Xml([string]$name, [string]$xml, [string]$what) {
  try {
    Register-ScheduledTask -TaskName $name -Xml $xml -Force | Out-Null
    $res.Add("OK   $name : $what")
  } catch {
    $script:fail++
    $res.Add("FAIL $name : $($_.Exception.Message)")
  }
}

# Existing jobs keep everything; only the trigger time / trigger on-off (and WakeToRun) change.
function Update-Existing([string]$name, [int]$min, [bool]$enabled, [string]$what, [scriptblock]$fallback) {
  $t = Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
  if (-not $t) { Register-Xml $name (& $fallback) "$what (created)"; return }
  try {
    $x = [xml](Export-ScheduledTask -TaskName $name)
    $m = New-Object System.Xml.XmlNamespaceManager($x.NameTable); $m.AddNamespace('t', $ns)
    $trig = $x.SelectSingleNode('//t:Triggers/t:CalendarTrigger', $m)
    if (-not $trig) { throw 'no daily trigger in this job' }
    $sb = $trig.SelectSingleNode('t:StartBoundary', $m)
    $sb.InnerText = Get-Boundary $min
    $en = $trig.SelectSingleNode('t:Enabled', $m)
    if (-not $en) {
      $en = $x.CreateElement('Enabled', $ns)
      $after = $sb
      foreach ($n in 'EndBoundary', 'ExecutionTimeLimit') { $f = $trig.SelectSingleNode("t:$n", $m); if ($f) { $after = $f } }
      [void]$trig.InsertAfter($en, $after)
    }
    $en.InnerText = Get-Bool $enabled
    $set = $x.SelectSingleNode('//t:Settings', $m)
    $w = $set.SelectSingleNode('t:WakeToRun', $m)
    if (-not $w) {
      $w = $x.CreateElement('WakeToRun', $ns)
      $before = $set.SelectSingleNode('t:ExecutionTimeLimit', $m)
      if (-not $before) { $before = $set.SelectSingleNode('t:Priority', $m) }
      if ($before) { [void]$set.InsertBefore($w, $before) } else { [void]$set.AppendChild($w) }
    }
    $w.InnerText = 'true'
    Register-Xml $name $x.OuterXml $what
  } catch {
    $script:fail++
    $res.Add("FAIL $name : $($_.Exception.Message)")
  }
}

try {
  if (-not (Test-Path $pending)) { throw "missing $pending" }
  $cfg = Get-Content $pending -Raw -Encoding UTF8 | ConvertFrom-Json
  $sid = $null
  foreach ($n in 'ZZZ OneDragon Daily 2330', 'BetterGI OneDragon Morning', 'BetterGI OneDragon Daily 0800') {
    if (-not $sid -and (Get-ScheduledTask -TaskName $n -ErrorAction SilentlyContinue)) { $sid = ([xml](Export-ScheduledTask -TaskName $n)).Task.Principals.Principal.UserId }
  }
  if (-not $sid) { $sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value }

  foreach ($slot in 'Morning', 'Evening') {
    $s = if ($slot -eq 'Morning') { $cfg.morning } else { $cfg.evening }
    $bgiOn = [bool]$s.bgiEnabled; $zzzOn = [bool]$s.zzzEnabled
    $b = Get-Min $s.bgiStart; $z = Get-Min $s.zzzStart; $bm = [int]$s.bgiMinutes
    if ($bm -lt 5 -or $bm -gt 240) { throw "$slot BetterGI minutes out of range: $bm" }
    $first = @(); if ($bgiOn) { $first += $b }; if ($zzzOn) { $first += $z }; if (-not $first) { $first = @($b, $z) }
    $wake = ($first | Measure-Object -Minimum).Minimum - 5
    $sync = $z - 5
    if ($wake -lt 0 -or $sync -lt 0) { throw "$slot times start too early (wake/sync before 00:00)" }
    $backup = if ($slot -eq 'Evening') { ' -Backup' } else { '' }

    $wakeName = "GameAuto Wake $slot"
    Register-Xml $wakeName (New-TaskXml $sid 'LeastPrivilege' $conhost ("--headless `"$ps`" -NoProfile -ExecutionPolicy Bypass -File `"$root\PC-Wake.ps1`" -Slot $slot") $root $wake ($bgiOn -or $zzzOn) 'PT8H' 7 "GameAuto: wakes the PC for the $slot game runs and keeps it awake (C:\GameAuto\PC-Wake.ps1).") "$(Get-Hm $wake) on=$($bgiOn -or $zzzOn)"

    $bgiName = if ($slot -eq 'Morning') { 'BetterGI OneDragon Morning' } else { 'BetterGI OneDragon Backup' }
    Register-Xml $bgiName (New-TaskXml $sid 'HighestAvailable' $ps ("-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"C:\BetterGI-Auto\BetterGI-Auto.ps1`" -RunMinutes $bm$backup") 'C:\BetterGI-Auto' $b $bgiOn ("PT{0}M" -f ($bm + 195)) 4 "GameAuto: BetterGI one-dragon for $bm min ($slot$(if ($backup) { ', only if the morning run did not finish' }))." ) "$(Get-Hm $b) for $bm min on=$bgiOn"

    if ($slot -eq 'Morning') {
      Update-Existing 'auto-zzz HoYoLAB sync 2300' $sync $zzzOn "$(Get-Hm $sync) on=$zzzOn" { New-TaskXml $sid 'LeastPrivilege' $conhost ("--headless `"$antece\.venv\Scripts\python.exe`" -I `"$antece\tools\planner\hoyolab_sync.py`"") $antece $sync $zzzOn 'PT10M' 7 'auto-zzz: read HoYoLAB account data, update planner state and GitHub Pages (before the morning ZZZ run).' }
      Update-Existing 'ZZZ OneDragon Daily 2330' $z $zzzOn "$(Get-Hm $z) on=$zzzOn" { New-TaskXml $sid 'HighestAvailable' $ps '-NoProfile -ExecutionPolicy Bypass -File "C:\ZZZ-Auto\ZZZ-Auto.ps1"' 'C:\ZZZ-Auto' $z $zzzOn 'PT4H' 4 'GameAuto: ZZZ one-dragon (morning).' }
    } else {
      Register-Xml 'auto-zzz HoYoLAB sync Backup' (New-TaskXml $sid 'LeastPrivilege' $conhost ("--headless `"$ps`" -NoProfile -ExecutionPolicy Bypass -File `"C:\ZZZ-Auto\Sync-Backup.ps1`"") 'C:\ZZZ-Auto' $sync $zzzOn 'PT15M' 7 'GameAuto: HoYoLAB sync before the evening ZZZ backup, only if the morning ZZZ run did not finish.') "$(Get-Hm $sync) on=$zzzOn"
      Register-Xml 'ZZZ OneDragon Backup' (New-TaskXml $sid 'HighestAvailable' $ps '-NoProfile -ExecutionPolicy Bypass -File "C:\ZZZ-Auto\ZZZ-Auto.ps1" -Backup' 'C:\ZZZ-Auto' $z $zzzOn 'PT4H' 4 'GameAuto: ZZZ one-dragon evening backup, only if the morning run did not finish.') "$(Get-Hm $z) on=$zzzOn"
    }
  }

  if ($script:fail -eq 0) {
    foreach ($old in 'BetterGI OneDragon Daily 0800', 'BetterGI OneDragon Daily 2230', 'BetterGI OneDragon Backup 2230', 'ZZZ OneDragon Backup 2305', 'auto-zzz HoYoLAB sync Backup 2300', 'PC Wake 0755 2225') {
      if (Get-ScheduledTask -TaskName $old -ErrorAction SilentlyContinue) {
        try { Unregister-ScheduledTask -TaskName $old -Confirm:$false; $res.Add("DEL  $old") } catch { $res.Add("WARN could not remove old job $old : $($_.Exception.Message)") }
      }
    }
    Copy-Item $pending $live -Force
    Remove-Item $pending -Force
    $res.Insert(0, 'OK')
  } else {
    $res.Insert(0, "FAIL $($script:fail)")
  }
} catch {
  $res.Insert(0, "FAIL $($_.Exception.Message)")
}
$res | Out-File -FilePath $out -Encoding ascii
