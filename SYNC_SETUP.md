# One-time AutoHotkey repo sync on Windows

The scheduled task fast-forwards the local checkout of this public repo at 09:15 local laptop time, while you are signed in. It requests a catch-up run when available. It skips a checkout with local changes and refuses to merge divergent branches. The task pulls files without starting, reloading, or replacing a running AutoHotkey session.

## Install once

1. Install Git for Windows if needed. Open **Windows PowerShell** as your normal Windows user. Use the checkout you want to sync. For a new checkout, run:

   ```powershell
   New-Item -ItemType Directory -Force (Join-Path $env:USERPROFILE 'Source') | Out-Null
   git clone https://github.com/iamjaychong/ahk-iamjaychong.git (Join-Path $env:USERPROFILE 'Source\ahk-iamjaychong')
   Set-Location (Join-Path $env:USERPROFILE 'Source\ahk-iamjaychong')
   ```

   For an existing checkout, open its root and update `main` once with `git pull --ff-only origin main` after this PR is merged.

2. From that checkout, run:

   ```powershell
   .\scripts\Sync-Ahk.ps1 -Install -RepositoryPath (Get-Location).Path
   ```

   If PowerShell flags a script downloaded as a ZIP, review it and unblock that file with `Unblock-File -LiteralPath .\scripts\Sync-Ahk.ps1` before rerunning. A policy that forbids local scripts still applies.

3. After the status in **Task Scheduler → Task Scheduler Library → AutoHotkey Repository Sync** stops showing **Running**, check:

   ```powershell
   Get-ScheduledTaskInfo -TaskName 'AutoHotkey Repository Sync' |
       Select-Object LastRunTime, LastTaskResult, NextRunTime
   Get-Content (Join-Path $env:LOCALAPPDATA 'AutoHotkeyRepoSync\sync.log') -Tail 10
   ```

   The first log entry should say **Already up to date** or list the updated commit. A skipped run gives the reason in the log. If Git reports divergence, inspect and preserve local changes before reconciling them. The task never resets or pushes the checkout.

The installed scheduler script is copied under `%LOCALAPPDATA%\AutoHotkeyRepoSync` and stays independent of later repo pulls. Run the same install command to update its installed copy. To remove the schedule, run `Unregister-ScheduledTask -TaskName 'AutoHotkey Repository Sync' -Confirm:$false`. The checkout stays available.
