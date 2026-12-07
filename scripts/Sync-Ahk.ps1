[CmdletBinding()]
param(
    [switch]$Install,
    [string]$RepositoryPath = (Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Source\ahk-iamjaychong'),
    [string]$GitPath
)

$ErrorActionPreference = 'Stop'
$taskName = 'AutoHotkey Repository Sync'
$remote = 'https://github.com/iamjaychong/ahk-iamjaychong.git'
$syncHome = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'AutoHotkeyRepoSync'
$repository = [IO.Path]::GetFullPath($RepositoryPath)
$logFile = Join-Path $syncHome 'sync.log'
if (-not $GitPath) {
    $GitPath = (Get-Command git.exe -CommandType Application).Source
}

function Invoke-RepositoryGit {
    param([Parameter(Mandatory)][string[]]$GitArguments)
    $output = & $GitPath -C $repository @GitArguments
    if ($LASTEXITCODE -ne 0) {
        throw ('Git {0} failed with exit code {1}.' -f $GitArguments[0], $LASTEXITCODE)
    }
    $output
}

function Assert-Repository {
    $topLevel = Invoke-RepositoryGit -GitArguments @('rev-parse', '--show-toplevel')
    if ([IO.Path]::GetFullPath($topLevel).TrimEnd('\') -ne $repository.TrimEnd('\')) {
        throw 'The path must be the repository root.'
    }
    $origin = Invoke-RepositoryGit -GitArguments @('remote', 'get-url', 'origin')
    if ($origin -notin @($remote, ($remote -replace '\.git$', ''))) {
        throw 'The origin must be the public AutoHotkey GitHub repository.'
    }
    $branch = Invoke-RepositoryGit -GitArguments @('branch', '--show-current')
    if ($branch -cne 'main') {
        throw 'Switch to main before syncing.'
    }
}

function Write-SyncLog {
    param([string]$Message)
    if ((Test-Path -LiteralPath $logFile) -and (Get-Item -LiteralPath $logFile).Length -gt (256 * 1024)) {
        Move-Item -LiteralPath $logFile -Destination (Join-Path $syncHome 'sync.previous.log') -Force
    }
    Add-Content -LiteralPath $logFile -Value ('{0:o} {1}' -f (Get-Date), $Message)
}

New-Item -Path $syncHome -ItemType Directory -Force | Out-Null
if ($Install) {
    Assert-Repository
    $installedScript = Join-Path $syncHome 'Sync-Ahk.ps1'
    if ($PSCommandPath -ne $installedScript) {
        Copy-Item -LiteralPath $PSCommandPath -Destination $installedScript -Force
    }
    $engine = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path -LiteralPath $engine)) {
        throw 'Run installation from Windows PowerShell 5.1.'
    }
    $arguments = '-NoProfile -NonInteractive -File "{0}" -RepositoryPath "{1}" -GitPath "{2}"' -f $installedScript, $repository.TrimEnd('\'), $GitPath
    $action = New-ScheduledTaskAction -Execute $engine -Argument $arguments -WorkingDirectory $syncHome
    $trigger = New-ScheduledTaskTrigger -Daily -At ([DateTime]::Today.AddHours(9).AddMinutes(15))
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 5) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
    Start-ScheduledTask -TaskName $taskName
    Write-Output ('Installed {0}. The first run has been requested. Log: {1}' -f $taskName, $logFile)
    exit 0
}

$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'Never'
try {
    Assert-Repository
    $changes = Invoke-RepositoryGit -GitArguments @('status', '--porcelain', '--untracked-files=normal')
    if ($changes) {
        Write-SyncLog 'Skipped because local changes are present.'
        exit 0
    }
    $old = Invoke-RepositoryGit -GitArguments @('rev-parse', 'HEAD')
    $null = Invoke-RepositoryGit -GitArguments @('pull', '--ff-only', '--no-rebase', '--no-recurse-submodules', 'origin', 'main')
    $new = Invoke-RepositoryGit -GitArguments @('rev-parse', 'HEAD')
    if ($old -eq $new) {
        Write-SyncLog 'Already up to date.'
    } else {
        Write-SyncLog ('Updated to {0}.' -f $new.Substring(0, 12))
    }
} catch {
    Write-SyncLog ('Sync stopped. ' + $_.Exception.Message)
    exit 1
}
