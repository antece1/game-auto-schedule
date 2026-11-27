# Install.ps1 - copies the scripts to their fixed folders and creates the desktop shortcut.
#   GameAuto\*       -> C:\GameAuto
#   BetterGI-Auto\*  -> C:\BetterGI-Auto
#   ZZZ-Auto\*       -> C:\ZZZ-Auto
# Only the .ps1 files are copied; existing logs, flags, schedule.json and settings.json are kept.
# Run:  powershell -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1
# Keep this file ASCII-only (Windows PowerShell 5.1).
$ErrorActionPreference = 'Stop'
$src = $PSScriptRoot
foreach ($pair in @(@('GameAuto', 'C:\GameAuto'), @('BetterGI-Auto', 'C:\BetterGI-Auto'), @('ZZZ-Auto', 'C:\ZZZ-Auto'))) {
  $from = Join-Path $src $pair[0]; $to = $pair[1]
  New-Item -ItemType Directory -Force -Path $to | Out-Null
  Get-ChildItem -Path $from -Filter '*.ps1' | ForEach-Object {
    Copy-Item -Path $_.FullName -Destination $to -Force
    "copied $($_.Name) -> $to"
  }
}

$desk = [Environment]::GetFolderPath('Desktop')
$lnk = Join-Path $desk 'Game Auto Schedule.lnk'
$sh = New-Object -ComObject WScript.Shell
$s = $sh.CreateShortcut($lnk)
$s.TargetPath = Join-Path $env:WINDIR 'System32\conhost.exe'
$s.Arguments = '--headless "' + (Join-Path $PSHOME 'powershell.exe') + '" -NoProfile -ExecutionPolicy Bypass -STA -File "C:\GameAuto\GameAuto.ps1"'
$s.WorkingDirectory = 'C:\GameAuto'
$s.IconLocation = (Join-Path $env:WINDIR 'System32\shell32.dll') + ',20'
$s.Description = 'Game Auto Schedule: Genshin + ZZZ auto-run schedule'
$s.Save()
"shortcut: $lnk"
'Done. Open "Game Auto Schedule" on the desktop, set the times and click "Save & apply".'
