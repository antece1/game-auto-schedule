# GameAuto.ps1 - 游戏自动日程 / Game Auto Schedule（原神 BetterGI + 绝区零 OneDragon）桌面程序
# 桌面快捷方式「游戏自动日程」打开它：可视化看每天自动运行的时间，调整后点「保存并应用」
# （弹一次管理员确认，由 Apply-Schedule.ps1 重新注册计划任务）。时间保存在 schedule.json。
# 界面语言：右上角按钮切换中文 / English，保存在 settings.json（{"language":"zh"} 或 "en"）；
# 没有 settings.json 时默认英文。所有界面文字都在下面的 $Str 表里（每项 = 中文, English）。
# 本文件必须保存为 UTF-8 带 BOM，Windows PowerShell 5.1 才能正确读取中文。
# 自检：powershell -STA -File GameAuto.ps1 -Snapshot C:\path\shot [-Lang zh|en]  会把三个页面各存一张 PNG 后退出。
param([string]$Snapshot = '', [string]$Lang = '')

$ErrorActionPreference = 'Stop'
$SelfPath = $MyInvocation.MyCommand.Path
$Root = Split-Path -Parent $SelfPath
$ErrLog = Join-Path $Root 'gui-error.log'
$SettingsFile = Join-Path $Root 'settings.json'

# ---------- 界面文字（中文, English） ----------
$Str = @{
  app            = @('游戏自动日程', 'Game Auto Schedule')
  win_title      = @('游戏自动日程 · 原神 + 绝区零', 'Game Auto Schedule · Genshin + ZZZ')
  already_open   = @('游戏自动日程已经打开了，请在任务栏里找它。', 'Game Auto Schedule is already open. Look for it in the taskbar.')
  start_error    = @('游戏自动日程启动出错：', 'Game Auto Schedule failed to start:')
  details_in     = @('详细见', 'Details:')
  lang_btn       = @('English', '中文')
  lang_dirty     = @('有改动还没应用，切换语言会丢掉这些改动。继续吗？', 'You have changes that are not applied yet. Switching the language discards them. Continue?')
  font           = @('Microsoft YaHei UI', 'Segoe UI')
  colon          = @('：', ': ')
  genshin        = @('原神', 'Genshin')
  zzz            = @('绝区零', 'ZZZ')
  morning        = @('早上', 'Morning')
  evening        = @('晚上', 'Evening')
  evening_backup = @('晚上补跑', 'Evening backup')
  backup_suffix  = @('（补跑）', ' (backup)')
  # 时间冲突检查
  p_early        = @('{0}：开始得太早，唤醒/同步会跨到前一天。请从 00:10 以后开始。', '{0}: starts too early, so the wake-up/sync would fall on the previous day. Start at 00:10 or later.')
  p_midnight     = @('{0}：原神会跑过午夜，请提前开始或缩短时间。', '{0}: Genshin would run past midnight. Start earlier or make the run shorter.')
  p_overlap      = @('{0}：绝区零 {1} 开始时会先关掉原神，原神只能跑 {2} 分钟（设的是 {3} 分钟）。可以点「紧接原神」。', '{0}: ZZZ starts at {1} and closes Genshin first, so Genshin only gets {2} min (set to {3} min). Click "After Genshin".')
  p_nextday      = @('晚上补跑要到第二天 {0} 才结束，撞上了第二天早上 {1} 的唤醒。请提前开始或缩短时间。', 'The evening backup only ends at {0} the next day, which runs into the next morning''s wake-up at {1}. Start earlier or make the run shorter.')
  p_overlap_zzz  = @('{0}：原神 {1} 开始时，绝区零估计要到 {2} 才跑完。原神会先等绝区零跑完再开始，所以可能会晚开始。可以点「紧接绝区零」。', '{0}: when Genshin starts at {1}, ZZZ is expected to run until about {2}. Genshin waits for ZZZ to finish first, so it may start late. Click "After ZZZ".')
  p_order        = @('晚上补跑要排在早上之后：晚上 {0} 就唤醒了，但早上要到约 {1} 才跑完。', 'The evening backup must come after the morning run: the evening wake-up is at {0}, but the morning run only ends around {1}.')
  no_conflict    = @('✓ 时间安排没有冲突。', '✓ No time conflicts.')
  # 色块状态
  st_off         = @('已关闭', 'Off')
  st_skip        = @('今天跳过', 'Skipped today')
  st_done        = @('✓ 已完成 {0}', '✓ Done {0}')
  st_run         = @('运行中…', 'Running…')
  st_miss        = @('✗ 没跑完', '✗ Did not finish')
  st_notneeded   = @('早上已完成，不用补跑', 'Done this morning, no backup needed')
  st_bdone       = @('✓ 补跑完成 {0}', '✓ Backup done {0}')
  st_brun        = @('补跑中…', 'Backup running…')
  st_willbackup  = @('今天会补跑', 'Backup runs today')
  st_maybebackup = @('早上没跑完才会补跑', 'Runs only if the morning run fails')
  # 计划任务
  t_wake         = @('{0} · 唤醒电脑', '{0} · Wake PC')
  t_bgi          = @('{0} · 原神 BetterGI{1}', '{0} · Genshin BetterGI{1}')
  t_sync         = @('{0} · HoYoLAB 同步{1}', '{0} · HoYoLAB sync{1}')
  t_zzz          = @('{0} · 绝区零 ZZZ{1}', '{0} · ZZZ OneDragon{1}')
  r_ok           = @('成功', 'Success')
  r_fail         = @('失败（锁屏或出错，见日志）', 'Failed (locked screen or error, see log)')
  r_running      = @('正在运行', 'Running')
  r_never        = @('还没运行过', 'Not run yet')
  r_stopped      = @('被手动停止', 'Stopped by hand')
  r_interrupted  = @('被中断（关了窗口或关机）', 'Interrupted (window closed or PC shut down)')
  r_busy         = @('上一次还在跑，这次跳过', 'Previous run still going, skipped')
  r_nostart      = @('没能启动（电脑刚醒或被拒绝）', 'Could not start (PC just woke or access denied)')
  r_code         = @('代码 0x{0:X}', 'Code 0x{0:X}')
  not_registered = @('未注册', 'Not registered')
  on             = @('开', 'On')
  off            = @('关', 'Off')
  # 界面
  tab_sched      = @('  日程和时间  ', '  Schedule  ')
  tab_today      = @('  今天状态  ', '  Today  ')
  tab_log        = @('  日志  ', '  Logs  ')
  m_title        = @('☀ 早上', '☀ Morning')
  m_sub          = @('（每天正常运行）', '   (normal daily run)')
  e_title        = @('☾ 晚上补跑', '☾ Evening backup')
  e_sub          = @('（只有当天早上那次没跑完，才会补跑）', '   (runs only if that morning''s run did not finish)')
  start          = @('开始', 'start')
  run_for        = @('跑', 'run')
  minutes        = @('分钟', 'min')
  chain          = @('紧接原神', 'After Genshin')
  chain_zzz      = @('紧接绝区零', 'After ZZZ')
  chain_zzz_tip  = @('原神改到绝区零（按估计时长）跑完之后开始', 'Start Genshin right after ZZZ ends (estimated)')
  chain_tip      = @('绝区零改到原神跑完之后开始', 'Start ZZZ right after Genshin ends')
  sleep_after    = @('跑完睡眠', 'Sleep when done')
  sleep_tip      = @('勾上：跑完后没人用电脑 5 分钟，就让电脑睡眠（电脑本来开着也会睡）。不勾：只有电脑是被唤醒来跑的，才会睡回去。',
                     'On: after the runs, once nobody has used the PC for 5 min, it goes to sleep (even if it was already on). Off: it only goes back to sleep if it was woken up for the runs.')
  mark_sleep     = @('☾ 睡眠', '☾ Sleep')
  line_sleep     = @('跑完睡眠', 'sleep when done')
  apply          = @('保存并应用（会弹管理员确认）', 'Save & apply (asks for admin)')
  revert         = @('撤销改动', 'Undo changes')
  default        = @('恢复默认时间', 'Reset to default times')
  note           = @('说明：唤醒 = 最早那个游戏开始前 5 分钟；HoYoLAB 同步 = 绝区零开始前 5 分钟。绝区零开始时会先关掉原神。浅色的绝区零色块是按上次用时估计的长度。晚上请让电脑「睡眠」，不要「关机」——关机后什么都不会跑。',
                     'Notes: wake-up = 5 min before the first game starts; HoYoLAB sync = 5 min before ZZZ starts. ZZZ closes Genshin when it starts. The faded end of the ZZZ block is an estimate from the last run time. At night put the PC to sleep, do not shut it down — nothing runs on a PC that is off.')
  skip_today     = @('今天跳过/已经跑过了', 'Skip today / already ran')
  unskip         = @('取消跳过', 'Undo skip')
  run_now        = @('现在运行', 'Run now')
  undone         = @('取消已完成', 'Undo done')
  q_undone       = @("取消{0}今天的「已完成」吗？`n`n取消后晚上补跑会再跑一次（如果补跑开着）。", "Clear today's ""done"" mark for {0}?`n`nThe evening backup will then run again (if it is on).")
  signin_btn     = @('打开登录设置', 'Open sign-in settings')
  signin_title   = @('电脑醒来后要不要登录', 'Sign-in after the PC wakes')
  refresh        = @('刷新', 'Refresh')
  tasks          = @('计划任务', 'Scheduled tasks')
  col_item       = @('项目', 'Item')
  col_time       = @('时间', 'Time')
  col_on         = @('开/关', 'On/Off')
  col_next       = @('下次运行', 'Next run')
  col_last       = @('上次运行', 'Last run')
  col_result     = @('上次结果', 'Last result')
  open_folder    = @('打开所在文件夹', 'Open folder')
  # 画图
  zzz_label      = @('{0} 起 · 约 {1} 分钟', 'from {0} · about {1} min')
  overlap_tip_zzz = @('原神开始时绝区零可能还没跑完，原神会等它跑完再开始', 'ZZZ may still be running when Genshin starts; Genshin waits for it')
  overlap_tip    = @('绝区零开始时会关掉原神', 'ZZZ closes Genshin when it starts')
  overlap        = @('⚠ 冲突', '⚠ Overlap')
  mark_wake      = @('唤醒 {0}', 'Wake {0}')
  mark_sync      = @('同步 {0}', 'Sync {0}')
  mark_now       = @('现在 {0}', 'Now {0}')
  # 汇总和顶栏
  line_off       = @('已关闭', 'off')
  line_wake      = @('{0} 唤醒', '{0} wake')
  line_bgi       = @('{0} 原神（{1} 分钟）', '{0} Genshin ({1} min)')
  line_sync      = @('{0} 同步', '{0} sync')
  line_zzz       = @('{0} 绝区零', '{0} ZZZ')
  today          = @('今天', 'today')
  tomorrow       = @('明天', 'tomorrow')
  next           = @('    下一个：{0} {1} {2}', '    Next: {0} {1} {2}')
  clock          = @('现在 {0} {1}{2}', 'Now {0} {1}{2}')
  badge_dirty    = @('✎ 有改动，还没应用', '✎ Changed, not applied yet')
  badge_notlive  = @('✗ 还没生效 · 请点「保存并应用」', '✗ Not in effect · click "Save & apply"')
  badge_ok       = @('✓ 计划任务已生效', '✓ Scheduled tasks are in effect')
  m_derived      = @('自动唤醒 {0}', 'Wakes the PC at {0}')
  e_derived      = @('需要补跑时唤醒 {0}', 'If needed, wakes the PC at {0}')
  derived_sync   = @(' · 同步 {0}', ' · sync {0}')
  slot_off       = @('这一段已关闭', 'This part is off')
  # 今天状态
  td_skip        = @('今天跳过（今天不会自动跑，明天照常）', 'Skipped today (no automatic run today, back to normal tomorrow)')
  td_done        = @('✓ 今天已经跑完（{0} 完成），晚上不会再补跑', '✓ Finished today (done at {0}); no evening backup')
  td_later       = @('今天 {0} 会自动跑{1}', 'Runs automatically today at {0}{1}')
  td_later_bk    = @('；没跑完的话晚上 {0} 补跑', '; if it does not finish, the backup runs at {0}')
  td_backup      = @('✗ 今天早上没跑完 → 晚上 {0} 会自动补跑（电脑要开着或在睡眠，不能关机）', '✗ This morning''s run did not finish → the backup runs at {0} tonight (the PC must be on or asleep, not shut down)')
  td_none        = @('✗ 今天没有跑完，今天也没有补跑时间了。可以点「现在运行」。', '✗ Not finished today and no backup time is left today. You can click "Run now".')
  signin_ok      = @('✓ 醒来后不需要登录（设置为「从不」），唤醒后游戏能正常跑。', '✓ No sign-in after waking (set to "Never"), so the games can run after a wake-up.')
  signin_bad     = @('✗ 电脑醒来后要登录：被唤醒后会停在锁屏，两个游戏都跑不了。请点右边按钮，把「如果你已离开，Windows 应在何时要求你重新登录？」改成「从不」。',
                     '✗ The PC asks for sign-in after waking: a wake-up stops at the lock screen and neither game can run. Click the button on the right and set "If you''ve been away, when should Windows require you to sign in again?" to "Never".')
  # 日志页
  log_bgi        = @('原神 BetterGI', 'Genshin BetterGI')
  log_zzz        = @('绝区零 ZZZ', 'ZZZ OneDragon')
  log_wake       = @('自动唤醒', 'PC wake')
  log_sync       = @('HoYoLAB 同步补跑', 'HoYoLAB backup sync')
  log_apply      = @('保存并应用记录', 'Save & apply record')
  log_missing    = @('（还没有这个日志：{0}）', '(This log does not exist yet: {0})')
  # 消息
  error          = @('出错了：', 'Error: ')
  no_chain       = @('原神结束已经过了午夜，没法紧接。', 'Genshin ends after midnight, so ZZZ cannot start right after it.')
  fix_first      = @('有问题要先改：', 'Fix these first:')
  reminder       = @('提醒：', 'Note:')
  save_anyway    = @('还是要这样保存吗？', 'Save anyway?')
  applying       = @('正在应用…请在弹出的窗口点「是」', 'Applying… click "Yes" in the admin prompt')
  uac_cancel     = @('管理员确认被取消了，新时间没有生效（还是原来的时间）。', 'The admin prompt was cancelled. The new times were not applied (the old times still apply).')
  no_result      = @('FAIL 没有结果文件', 'FAIL no result file')
  applied        = @("✓ 已保存并生效`n`n早上：{0}`n晚上补跑：{1}", "✓ Saved and applied`n`nMorning: {0}`nEvening backup: {1}")
  apply_fail     = @('有任务没注册成功（详细见「日志 → 保存并应用记录」）：', 'Some jobs could not be registered (details: Logs → Save & apply record):')
  q_bgi          = @("现在运行原神一条龙吗？`n`n会跑 {0} 分钟，然后自动关掉原神。运行时不要动鼠标键盘。", "Run the Genshin one-dragon now?`n`nIt runs for {0} min and then closes Genshin. Do not touch the mouse or keyboard while it runs.")
  q_zzz          = @("现在运行绝区零一条龙吗？`n`n它会先关掉原神和 BetterGI，跑完自动关游戏。运行时不要动鼠标键盘。", "Run the ZZZ one-dragon now?`n`nIt first closes Genshin and BetterGI, and closes the game when done. Do not touch the mouse or keyboard while it runs.")
  task_missing   = @('计划任务还没注册，请先在「日程和时间」页点「保存并应用」。', 'The scheduled tasks are not registered yet. Click "Save & apply" on the Schedule tab first.')
}

function Get-LangSetting {
  if ($Lang -in 'zh', 'en') { return $Lang }
  try {
    if (Test-Path $SettingsFile) {
      $v = [string](Get-Content $SettingsFile -Raw -Encoding UTF8 | ConvertFrom-Json).language
      if ($v -in 'zh', 'en') { return $v }
    }
  } catch {}
  'en'
}
$script:Lang = Get-LangSetting
$script:LangIdx = if ($script:Lang -eq 'zh') { 0 } else { 1 }
function T([string]$k) { $v = $Str[$k]; if ($null -eq $v) { return $k }; $v[$script:LangIdx] }

try {
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

if (-not $Snapshot) {
  $script:Mutex = New-Object System.Threading.Mutex($false, 'Local\GameAutoScheduleGui')
  if (-not $script:Mutex.WaitOne(0)) {
    # 刚切换语言时旧窗口可能还在退出，多等一会儿
    if (-not $script:Mutex.WaitOne(5000)) {
      [void][System.Windows.MessageBox]::Show((T 'already_open'), (T 'app'))
      return
    }
  }
}

$SchedFile   = Join-Path $Root 'schedule.json'
$PendingFile = Join-Path $Root 'schedule.pending.json'
$ApplyScript = Join-Path $Root 'Apply-Schedule.ps1'
$ApplyResult = Join-Path $Root 'apply-result.txt'
$BgiDir = 'C:\BetterGI-Auto'
$ZzzDir = 'C:\ZZZ-Auto'
$WakeLead = 5
$SyncLead = 5
$Week = '周日', '周一', '周二', '周三', '周四', '周五', '周六'
$EnCulture = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')
$script:Est = 40
$script:Loading = $false
$script:TaskRows = @()
$script:Relaunch = $false

# ---------- 时间和日程 ----------
function ConvertTo-Min([string]$hhmm) { $p = $hhmm.Split(':'); [int]$p[0] * 60 + [int]$p[1] }
function Format-Min([int]$m) { $m = (($m % 1440) + 1440) % 1440; '{0:00}:{1:00}' -f [math]::Floor($m / 60), ($m % 60) }
function Get-NowMin { $n = Get-Date; $n.Hour * 60 + $n.Minute }

function New-DefaultSchedule {
  [pscustomobject]@{
    morning = [pscustomobject]@{ bgiEnabled = $true; bgiStart = '08:00'; bgiMinutes = 30; zzzEnabled = $true; zzzStart = '08:30'; sleepAfter = $true }
    evening = [pscustomobject]@{ bgiEnabled = $true; bgiStart = '22:30'; bgiMinutes = 30; zzzEnabled = $true; zzzStart = '23:05'; sleepAfter = $true }
  }
}
function Read-Schedule {
  $d = New-DefaultSchedule
  if (Test-Path $SchedFile) {
    try {
      $j = Get-Content $SchedFile -Raw -Encoding UTF8 | ConvertFrom-Json
      foreach ($slot in 'morning', 'evening') {
        foreach ($p in 'bgiEnabled', 'bgiStart', 'bgiMinutes', 'zzzEnabled', 'zzzStart', 'sleepAfter') {
          if ($null -ne $j.$slot.$p) { $d.$slot.$p = $j.$slot.$p }
        }
      }
    } catch {}
  }
  $d
}
function Get-Derived($s) {
  $b = ConvertTo-Min $s.bgiStart; $z = ConvertTo-Min $s.zzzStart
  $first = @(); if ($s.bgiEnabled) { $first += $b }; if ($s.zzzEnabled) { $first += $z }
  if ($first.Count -eq 0) { $first = @($b, $z) }
  [pscustomobject]@{
    bgiStart = $b; bgiEnd = $b + [int]$s.bgiMinutes; zzzStart = $z; zzzEnd = $z + $script:Est
    wake = ($first | Measure-Object -Minimum).Minimum - $WakeLead; sync = $z - $SyncLead
    any = [bool]($s.bgiEnabled -or $s.zzzEnabled)
  }
}
function Get-LastMin($s, $d) {
  $m = -1
  if ($s.bgiEnabled) { $m = [Math]::Max($m, $d.bgiEnd) }
  if ($s.zzzEnabled) { $m = [Math]::Max($m, $d.zzzEnd) }
  $m
}
# 两个游戏的时间重叠。先原神：绝区零开始时会关掉原神。先绝区零：原神开始时绝区零（按估计时长）可能还没跑完，原神会等它跑完。
function Get-Overlap($s, $d) {
  if (-not ($s.bgiEnabled -and $s.zzzEnabled)) { return $null }
  if ($d.zzzStart -lt $d.bgiStart) {
    if ($d.bgiStart -lt $d.zzzEnd) { return @{ ZzzFirst = $true; A = $d.bgiStart; B = $d.zzzEnd; Tip = 'overlap_tip_zzz' } }
    return $null
  }
  if ($d.zzzStart -lt $d.bgiEnd) { return @{ ZzzFirst = $false; A = $d.zzzStart; B = $d.bgiEnd; Tip = 'overlap_tip' } }
  $null
}
function Get-Problems($sch) {
  $list = New-Object System.Collections.Generic.List[object]
  $names = @{ morning = (T 'morning'); evening = (T 'evening_backup') }
  foreach ($slot in 'morning', 'evening') {
    $s = $sch.$slot; $d = Get-Derived $s; $n = $names[$slot]
    if (-not $d.any) { continue }
    if ($d.wake -lt 0 -or ($s.zzzEnabled -and $d.sync -lt 0)) { $list.Add(@{ L = 'error'; T = ((T 'p_early') -f $n) }) }
    # 早上那段不能跨午夜；晚上补跑可以跑到第二天凌晨（下面再查会不会撞上第二天早上）
    if ($slot -eq 'morning' -and $s.bgiEnabled -and $d.bgiEnd -gt 1440) { $list.Add(@{ L = 'error'; T = ((T 'p_midnight') -f $n) }) }
    $ov = Get-Overlap $s $d
    if ($ov -and -not $ov.ZzzFirst) {
      $left = [Math]::Max(0, $d.zzzStart - $d.bgiStart)
      $list.Add(@{ L = 'warn'; T = ((T 'p_overlap') -f $n, (Format-Min $d.zzzStart), $left, $s.bgiMinutes) })
    }
    if ($ov -and $ov.ZzzFirst) {
      $list.Add(@{ L = 'warn'; T = ((T 'p_overlap_zzz') -f $n, (Format-Min $d.bgiStart), (Format-Min $d.zzzEnd)) })
    }
  }
  $m = $sch.morning; $e = $sch.evening; $dm = Get-Derived $m; $de = Get-Derived $e
  if ($dm.any -and $de.any) {
    $last = Get-LastMin $m $dm
    if ($de.wake -lt $last) { $list.Add(@{ L = 'error'; T = ((T 'p_order') -f (Format-Min $de.wake), (Format-Min $last)) }) }
    # 晚上跑过午夜：要在第二天早上唤醒之前结束
    $eLast = Get-LastMin $e $de
    if ($eLast -gt 1440 -and ($eLast - 1440) -gt $dm.wake) { $list.Add(@{ L = 'error'; T = ((T 'p_nextday') -f (Format-Min $eLast), (Format-Min $dm.wake)) }) }
  }
  , $list
}

# ---------- 今天的完成/跳过标记 ----------
function Get-Flag([string]$dir) {
  $today = (Get-Date).ToString('yyyy-MM-dd')
  $skip = Test-Path (Join-Path $dir "skip-$today.flag")
  $donePath = Join-Path $dir "done-$today.flag"
  $done = $null
  if (Test-Path $donePath) {
    $txt = [string](Get-Content $donePath -Raw -ErrorAction SilentlyContinue)
    if ($txt -match '(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})') { $done = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', $null) }
    else { $done = (Get-Item $donePath).LastWriteTime }
  }
  [pscustomobject]@{ Skip = $skip; Done = $done }
}
function Test-TaskRunning([string]$name) {
  foreach ($r in $script:TaskRows) { if ($r.Name -eq $name) { return ($r.State -eq 'Running') } }
  $false
}
# 每个色块的状态：Kind = off / skip / ok / miss / run / wait / notneeded
function Get-BlockState([string]$slot, [string]$game, $sch) {
  $s = $sch.$slot; $d = Get-Derived $s; $de = Get-Derived $sch.evening
  $on = if ($game -eq 'bgi') { $s.bgiEnabled } else { $s.zzzEnabled }
  if (-not $on) { return @{ T = (T 'st_off'); K = 'off' } }
  $flag = if ($game -eq 'bgi') { Get-Flag $BgiDir } else { Get-Flag $ZzzDir }
  if ($flag.Skip) { return @{ T = (T 'st_skip'); K = 'skip' } }
  $start = if ($game -eq 'bgi') { $d.bgiStart } else { $d.zzzStart }
  $end = if ($game -eq 'bgi') { $d.bgiEnd } else { $d.zzzEnd }
  $eveStart = if ($game -eq 'bgi') { $de.bgiStart } else { $de.zzzStart }
  $task = if ($game -eq 'bgi') { if ($slot -eq 'morning') { 'BetterGI OneDragon Morning' } else { 'BetterGI OneDragon Backup' } }
          else { if ($slot -eq 'morning') { 'ZZZ OneDragon Daily 2330' } else { 'ZZZ OneDragon Backup' } }
  $now = Get-NowMin
  $doneMin = if ($flag.Done) { $flag.Done.Hour * 60 + $flag.Done.Minute } else { -1 }
  $running = Test-TaskRunning $task
  if ($slot -eq 'morning') {
    if ($flag.Done -and $doneMin -lt $eveStart) { return @{ T = ((T 'st_done') -f $flag.Done.ToString('HH:mm')); K = 'ok' } }
    if ($running) { return @{ T = (T 'st_run'); K = 'run' } }
    if ($now -ge $end) { return @{ T = (T 'st_miss'); K = 'miss' } }
    if ($now -ge $start) { return @{ T = (T 'st_run'); K = 'run' } }
    return @{ T = ''; K = 'wait' }
  }
  if ($flag.Done -and $doneMin -lt $eveStart) { return @{ T = (T 'st_notneeded'); K = 'notneeded' } }
  if ($flag.Done) { return @{ T = ((T 'st_bdone') -f $flag.Done.ToString('HH:mm')); K = 'ok' } }
  if ($running) { return @{ T = (T 'st_brun'); K = 'run' } }
  if ($now -ge $end) { return @{ T = (T 'st_miss'); K = 'miss' } }
  if ($now -ge $start) { return @{ T = (T 'st_brun'); K = 'run' } }
  $ms = $sch.morning; $dmo = Get-Derived $ms
  $mOn = if ($game -eq 'bgi') { $ms.bgiEnabled } else { $ms.zzzEnabled }
  $mEnd = if ($game -eq 'bgi') { $dmo.bgiEnd } else { $dmo.zzzEnd }
  if (-not $mOn -or $now -ge $mEnd) { return @{ T = (T 'st_willbackup'); K = 'wait' } }
  return @{ T = (T 'st_maybebackup'); K = 'wait' }
}

# 绝区零大概跑多久：用 ZZZ-Auto.log 里最近一次正常结束的时长
function Update-ZzzEstimate {
  $f = Join-Path $ZzzDir 'ZZZ-Auto.log'
  $best = $null
  if (Test-Path $f) {
    $start = $null
    foreach ($l in (Get-Content $f -Encoding UTF8 -Tail 600 -ErrorAction SilentlyContinue)) {
      if ($l -match '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\s+Starting ZZZ OneDragon') { $start = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', $null) }
      elseif ($start -and $l -match '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\s+ZZZ OneDragon finished, exit code 0') {
        $mins = ([datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', $null) - $start).TotalMinutes
        if ($mins -ge 3 -and $mins -le 240) { $best = [int][Math]::Ceiling($mins) }
        $start = $null
      }
    }
  }
  $script:Est = if ($best) { $best } else { 40 }
}

# ---------- 计划任务 ----------
function Get-ExpectedTasks($sch) {
  $rows = @()
  foreach ($slot in 'morning', 'evening') {
    $s = $sch.$slot; $d = Get-Derived $s
    $isM = ($slot -eq 'morning')
    $cn = if ($isM) { T 'morning' } else { T 'evening' }
    $bk = if ($isM) { '' } else { T 'backup_suffix' }
    $rows += [pscustomobject]@{ Label = ((T 't_wake') -f $cn); Name = $(if ($isM) { 'GameAuto Wake Morning' } else { 'GameAuto Wake Evening' }); Time = (Format-Min $d.wake); On = $d.any; Arg = '' }
    $rows += [pscustomobject]@{ Label = ((T 't_bgi') -f $cn, $bk); Name = $(if ($isM) { 'BetterGI OneDragon Morning' } else { 'BetterGI OneDragon Backup' }); Time = $s.bgiStart; On = [bool]$s.bgiEnabled; Arg = "-RunMinutes $($s.bgiMinutes)" }
    $rows += [pscustomobject]@{ Label = ((T 't_sync') -f $cn, $bk); Name = $(if ($isM) { 'auto-zzz HoYoLAB sync 2300' } else { 'auto-zzz HoYoLAB sync Backup' }); Time = (Format-Min $d.sync); On = [bool]$s.zzzEnabled; Arg = '' }
    $rows += [pscustomobject]@{ Label = ((T 't_zzz') -f $cn, $bk); Name = $(if ($isM) { 'ZZZ OneDragon Daily 2330' } else { 'ZZZ OneDragon Backup' }); Time = $s.zzzStart; On = [bool]$s.zzzEnabled; Arg = '' }
  }
  $rows
}
function Convert-Result([long]$code, $lastRun) {
  if (-not $lastRun -or $lastRun.Year -lt 2000) { return '' }
  switch ($code) {
    0 { T 'r_ok' }
    1 { T 'r_fail' }
    267009 { T 'r_running' }
    267011 { T 'r_never' }
    267014 { T 'r_stopped' }
    3221225786 { T 'r_interrupted' }
    2147750687 { T 'r_busy' }
    2147946720 { T 'r_nostart' }
    default { (T 'r_code') -f $code }
  }
}
function Update-Tasks {
  $rows = @()
  foreach ($e in (Get-ExpectedTasks $script:Saved)) {
    $t = Get-ScheduledTask -TaskName $e.Name -ErrorAction SilentlyContinue
    if (-not $t) {
      $rows += [pscustomobject]@{ Label = $e.Label; Name = $e.Name; Plan = (T 'not_registered'); OnText = '—'; Next = '—'; Last = '—'; Result = ''; Match = $false; State = ''; NextTime = $null }
      continue
    }
    $i = $t | Get-ScheduledTaskInfo
    $tr = @($t.Triggers)[0]
    $time = '?'
    if ($tr -and $tr.StartBoundary) { try { $time = ([datetime]$tr.StartBoundary).ToString('HH:mm') } catch {} }
    $on = [bool]($tr -and $tr.Enabled)
    $argOk = (-not $e.Arg) -or ([string]$t.Actions[0].Arguments -like "*$($e.Arg)*")
    $rows += [pscustomobject]@{
      Label = $e.Label; Name = $e.Name; Plan = $time; OnText = $(if ($on) { T 'on' } else { T 'off' })
      Next = $(if ($i.NextRunTime) { $i.NextRunTime.ToString('MM-dd HH:mm') } else { '—' })
      Last = $(if ($i.LastRunTime -and $i.LastRunTime.Year -gt 2000) { $i.LastRunTime.ToString('MM-dd HH:mm') } else { T 'r_never' })
      Result = (Convert-Result $i.LastTaskResult $i.LastRunTime)
      Match = (($time -eq $e.Time) -and ($on -eq [bool]$e.On) -and $argOk); State = [string]$t.State; NextTime = $i.NextRunTime
    }
  }
  $script:TaskRows = $rows
}

# 醒来后要不要登录（电源设置 CONSOLELOCK：0 = 从不）
function Get-SigninOnWake {
  try {
    $pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\0e796bdb-100d-47d6-a2d5-f7d2daa51f51'
    $v = (Get-ItemProperty $pol -Name ACSettingIndex -ErrorAction SilentlyContinue).ACSettingIndex
    if ($null -ne $v) { return [int]$v }
    $scheme = ((powercfg /getactivescheme) -join ' ') -replace '.*GUID:\s*([0-9a-fA-F-]{36}).*', '$1'
    $k = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes\$scheme\fea3413e-7e05-4911-9a71-700331f1c294\0e796bdb-100d-47d6-a2d5-f7d2daa51f51"
    $v = (Get-ItemProperty $k -Name ACSettingIndex -ErrorAction SilentlyContinue).ACSettingIndex
    if ($null -ne $v) { return [int]$v }
  } catch {}
  1
}

# ---------- 界面 ----------
# XAML 里的 {{key}} 在加载前换成当前语言的文字
$xamlText = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="{{win_title}}" Width="1040" Height="820" MinWidth="860" MinHeight="600"
        WindowStartupLocation="CenterScreen" FontFamily="{{font}}" FontSize="13" Background="#F3F5F8">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Padding" Value="12,5"/>
      <Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Cursor" Value="Hand"/>
    </Style>
    <Style TargetType="ComboBox">
      <Setter Property="Margin" Value="6,0,10,0"/>
      <Setter Property="MinWidth" Value="78"/>
      <Setter Property="MaxDropDownHeight" Value="320"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
    </Style>
    <Style TargetType="CheckBox">
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style TargetType="TextBlock">
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="White"/>
      <Setter Property="BorderBrush" Value="#E3E7ED"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="10"/>
      <Setter Property="Padding" Value="16,12"/>
      <Setter Property="Margin" Value="0,0,0,12"/>
    </Style>
  </Window.Resources>
  <DockPanel Margin="16,12,16,14">
    <Grid DockPanel.Dock="Top" Margin="2,0,2,10">
      <StackPanel>
        <TextBlock Text="{{app}}" FontSize="22" FontWeight="Bold" Foreground="#111827"/>
        <TextBlock x:Name="ClockText" Foreground="#4B5563" Margin="0,3,0,0"/>
      </StackPanel>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
        <Border x:Name="StateBadge" VerticalAlignment="Center" CornerRadius="14" Padding="14,6" Background="#E5E7EB">
          <TextBlock x:Name="StateText" FontWeight="SemiBold" Text="…"/>
        </Border>
        <Button x:Name="LangBtn" Content="{{lang_btn}}" Margin="10,0,0,0" Padding="10,4" VerticalAlignment="Center" ToolTip="中文 / English"/>
      </StackPanel>
    </Grid>
    <TabControl x:Name="Tabs" Padding="0" BorderThickness="0" Background="Transparent">
      <TabItem Header="{{tab_sched}}">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Background="#F3F5F8">
          <StackPanel Margin="0,12,4,4">
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <DockPanel>
                  <TextBlock DockPanel.Dock="Right" x:Name="MDerived" Foreground="#6B7280"/>
                  <TextBlock FontSize="16" FontWeight="Bold" Foreground="#111827"><Run Text="{{m_title}}"/><Run Text="{{m_sub}}" FontSize="13" FontWeight="Normal" Foreground="#6B7280"/></TextBlock>
                </DockPanel>
                <WrapPanel Margin="0,12,0,10">
                  <CheckBox x:Name="MBgiOn" Content="{{genshin}}"/>
                  <TextBlock Text="{{start}}" Margin="8,0,0,0"/><ComboBox x:Name="MBgiStart"/>
                  <TextBlock Text="{{run_for}}"/><ComboBox x:Name="MBgiMin" MinWidth="62"/><TextBlock Text="{{minutes}}" Margin="0,0,8,0"/>
                  <Button x:Name="MBgiChain" Content="{{chain_zzz}}" Padding="8,3" Margin="0,0,22,0" ToolTip="{{chain_zzz_tip}}"/>
                  <CheckBox x:Name="MZzzOn" Content="{{zzz}}"/>
                  <TextBlock Text="{{start}}" Margin="8,0,0,0"/><ComboBox x:Name="MZzzStart"/>
                  <Button x:Name="MChain" Content="{{chain}}" Padding="8,3" ToolTip="{{chain_tip}}"/>
                  <CheckBox x:Name="MSleep" Content="{{sleep_after}}" Margin="18,0,0,0" ToolTip="{{sleep_tip}}"/>
                </WrapPanel>
                <Border BorderBrush="#EEF1F5" BorderThickness="1" CornerRadius="8" Background="#FAFBFC">
                  <Canvas x:Name="MCanvas" Height="124" ClipToBounds="True"/>
                </Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <DockPanel>
                  <TextBlock DockPanel.Dock="Right" x:Name="EDerived" Foreground="#6B7280"/>
                  <TextBlock FontSize="16" FontWeight="Bold" Foreground="#111827"><Run Text="{{e_title}}"/><Run Text="{{e_sub}}" FontSize="13" FontWeight="Normal" Foreground="#6B7280"/></TextBlock>
                </DockPanel>
                <WrapPanel Margin="0,12,0,10">
                  <CheckBox x:Name="EBgiOn" Content="{{genshin}}"/>
                  <TextBlock Text="{{start}}" Margin="8,0,0,0"/><ComboBox x:Name="EBgiStart"/>
                  <TextBlock Text="{{run_for}}"/><ComboBox x:Name="EBgiMin" MinWidth="62"/><TextBlock Text="{{minutes}}" Margin="0,0,8,0"/>
                  <Button x:Name="EBgiChain" Content="{{chain_zzz}}" Padding="8,3" Margin="0,0,22,0" ToolTip="{{chain_zzz_tip}}"/>
                  <CheckBox x:Name="EZzzOn" Content="{{zzz}}"/>
                  <TextBlock Text="{{start}}" Margin="8,0,0,0"/><ComboBox x:Name="EZzzStart"/>
                  <Button x:Name="EChain" Content="{{chain}}" Padding="8,3" ToolTip="{{chain_tip}}"/>
                  <CheckBox x:Name="ESleep" Content="{{sleep_after}}" Margin="18,0,0,0" ToolTip="{{sleep_tip}}"/>
                </WrapPanel>
                <Border BorderBrush="#EEF1F5" BorderThickness="1" CornerRadius="8" Background="#FAFBFC">
                  <Canvas x:Name="ECanvas" Height="124" ClipToBounds="True"/>
                </Border>
              </StackPanel>
            </Border>
            <TextBlock x:Name="Problems" TextWrapping="Wrap" Margin="4,0,4,12"/>
            <StackPanel Orientation="Horizontal" Margin="2,0,0,0">
              <Button x:Name="ApplyBtn" Content="{{apply}}" FontWeight="SemiBold" Background="#2563EB" Foreground="White" BorderBrush="#1D4ED8" Padding="16,7"/>
              <Button x:Name="RevertBtn" Content="{{revert}}"/>
              <Button x:Name="DefaultBtn" Content="{{default}}"/>
            </StackPanel>
            <TextBlock Foreground="#6B7280" TextWrapping="Wrap" Margin="4,12,4,0" Text="{{note}}"/>
          </StackPanel>
        </ScrollViewer>
      </TabItem>
      <TabItem Header="{{tab_today}}">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Background="#F3F5F8">
          <StackPanel Margin="0,12,4,4">
            <Border Style="{StaticResource Card}">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="110"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="14"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
                <TextBlock Grid.Row="0" Text="{{genshin}}" FontSize="16" FontWeight="Bold" Foreground="#2563EB"/>
                <TextBlock Grid.Row="0" Grid.Column="1" x:Name="BgiToday" TextWrapping="Wrap" Margin="0,0,10,0"/>
                <StackPanel Grid.Row="0" Grid.Column="2" Orientation="Horizontal">
                  <Button x:Name="BgiSkip" Content="{{skip_today}}"/><Button x:Name="BgiUnskip" Content="{{unskip}}"/><Button x:Name="BgiUndone" Content="{{undone}}"/><Button x:Name="BgiRun" Content="{{run_now}}" Margin="0"/>
                </StackPanel>
                <TextBlock Grid.Row="2" Text="{{zzz}}" FontSize="16" FontWeight="Bold" Foreground="#D97706"/>
                <TextBlock Grid.Row="2" Grid.Column="1" x:Name="ZzzToday" TextWrapping="Wrap" Margin="0,0,10,0"/>
                <StackPanel Grid.Row="2" Grid.Column="2" Orientation="Horizontal">
                  <Button x:Name="ZzzSkip" Content="{{skip_today}}"/><Button x:Name="ZzzUnskip" Content="{{unskip}}"/><Button x:Name="ZzzUndone" Content="{{undone}}"/><Button x:Name="ZzzRun" Content="{{run_now}}" Margin="0"/>
                </StackPanel>
              </Grid>
            </Border>
            <Border Style="{StaticResource Card}">
              <DockPanel>
                <Button DockPanel.Dock="Right" x:Name="SigninBtn" Content="{{signin_btn}}" Margin="0" VerticalAlignment="Center"/>
                <StackPanel>
                  <TextBlock Text="{{signin_title}}" FontWeight="Bold" Margin="0,0,0,4"/>
                  <TextBlock x:Name="SigninText" TextWrapping="Wrap" Margin="0,0,12,0"/>
                </StackPanel>
              </DockPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <DockPanel Margin="0,0,0,8">
                  <Button DockPanel.Dock="Right" x:Name="RefreshBtn" Content="{{refresh}}" Margin="0"/>
                  <TextBlock Text="{{tasks}}" FontWeight="Bold"/>
                </DockPanel>
                <ListView x:Name="TaskList" BorderThickness="0" FontSize="13">
                  <ListView.View>
                    <GridView>
                      <GridViewColumn Header="{{col_item}}" Width="230" DisplayMemberBinding="{Binding Label}"/>
                      <GridViewColumn Header="{{col_time}}" Width="90" DisplayMemberBinding="{Binding Plan}"/>
                      <GridViewColumn Header="{{col_on}}" Width="55" DisplayMemberBinding="{Binding OnText}"/>
                      <GridViewColumn Header="{{col_next}}" Width="105" DisplayMemberBinding="{Binding Next}"/>
                      <GridViewColumn Header="{{col_last}}" Width="105" DisplayMemberBinding="{Binding Last}"/>
                      <GridViewColumn Header="{{col_result}}" Width="300" DisplayMemberBinding="{Binding Result}"/>
                    </GridView>
                  </ListView.View>
                </ListView>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>
      </TabItem>
      <TabItem Header="{{tab_log}}">
        <DockPanel Margin="0,12,0,0">
          <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="0,0,0,8">
            <ComboBox x:Name="LogPick" MinWidth="180" Margin="0,0,10,0"/>
            <Button x:Name="LogRefresh" Content="{{refresh}}"/>
            <Button x:Name="LogOpen" Content="{{open_folder}}"/>
          </StackPanel>
          <TextBox x:Name="LogBox" IsReadOnly="True" FontFamily="Consolas, Microsoft YaHei UI" FontSize="12"
                   VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" TextWrapping="NoWrap" Background="White" Padding="6"/>
        </DockPanel>
      </TabItem>
    </TabControl>
  </DockPanel>
</Window>
'@
$xamlText = [regex]::Replace($xamlText, '\{\{(\w+)\}\}', { param($mt) [System.Security.SecurityElement]::Escape((T $mt.Groups[1].Value)) })
[xml]$xaml = $xamlText
$win = [System.Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$ui = @{}
foreach ($n in 'ClockText', 'StateBadge', 'StateText', 'LangBtn', 'Tabs', 'MDerived', 'EDerived', 'MBgiOn', 'MBgiStart', 'MBgiMin', 'MZzzOn', 'MZzzStart', 'MChain', 'MBgiChain', 'MSleep', 'MCanvas',
               'EBgiOn', 'EBgiStart', 'EBgiMin', 'EZzzOn', 'EZzzStart', 'EChain', 'EBgiChain', 'ESleep', 'ECanvas', 'Problems', 'ApplyBtn', 'RevertBtn', 'DefaultBtn',
               'BgiToday', 'BgiSkip', 'BgiUnskip', 'BgiUndone', 'BgiRun', 'ZzzToday', 'ZzzSkip', 'ZzzUnskip', 'ZzzUndone', 'ZzzRun', 'SigninBtn', 'SigninText', 'RefreshBtn', 'TaskList',
               'LogPick', 'LogRefresh', 'LogOpen', 'LogBox') {
  $ui[$n] = $win.FindName($n)
}

# ---------- 画图工具 ----------
function New-Brush([string]$hex, [double]$opacity = 1) {
  $b = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString($hex))
  $b.Opacity = $opacity
  $b
}
function Add-Rect($cv, [double]$x, [double]$y, [double]$w, [double]$h, $fill, $stroke = $null, [double]$st = 0, [double]$r = 5, [string]$tip = '') {
  $rc = New-Object System.Windows.Shapes.Rectangle
  $rc.Width = [Math]::Max(2, $w); $rc.Height = $h; $rc.Fill = $fill; $rc.RadiusX = $r; $rc.RadiusY = $r
  if ($stroke) { $rc.Stroke = $stroke; $rc.StrokeThickness = $st }
  if ($tip) { $rc.ToolTip = $tip }
  [System.Windows.Controls.Canvas]::SetLeft($rc, $x); [System.Windows.Controls.Canvas]::SetTop($rc, $y)
  [void]$cv.Children.Add($rc)
}
function Add-Text($cv, [double]$x, [double]$y, [string]$text, $brush, [double]$size = 12, [bool]$bold = $false, [double]$maxW = 0, [string]$align = 'Left', $bg = $null) {
  $tb = New-Object System.Windows.Controls.TextBlock
  $tb.Text = $text; $tb.Foreground = $brush; $tb.FontSize = $size
  if ($bold) { $tb.FontWeight = [System.Windows.FontWeights]::SemiBold }
  if ($bg) { $tb.Background = $bg; $tb.Padding = New-Object System.Windows.Thickness(3, 0, 3, 0) }
  if ($maxW -gt 0) { $tb.MaxWidth = $maxW; $tb.TextTrimming = [System.Windows.TextTrimming]::CharacterEllipsis }
  $tb.IsHitTestVisible = $false
  if ($align -ne 'Left') {
    $tb.Measure((New-Object System.Windows.Size([double]::PositiveInfinity, [double]::PositiveInfinity)))
    if ($align -eq 'Center') { $x -= $tb.DesiredSize.Width / 2 } else { $x -= $tb.DesiredSize.Width }
  }
  [System.Windows.Controls.Canvas]::SetLeft($tb, $x); [System.Windows.Controls.Canvas]::SetTop($tb, $y)
  [void]$cv.Children.Add($tb)
}
function Add-Line($cv, [double]$x1, [double]$y1, [double]$x2, [double]$y2, $brush, [double]$t = 1, [double[]]$dash = $null) {
  $l = New-Object System.Windows.Shapes.Line
  $l.X1 = $x1; $l.Y1 = $y1; $l.X2 = $x2; $l.Y2 = $y2; $l.Stroke = $brush; $l.StrokeThickness = $t
  if ($dash) { $dc = New-Object System.Windows.Media.DoubleCollection; foreach ($v in $dash) { $dc.Add($v) }; $l.StrokeDashArray = $dc }
  $l.IsHitTestVisible = $false
  [void]$cv.Children.Add($l)
}
function Add-Dot($cv, [double]$x, [double]$y, [double]$size, $fill) {
  $e = New-Object System.Windows.Shapes.Ellipse
  $e.Width = $size; $e.Height = $size; $e.Fill = $fill; $e.IsHitTestVisible = $false
  [System.Windows.Controls.Canvas]::SetLeft($e, $x - $size / 2); [System.Windows.Controls.Canvas]::SetTop($e, $y - $size / 2)
  [void]$cv.Children.Add($e)
}
function TX([double]$m) { $script:TL.L + ($m - $script:TL.From) * $script:TL.W / $script:TL.Span }

$C = @{
  bgi = '#3B82F6'; bgiDark = '#1D4ED8'; zzz = '#F59E0B'; zzzDark = '#B45309'; off = '#D1D5DB'; muted = '#CBD5E1'
  ok = '#16A34A'; miss = '#DC2626'; wake = '#6366F1'; sync = '#10B981'; grid = '#E5E7EB'; text = '#374151'; sub = '#6B7280'; now = '#EF4444'
}

function Draw-Slot($cv, [string]$slot, $sch) {
  $cv.Children.Clear()
  $Wd = $cv.ActualWidth
  if ($Wd -lt 300) { return }
  $s = $sch.$slot; $d = Get-Derived $s
  $from = [Math]::Min($d.wake, [Math]::Min($d.bgiStart, $d.zzzStart)) - 10
  $to = [Math]::Max($d.bgiEnd, $d.zzzEnd) + 12
  if ($to - $from -lt 60) { $to = $from + 60 }
  $L = 64; $R = 16
  $script:TL = @{ L = $L; From = $from; Span = ($to - $from); W = ($Wd - $L - $R) }
  $yB = 30; $yZ = 64; $h = 28; $yAxis = 98

  # 跑道和刻度
  Add-Rect $cv $L $yB ($Wd - $L - $R) $h (New-Brush '#F1F3F6') $null 0 5
  Add-Rect $cv $L $yZ ($Wd - $L - $R) $h (New-Brush '#F1F3F6') $null 0 5
  Add-Text $cv 10 ($yB + 5) (T 'genshin') (New-Brush $C.bgiDark) 13 $true
  Add-Text $cv 10 ($yZ + 5) (T 'zzz') (New-Brush $C.zzzDark) 13 $true
  $span = $to - $from
  $step = if ($span -le 150) { 15 } elseif ($span -le 330) { 30 } else { 60 }
  $t = [Math]::Ceiling($from / $step) * $step
  while ($t -le $to) {
    $x = TX $t
    Add-Line $cv $x 26 $x ($yAxis - 2) (New-Brush $C.grid) 1 @(2, 3)
    Add-Text $cv $x ($yAxis + 3) (Format-Min $t) (New-Brush $C.sub) 11 $false 0 'Center'
    $t += $step
  }

  # 色块
  $games = @(
    @{ G = 'bgi'; On = $s.bgiEnabled; Y = $yB; A = $d.bgiStart; B = $d.bgiEnd; Col = $C.bgi; Name = (T 'genshin'); Label = "$(Format-Min $d.bgiStart)–$(Format-Min $d.bgiEnd)" },
    @{ G = 'zzz'; On = $s.zzzEnabled; Y = $yZ; A = $d.zzzStart; B = $d.zzzEnd; Col = $C.zzz; Name = (T 'zzz'); Label = ((T 'zzz_label') -f (Format-Min $d.zzzStart), $script:Est) }
  )
  foreach ($g in $games) {
    $st = Get-BlockState $slot $g.G $sch
    $x1 = TX $g.A; $x2 = TX $g.B; $w = $x2 - $x1
    $grey = $st.K -in 'off', 'skip', 'notneeded'
    if ($grey) { $fill = New-Brush $C.muted }
    elseif ($g.G -eq 'zzz') {
      $c0 = [System.Windows.Media.ColorConverter]::ConvertFromString($g.Col)
      $fill = New-Object System.Windows.Media.LinearGradientBrush
      $fill.StartPoint = New-Object System.Windows.Point(0, 0); $fill.EndPoint = New-Object System.Windows.Point(1, 0)
      $fill.GradientStops.Add((New-Object System.Windows.Media.GradientStop($c0, 0.55)))
      $fill.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.Color]::FromArgb(70, $c0.R, $c0.G, $c0.B), 1.0)))
    } else { $fill = New-Brush $g.Col }
    $stroke = $null; $sw = 0
    if ($st.K -eq 'miss') { $stroke = New-Brush $C.miss; $sw = 2.5 } elseif ($st.K -eq 'ok') { $stroke = New-Brush $C.ok; $sw = 2.5 } elseif ($st.K -eq 'run') { $stroke = New-Brush '#111827'; $sw = 2 }
    $text = if ($st.K -eq 'off') { "$($g.Name) · $(T 'st_off')" } elseif ($st.T) { "$($g.Label) · $($st.T)" } else { $g.Label }
    Add-Rect $cv $x1 $g.Y $w $h $fill $stroke $sw 5 "$($g.Name)$(T 'colon')$text"
    $fg = if ($grey) { New-Brush '#4B5563' } else { New-Brush '#FFFFFF' }
    if ($w -ge 90) {
      Add-Text $cv ($x1 + 8) ($g.Y + 5) $text $fg 12.5 $true ($w - 12)
    } else {
      # 色块太窄：字写在色块右边
      Add-Text $cv ($x2 + 6) ($g.Y + 5) $text (New-Brush $C.text) 12.5 $true ([Math]::Max(60, $Wd - $R - $x2 - 8))
    }
  }

  # 原神和绝区零重叠 = 冲突（两种顺序：先原神 / 先绝区零）
  $ov = Get-Overlap $s $d
  if ($ov) {
    $x1 = TX $ov.A; $x2 = TX $ov.B
    Add-Rect $cv $x1 ($yB - 3) ($x2 - $x1) ($yZ + $h - $yB + 6) (New-Brush $C.miss 0.16) (New-Brush $C.miss) 1.5 4 (T $ov.Tip)
    Add-Text $cv (($x1 + $x2) / 2) 6 (T 'overlap') (New-Brush $C.miss) 12 $true 0 'Center'
  }

  # 唤醒和同步标记
  if ($d.any) {
    $xw = TX $d.wake
    Add-Line $cv $xw 16 $xw ($yAxis - 2) (New-Brush $C.wake 0.7) 1.5 @(3, 2)
    Add-Dot $cv $xw 12 9 (New-Brush $C.wake)
    Add-Text $cv ($xw + 7) 3 ((T 'mark_wake') -f (Format-Min $d.wake)) (New-Brush $C.wake) 11.5 $true
  }
  if ($s.zzzEnabled) {
    $xs = TX $d.sync
    Add-Line $cv $xs 16 $xs ($yZ - 1) (New-Brush $C.sync 0.8) 1.5 @(3, 2)
    Add-Dot $cv $xs 12 9 (New-Brush $C.sync)
    $sx = $xs + 7; $al = 'Left'
    if ($d.any -and [Math]::Abs($xs - (TX $d.wake)) -lt 95) { $sx = $xs - 7; $al = 'Right' }
    Add-Text $cv $sx 3 ((T 'mark_sync') -f (Format-Min $d.sync)) (New-Brush $C.sync) 11.5 $true 0 $al
  }

  # 跑完睡眠：在最后一个游戏结束处画一个标记
  if ($s.sleepAfter -and $d.any) {
    $xe = TX (Get-LastMin $s $d)
    Add-Text $cv ($xe - 2) 3 (T 'mark_sleep') (New-Brush $C.wake) 11.5 $true 0 'Right'
  }

  # 现在
  $now = Get-NowMin
  if ($now -ge $from -and $now -le $to) {
    $xn = TX $now
    Add-Line $cv $xn 22 $xn ($yAxis + 2) (New-Brush $C.now) 2
    Add-Text $cv $xn ($yAxis + 3) ((T 'mark_now') -f (Format-Min $now)) (New-Brush $C.now) 11 $true 0 'Center' (New-Brush '#FFFFFF')
  }
}

# ---------- 界面 <-> 日程 ----------
$times = 0..287 | ForEach-Object { Format-Min ($_ * 5) }
$mins = 1..36 | ForEach-Object { [string]($_ * 5) }
foreach ($n in 'MBgiStart', 'MZzzStart', 'EBgiStart', 'EZzzStart') { foreach ($t in $times) { [void]$ui[$n].Items.Add($t) } }
foreach ($n in 'MBgiMin', 'EBgiMin') { foreach ($m in $mins) { [void]$ui[$n].Items.Add($m) } }

function Set-Combo($cb, [string]$value) {
  if (-not $cb.Items.Contains($value)) { [void]$cb.Items.Add($value) }
  $cb.SelectedItem = $value
}
function Set-UiSchedule($sch) {
  $script:Loading = $true
  try {
    foreach ($p in @(@('M', $sch.morning), @('E', $sch.evening))) {
      $k = $p[0]; $s = $p[1]
      $ui["${k}BgiOn"].IsChecked = [bool]$s.bgiEnabled
      $ui["${k}ZzzOn"].IsChecked = [bool]$s.zzzEnabled
      $ui["${k}Sleep"].IsChecked = [bool]$s.sleepAfter
      Set-Combo $ui["${k}BgiStart"] ([string]$s.bgiStart)
      Set-Combo $ui["${k}BgiMin"] ([string]$s.bgiMinutes)
      Set-Combo $ui["${k}ZzzStart"] ([string]$s.zzzStart)
    }
  } finally { $script:Loading = $false }
}
function Get-UiSlot([string]$k) {
  [pscustomobject]@{
    bgiEnabled = [bool]$ui["${k}BgiOn"].IsChecked
    bgiStart = [string]$ui["${k}BgiStart"].SelectedItem
    bgiMinutes = [int]$ui["${k}BgiMin"].SelectedItem
    zzzEnabled = [bool]$ui["${k}ZzzOn"].IsChecked
    zzzStart = [string]$ui["${k}ZzzStart"].SelectedItem
    sleepAfter = [bool]$ui["${k}Sleep"].IsChecked
  }
}
function Get-UiSchedule { [pscustomobject]@{ morning = (Get-UiSlot 'M'); evening = (Get-UiSlot 'E') } }
function Get-Key($sch) { $sch | ConvertTo-Json -Depth 4 -Compress }
function Test-Dirty { (Get-Key (Get-UiSchedule)) -ne (Get-Key $script:Saved) }

function Format-SlotLine($s) {
  $d = Get-Derived $s; $parts = @()
  if (-not $d.any) { return (T 'line_off') }
  $parts += (T 'line_wake') -f (Format-Min $d.wake)
  if ($s.bgiEnabled) { $parts += (T 'line_bgi') -f $s.bgiStart, $s.bgiMinutes }
  if ($s.zzzEnabled) { $parts += (T 'line_sync') -f (Format-Min $d.sync); $parts += (T 'line_zzz') -f $s.zzzStart }
  if ($s.sleepAfter) { $parts += T 'line_sleep' }
  $parts -join ' → '
}

function Update-Header {
  $n = Get-Date
  $next = $script:TaskRows | Where-Object { $_.NextTime } | Sort-Object NextTime | Select-Object -First 1
  $nextText = ''
  if ($next) {
    $day = if ($next.NextTime.Date -eq $n.Date) { T 'today' } elseif ($next.NextTime.Date -eq $n.Date.AddDays(1)) { T 'tomorrow' } else { $next.NextTime.ToString('MM-dd') }
    $nextText = (T 'next') -f $day, $next.NextTime.ToString('HH:mm'), $next.Label
  }
  $date = if ($script:Lang -eq 'zh') { "$($n.ToString('M月d日')) $($Week[[int]$n.DayOfWeek])" } else { $n.ToString('ddd, MMM d', $EnCulture) }
  $ui.ClockText.Text = (T 'clock') -f $date, $n.ToString('HH:mm'), $nextText

  $dirty = Test-Dirty
  $allMatch = @($script:TaskRows | Where-Object { -not $_.Match }).Count -eq 0 -and $script:TaskRows.Count -gt 0
  if ($dirty) { $ui.StateBadge.Background = New-Brush '#FEF3C7'; $ui.StateText.Foreground = New-Brush '#92400E'; $ui.StateText.Text = T 'badge_dirty' }
  elseif (-not $allMatch) { $ui.StateBadge.Background = New-Brush '#FEE2E2'; $ui.StateText.Foreground = New-Brush '#991B1B'; $ui.StateText.Text = T 'badge_notlive' }
  else { $ui.StateBadge.Background = New-Brush '#DCFCE7'; $ui.StateText.Foreground = New-Brush '#166534'; $ui.StateText.Text = T 'badge_ok' }
}

function Update-Schedule {
  $sch = Get-UiSchedule
  $dm = Get-Derived $sch.morning; $de = Get-Derived $sch.evening
  $ui.MDerived.Text = if ($dm.any) { ((T 'm_derived') -f (Format-Min $dm.wake)) + $(if ($sch.morning.zzzEnabled) { (T 'derived_sync') -f (Format-Min $dm.sync) }) } else { T 'slot_off' }
  $ui.EDerived.Text = if ($de.any) { ((T 'e_derived') -f (Format-Min $de.wake)) + $(if ($sch.evening.zzzEnabled) { (T 'derived_sync') -f (Format-Min $de.sync) }) } else { T 'slot_off' }
  foreach ($k in 'M', 'E') {
    $s = if ($k -eq 'M') { $sch.morning } else { $sch.evening }
    $ui["${k}BgiStart"].IsEnabled = [bool]$s.bgiEnabled
    $ui["${k}BgiMin"].IsEnabled = [bool]$s.bgiEnabled
    $ui["${k}ZzzStart"].IsEnabled = [bool]$s.zzzEnabled
    $ui["${k}Chain"].IsEnabled = [bool]($s.zzzEnabled -and $s.bgiEnabled)
    $ui["${k}BgiChain"].IsEnabled = [bool]($s.zzzEnabled -and $s.bgiEnabled)
  }
  Draw-Slot $ui.MCanvas 'morning' $sch
  Draw-Slot $ui.ECanvas 'evening' $sch
  $ui.Problems.Inlines.Clear()
  $probs = Get-Problems $sch
  if ($probs.Count -eq 0) {
    $ui.Problems.Inlines.Add((New-Object System.Windows.Documents.Run((T 'no_conflict')) -Property @{ Foreground = (New-Brush $C.ok) }))
  } else {
    $first = $true
    foreach ($p in $probs) {
      if (-not $first) { $ui.Problems.Inlines.Add((New-Object System.Windows.Documents.LineBreak)) }
      $first = $false
      $icon = if ($p.L -eq 'error') { '✗ ' } else { '⚠ ' }
      $col = if ($p.L -eq 'error') { $C.miss } else { '#B45309' }
      $ui.Problems.Inlines.Add((New-Object System.Windows.Documents.Run($icon + $p.T) -Property @{ Foreground = (New-Brush $col); FontWeight = [System.Windows.FontWeights]::SemiBold }))
    }
  }
  Update-Header
}

function Get-TodayText([string]$game) {
  $sch = $script:Saved
  $flag = if ($game -eq 'bgi') { Get-Flag $BgiDir } else { Get-Flag $ZzzDir }
  $m = $sch.morning; $e = $sch.evening
  $mOn = if ($game -eq 'bgi') { $m.bgiEnabled } else { $m.zzzEnabled }
  $eOn = if ($game -eq 'bgi') { $e.bgiEnabled } else { $e.zzzEnabled }
  $mStart = if ($game -eq 'bgi') { $m.bgiStart } else { $m.zzzStart }
  $eStart = if ($game -eq 'bgi') { $e.bgiStart } else { $e.zzzStart }
  $now = Get-NowMin
  if ($flag.Skip) { return @{ T = (T 'td_skip'); C = $C.sub } }
  if ($flag.Done) { return @{ T = ((T 'td_done') -f $flag.Done.ToString('HH:mm')); C = $C.ok } }
  if ($mOn -and $now -lt (ConvertTo-Min $mStart)) { return @{ T = ((T 'td_later') -f $mStart, $(if ($eOn) { (T 'td_later_bk') -f $eStart } else { '' })); C = $C.text } }
  if ($eOn -and $now -lt (ConvertTo-Min $eStart)) { return @{ T = ((T 'td_backup') -f $eStart); C = '#B45309' } }
  return @{ T = (T 'td_none'); C = $C.miss }
}

function Update-Today {
  foreach ($g in @(@('bgi', 'BgiToday', 'BgiSkip', 'BgiUnskip', 'BgiUndone'), @('zzz', 'ZzzToday', 'ZzzSkip', 'ZzzUnskip', 'ZzzUndone'))) {
    $r = Get-TodayText $g[0]
    $ui[$g[1]].Text = $r.T; $ui[$g[1]].Foreground = New-Brush $r.C
    $fl = Get-Flag $(if ($g[0] -eq 'bgi') { $BgiDir } else { $ZzzDir })
    $ui[$g[2]].IsEnabled = -not $fl.Skip; $ui[$g[3]].IsEnabled = $fl.Skip
    $ui[$g[4]].IsEnabled = [bool]$fl.Done
  }
  if ((Get-SigninOnWake) -eq 0) {
    $ui.SigninText.Text = T 'signin_ok'
    $ui.SigninText.Foreground = New-Brush $C.ok
  } else {
    $ui.SigninText.Text = T 'signin_bad'
    $ui.SigninText.Foreground = New-Brush $C.miss
  }
  $ui.TaskList.ItemsSource = $null
  $ui.TaskList.ItemsSource = @($script:TaskRows)
}

function Update-All {
  Update-ZzzEstimate
  Update-Tasks
  Update-Schedule
  Update-Today
}

# ---------- 日志页 ----------
$Logs = [ordered]@{}
$Logs[(T 'log_bgi')]   = @{ P = (Join-Path $BgiDir 'BetterGI-Auto.log'); E = 'Default' }
$Logs[(T 'log_zzz')]   = @{ P = (Join-Path $ZzzDir 'ZZZ-Auto.log'); E = 'UTF8' }
$Logs[(T 'log_wake')]  = @{ P = (Join-Path $Root 'PC-Wake.log'); E = 'Default' }
$Logs[(T 'log_sync')]  = @{ P = (Join-Path $ZzzDir 'Sync-Backup.log'); E = 'Default' }
$Logs[(T 'log_apply')] = @{ P = $ApplyResult; E = 'Default' }
foreach ($k in $Logs.Keys) { [void]$ui.LogPick.Items.Add($k) }
function Show-Log {
  $k = [string]$ui.LogPick.SelectedItem
  if (-not $k) { return }
  $f = $Logs[$k].P
  if (-not (Test-Path $f)) { $ui.LogBox.Text = (T 'log_missing') -f $f; return }
  $lines = if ($Logs[$k].E -eq 'UTF8') { Get-Content $f -Tail 400 -Encoding UTF8 } else { Get-Content $f -Tail 400 }
  $ui.LogBox.Text = ($lines -join "`r`n")
  $ui.LogBox.ScrollToEnd()
}

# ---------- 按钮 ----------
function Show-Msg([string]$text, [string]$kind = 'Information') {
  [void][System.Windows.MessageBox]::Show($win, $text, (T 'app'), 'OK', $kind)
}
function Confirm-Msg([string]$text) {
  [System.Windows.MessageBox]::Show($win, $text, (T 'app'), 'YesNo', 'Question') -eq 'Yes'
}
function Invoke-Safe([scriptblock]$sb) {
  try { & $sb } catch {
    ('{0} {1}' -f (Get-Date), $_.ToString()) | Out-File $ErrLog -Append -Encoding utf8
    Show-Msg ((T 'error') + $_.Exception.Message) 'Error'
  }
}
function On-Changed { if (-not $script:Loading) { Invoke-Safe { Update-Schedule } } }

foreach ($n in 'MBgiStart', 'MBgiMin', 'MZzzStart', 'EBgiStart', 'EBgiMin', 'EZzzStart') { $ui[$n].Add_SelectionChanged({ On-Changed }) }
foreach ($n in 'MBgiOn', 'MZzzOn', 'EBgiOn', 'EZzzOn', 'MSleep', 'ESleep') { $ui[$n].Add_Click({ On-Changed }) }
$ui.MCanvas.Add_SizeChanged({ On-Changed })
$ui.ECanvas.Add_SizeChanged({ On-Changed })

function Set-Chain([string]$k) {
  $s = Get-UiSlot $k
  $end = (ConvertTo-Min $s.bgiStart) + $s.bgiMinutes
  $end = [int]([Math]::Ceiling($end / 5) * 5)
  if ($end -ge 1440) { Show-Msg (T 'no_chain'); return }
  Set-Combo $ui["${k}ZzzStart"] (Format-Min $end)
}
# 原神紧接绝区零：原神开始 = 绝区零开始 + 估计时长，取整到 5 分钟
function Set-ChainZzz([string]$k) {
  $s = Get-UiSlot $k
  $end = (ConvertTo-Min $s.zzzStart) + $script:Est
  $end = [int]([Math]::Ceiling($end / 5) * 5)
  if ($end -ge 1440) { Show-Msg (T 'no_chain'); return }
  Set-Combo $ui["${k}BgiStart"] (Format-Min $end)
}
$ui.MBgiChain.Add_Click({ Invoke-Safe { Set-ChainZzz 'M' } })
$ui.EBgiChain.Add_Click({ Invoke-Safe { Set-ChainZzz 'E' } })
$ui.MChain.Add_Click({ Invoke-Safe { Set-Chain 'M' } })
$ui.EChain.Add_Click({ Invoke-Safe { Set-Chain 'E' } })
$ui.RevertBtn.Add_Click({ Invoke-Safe { Set-UiSchedule $script:Saved; Update-Schedule } })
$ui.DefaultBtn.Add_Click({ Invoke-Safe { Set-UiSchedule (New-DefaultSchedule); Update-Schedule } })

# 切换语言：存到 settings.json，关掉窗口后用新语言重新打开
function Switch-Language {
  if ((Test-Dirty) -and -not (Confirm-Msg (T 'lang_dirty'))) { return }
  $new = if ($script:Lang -eq 'zh') { 'en' } else { 'zh' }
  [pscustomobject]@{ language = $new } | ConvertTo-Json | Set-Content -Path $SettingsFile -Encoding UTF8
  $script:Relaunch = $true
  $win.Close()
}
$ui.LangBtn.Add_Click({ Invoke-Safe { Switch-Language } })

function Invoke-Apply {
  $sch = Get-UiSchedule
  $probs = Get-Problems $sch
  $errs = @($probs | Where-Object { $_.L -eq 'error' })
  if ($errs.Count) { Show-Msg ((T 'fix_first') + "`n`n" + (($errs | ForEach-Object { '• ' + $_.T }) -join "`n")) 'Warning'; return }
  $warns = @($probs | Where-Object { $_.L -eq 'warn' })
  if ($warns.Count -and -not (Confirm-Msg ((T 'reminder') + "`n`n" + (($warns | ForEach-Object { '• ' + $_.T }) -join "`n") + "`n`n" + (T 'save_anyway')))) { return }
  $sch | ConvertTo-Json -Depth 4 | Set-Content -Path $PendingFile -Encoding UTF8
  Remove-Item $ApplyResult -ErrorAction SilentlyContinue
  $ui.StateText.Text = T 'applying'
  $win.Cursor = [System.Windows.Input.Cursors]::Wait
  $win.Dispatcher.Invoke([action] {}, [System.Windows.Threading.DispatcherPriority]::Background)
  try {
    $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -WindowStyle Hidden -PassThru -Wait -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$ApplyScript`"")
  } catch {
    Remove-Item $PendingFile -ErrorAction SilentlyContinue
    $win.Cursor = $null
    Show-Msg (T 'uac_cancel') 'Warning'
    Update-All
    return
  }
  $win.Cursor = $null
  $lines = if (Test-Path $ApplyResult) { @(Get-Content $ApplyResult) } else { @((T 'no_result')) }
  if ($lines[0] -eq 'OK') {
    $script:Saved = Read-Schedule
    Show-Msg ((T 'applied') -f (Format-SlotLine $script:Saved.morning), (Format-SlotLine $script:Saved.evening))
  } else {
    Remove-Item $PendingFile -ErrorAction SilentlyContinue
    Show-Msg ((T 'apply_fail') + "`n`n" + ($lines -join "`n")) 'Error'
  }
  Update-All
}
$ui.ApplyBtn.Add_Click({ Invoke-Safe { Invoke-Apply } })

function Set-Skip([string]$dir, [bool]$on) {
  $f = Join-Path $dir ("skip-{0}.flag" -f (Get-Date).ToString('yyyy-MM-dd'))
  if ($on) { Set-Content -Path $f -Value ('skip set by GameAuto ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) -Encoding ascii }
  else { Remove-Item $f -ErrorAction SilentlyContinue }
  Update-All
}
# 取消今天的「已完成」：删掉 done-今天.flag，晚上补跑就会再跑
function Clear-Done([string]$dir, [string]$name) {
  if (-not (Confirm-Msg ((T 'q_undone') -f $name))) { return }
  Remove-Item (Join-Path $dir ("done-{0}.flag" -f (Get-Date).ToString('yyyy-MM-dd'))) -ErrorAction SilentlyContinue
  Update-All
}
$ui.BgiUndone.Add_Click({ Invoke-Safe { Clear-Done $BgiDir (T 'genshin') } })
$ui.ZzzUndone.Add_Click({ Invoke-Safe { Clear-Done $ZzzDir (T 'zzz') } })
$ui.BgiSkip.Add_Click({ Invoke-Safe { Set-Skip $BgiDir $true } })
$ui.BgiUnskip.Add_Click({ Invoke-Safe { Set-Skip $BgiDir $false } })
$ui.ZzzSkip.Add_Click({ Invoke-Safe { Set-Skip $ZzzDir $true } })
$ui.ZzzUnskip.Add_Click({ Invoke-Safe { Set-Skip $ZzzDir $false } })

function Start-Game([string]$game) {
  if ($game -eq 'bgi') {
    $task = 'BetterGI OneDragon Morning'
    $q = (T 'q_bgi') -f $script:Saved.morning.bgiMinutes
  } else {
    $task = 'ZZZ OneDragon Daily 2330'
    $q = T 'q_zzz'
  }
  if (-not (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue)) { Show-Msg (T 'task_missing') 'Warning'; return }
  if (-not (Confirm-Msg $q)) { return }
  Start-ScheduledTask -TaskName $task
  Start-Sleep -Seconds 2
  Update-All
}
$ui.BgiRun.Add_Click({ Invoke-Safe { Start-Game 'bgi' } })
$ui.ZzzRun.Add_Click({ Invoke-Safe { Start-Game 'zzz' } })
$ui.SigninBtn.Add_Click({ Invoke-Safe { Start-Process 'ms-settings:signinoptions' } })
$ui.RefreshBtn.Add_Click({ Invoke-Safe { Update-All } })
$ui.LogPick.Add_SelectionChanged({ Invoke-Safe { Show-Log } })
$ui.LogRefresh.Add_Click({ Invoke-Safe { Show-Log } })
$ui.LogOpen.Add_Click({ Invoke-Safe { $k = [string]$ui.LogPick.SelectedItem; if ($k) { Start-Process explorer.exe "/select,`"$($Logs[$k].P)`"" } } })

# ---------- 启动 ----------
$script:Saved = Read-Schedule
Set-UiSchedule $script:Saved
$ui.LogPick.SelectedIndex = 0
Update-ZzzEstimate
Update-Tasks

$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(60)
$timer.Add_Tick({ try { Update-All } catch {} })

if ($Snapshot) {
  # 自检：不显示窗口，把三个页面各渲染成一张 PNG
  $win.WindowStartupLocation = 'Manual'; $win.Left = -20000; $win.Top = -20000; $win.ShowInTaskbar = $false
  $win.Show()
  $content = $win.Content
  for ($i = 0; $i -lt 3; $i++) {
    $ui.Tabs.SelectedIndex = $i
    $win.UpdateLayout()
    Update-All
    $win.UpdateLayout()
    $w = [int]($content.ActualWidth + $content.Margin.Left + $content.Margin.Right)
    $h = [int]($content.ActualHeight + $content.Margin.Top + $content.Margin.Bottom)
    $bmp = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($w, $h, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
    $bg = New-Object System.Windows.Media.DrawingVisual
    $dc = $bg.RenderOpen(); $dc.DrawRectangle((New-Brush '#F3F5F8'), $null, (New-Object System.Windows.Rect(0, 0, $w, $h))); $dc.Close()
    $bmp.Render($bg); $bmp.Render($content)
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $fs = [System.IO.File]::Create("$Snapshot-$i.png"); $enc.Save($fs); $fs.Close()
  }
  $win.Close()
  return
}

$win.Add_ContentRendered({ Invoke-Safe { Update-All } })
$win.Add_Closed({ $timer.Stop(); try { $script:Mutex.ReleaseMutex() } catch {} })
$timer.Start()
[void]$win.ShowDialog()

if ($script:Relaunch) {
  $ps = Join-Path $PSHOME 'powershell.exe'
  Start-Process -FilePath (Join-Path $env:WINDIR 'System32\conhost.exe') -ArgumentList "--headless `"$ps`" -NoProfile -ExecutionPolicy Bypass -STA -File `"$SelfPath`""
}

} catch {
  ('{0} {1}' -f (Get-Date), ($_ | Out-String)) | Out-File $ErrLog -Append -Encoding utf8
  try { [void][System.Windows.MessageBox]::Show((T 'start_error') + "`n" + $_.Exception.Message + "`n`n" + (T 'details_in') + " $ErrLog", (T 'app')) } catch {}
}
