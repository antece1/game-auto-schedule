# Game Auto Schedule

A small Windows desktop app that runs your daily game automation on a schedule:

- **Genshin Impact** through [BetterGI](https://github.com/babalae/better-genshin-impact) one-dragon
- **Zenless Zone Zero** through [ZZZ OneDragon](https://github.com/OneDragon-Anything/ZenlessZoneZero-OneDragon)

It shows both runs on a timeline, lets you change the times, and registers the Windows Task Scheduler jobs for you. If the morning run does not finish, an evening backup run tries again. The PC is woken from sleep before each run and put back to sleep afterwards.

The interface is in **English by default**. Click **中文** in the top-right corner to switch to Chinese (and **English** to switch back). The choice is saved in `C:\GameAuto\settings.json`.

![Schedule tab](docs/schedule.png)
![Today tab](docs/today.png)

## What it does

| Time (default) | Job | What runs |
| --- | --- | --- |
| 07:55 | GameAuto Wake Morning | `PC-Wake.ps1`: wakes the PC and keeps it awake during the runs |
| 08:00 | BetterGI OneDragon Morning | `BetterGI-Auto.ps1`: BetterGI one-dragon for 30 min, then closes Genshin |
| 08:25 | auto-zzz HoYoLAB sync 2300 | optional HoYoLAB data sync before ZZZ |
| 08:30 | ZZZ OneDragon Daily 2330 | `ZZZ-Auto.ps1`: closes Genshin, runs ZZZ OneDragon, closes the game |
| 22:25 – 23:05 | the same four jobs as "Backup" | run only for a game whose morning run did not finish |

- Wake-up = 5 min before the first game; sync = 5 min before ZZZ.
- Either game can go first. ZZZ closes Genshin when it starts; when ZZZ goes first, Genshin waits until the ZZZ run has finished (**After ZZZ** / **After Genshin** set the second start time for you).
- ZZZ has a time limit of 180 min, so a stuck run cannot go on forever: after that, ZZZ OneDragon and the game are closed. A run stopped this way does not count as finished, so the evening backup runs it again. A Genshin run scheduled after ZZZ waits until ZZZ has ended.
- A game counts as finished when its script writes `done-YYYY-MM-DD.flag`. **Skip today** writes `skip-YYYY-MM-DD.flag`. ZZZ OneDragon exits with code 0 even when the run failed or was stopped with its hotkey, so the ZZZ script also reads OneDragon's `.log\log.txt` and writes the flag only if the run ended with success. The Genshin script writes its flag only if BetterGI's own log shows that one-dragon started at least one task (if Genshin never gets past the start screen, the run does not count).
- **Sleep when done** (one checkbox per part): after the runs, once nobody has used the PC for 5 minutes, it goes to sleep, even if it was already on. With the box off, the PC only goes back to sleep if it was woken up for the runs.
- The evening backup may run past midnight (for example 22:30 for 180 min, until 01:30), as long as it ends before the next morning's wake-up.
- The app checks the times for overlaps and problems before saving.

## Requirements

- Windows 10/11 with Windows PowerShell 5.1 (built in).
- BetterGI installed at `C:\Program Files\BetterGI\BetterGI.exe` with a one-dragon config selected.
- ZZZ OneDragon with its Python environment. The scripts use `C:\ZZZ-OneDragon-antece` — change `$root` in `ZZZ-Auto\ZZZ-Auto.ps1` and `ZZZ-Auto\Sync-Backup.ps1`, and `$antece` in `GameAuto\Apply-Schedule.ps1`, if yours is somewhere else.
- The PC must **sleep** at night, not shut down.
- Set **Settings → Accounts → Sign-in options → "If you've been away, when should Windows require you to sign in again?" → Never**. Otherwise a wake-up stops at the lock screen and the games cannot be controlled. The **Today** tab shows whether this is set.
- Do not switch the monitor off with its power button while ZZZ runs. A DisplayPort monitor that is switched off can disconnect from Windows, and ZZZ OneDragon's mouse clicks (foreground mode) then no longer reach the game, while screenshots and keys still work. `ZZZ-Auto.log` notes when the monitor goes off during a run.

## Install

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1
```

This copies the scripts to `C:\GameAuto`, `C:\BetterGI-Auto` and `C:\ZZZ-Auto` and puts a **Game Auto Schedule** shortcut on the desktop. Open it, adjust the times and click **Save & apply** (one admin prompt; it registers the 8 scheduled jobs).

## Files

| Path | Purpose |
| --- | --- |
| `GameAuto/GameAuto.ps1` | the desktop app (WPF). Must stay UTF-8 **with BOM**. |
| `GameAuto/Apply-Schedule.ps1` | run elevated by the app; registers the scheduled jobs from `schedule.json` |
| `GameAuto/PC-Wake.ps1` | wakes the PC, keeps it awake, puts it back to sleep |
| `BetterGI-Auto/BetterGI-Auto.ps1` | Genshin run |
| `ZZZ-Auto/ZZZ-Auto.ps1` | ZZZ run |
| `ZZZ-Auto/Sync-Backup.ps1` | evening HoYoLAB sync, only when needed |

Self-check without opening a window: `powershell -STA -File C:\GameAuto\GameAuto.ps1 -Snapshot C:\temp\shot -Lang en` saves one PNG per tab.

---

## 中文说明

游戏自动日程：每天定时自动跑原神（BetterGI 一条龙）和绝区零（OneDragon 一条龙），早上没跑完的晚上自动补跑，并在运行前把电脑从睡眠唤醒。界面默认英文，点右上角「中文」切换。安装：运行 `Install.ps1`，然后打开桌面上的 **Game Auto Schedule**，调整时间后点「保存并应用」。
