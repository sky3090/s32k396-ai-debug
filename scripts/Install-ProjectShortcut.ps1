[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,

    [string]$ShortcutName = 'ai-debug.cmd',

    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot '_common.ps1')

$resolvedProjectRoot = $null
if (Test-Path -LiteralPath (Join-Path $ProjectRoot 'default.gpj')) {
    $resolvedProjectRoot = Resolve-S32ExistingPath -Path $ProjectRoot -Label 'Project root'
} else {
    $resolvedProjectRoot = Get-S32RepoRoot -StartPath $ProjectRoot
}

$toolDir = Join-Path $resolvedProjectRoot 'tool'
[void](New-Item -ItemType Directory -Path $toolDir -Force)

$shortcutPath = Join-Path $toolDir $ShortcutName
if ((Test-Path -LiteralPath $shortcutPath) -and (-not $Force)) {
    throw "Shortcut already exists: $shortcutPath. Pass -Force to overwrite it."
}

$skillScripts = $PSScriptRoot
$ozoneScript = Join-Path $skillScripts 'Invoke-OzoneSession.ps1'
$sendScript = Join-Path $skillScripts 'Send-OzoneCommand.ps1'
$jlinkScript = Join-Path $skillScripts 'Invoke-JLinkFlash.ps1'
$captureScript = Join-Path $skillScripts 'Capture-OzoneState.ps1'

$batchLines = @(
    '@echo off',
    'setlocal EnableDelayedExpansion',
    '',
    ('set "OZONE_SCRIPT=' + $ozoneScript + '"'),
    ('set "SEND_SCRIPT=' + $sendScript + '"'),
    ('set "JLINK_SCRIPT=' + $jlinkScript + '"'),
    ('set "CAPTURE_SCRIPT=' + $captureScript + '"'),
    '',
    'if "%~1"=="" goto :help',
    '',
    'set "ACTION=%~1"',
    'shift',
    'set "FORWARD_ARGS="',
    'call :collect_args %1 %2 %3 %4 %5 %6 %7 %8 %9',
    '',
    'if /I "%ACTION%"=="debug" goto :debug',
    'if /I "%ACTION%"=="flash" goto :flash',
    'if /I "%ACTION%"=="open" goto :open',
    'if /I "%ACTION%"=="attach" goto :attach',
    'if /I "%ACTION%"=="attach-halt" goto :attach_halt',
    'if /I "%ACTION%"=="halt" goto :halt',
    'if /I "%ACTION%"=="reset" goto :reset',
    'if /I "%ACTION%"=="go" goto :go',
    'if /I "%ACTION%"=="status" goto :status',
    'if /I "%ACTION%"=="regs" goto :regs',
    'if /I "%ACTION%"=="fault" goto :fault',
    'if /I "%ACTION%"=="stack" goto :stack',
    'if /I "%ACTION%"=="snapshot" goto :snapshot',
    'if /I "%ACTION%"=="dry-run" goto :dry_run',
    'if /I "%ACTION%"=="jlink-flash" goto :jlink_flash',
    'if /I "%ACTION%"=="send" goto :send',
    'if /I "%ACTION%"=="help" goto :help',
    'if /I "%ACTION%"=="-h" goto :help',
    'if /I "%ACTION%"=="--help" goto :help',
    '',
    'echo Unknown action: %ACTION%',
    'echo.',
    'goto :help',
    '',
    ':debug',
    'powershell -ExecutionPolicy Bypass -File "%OZONE_SCRIPT%" -Action debug !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':flash',
    'powershell -ExecutionPolicy Bypass -File "%OZONE_SCRIPT%" -Action flash !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':open',
    'powershell -ExecutionPolicy Bypass -File "%OZONE_SCRIPT%" -Action open !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':attach',
    'powershell -ExecutionPolicy Bypass -File "%OZONE_SCRIPT%" -Action attach !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':attach_halt',
    'powershell -ExecutionPolicy Bypass -File "%OZONE_SCRIPT%" -Action attach-halt !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':halt',
    'powershell -ExecutionPolicy Bypass -File "%SEND_SCRIPT%" -Command "Debug.Halt();" !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':reset',
    'powershell -ExecutionPolicy Bypass -File "%SEND_SCRIPT%" -Command "Debug.Reset();" !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':go',
    'powershell -ExecutionPolicy Bypass -File "%SEND_SCRIPT%" -Command "Debug.Continue();" !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':status',
    'powershell -ExecutionPolicy Bypass -File "%CAPTURE_SCRIPT%" -Action status !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':regs',
    'powershell -ExecutionPolicy Bypass -File "%CAPTURE_SCRIPT%" -Action regs !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':fault',
    'powershell -ExecutionPolicy Bypass -File "%CAPTURE_SCRIPT%" -Action fault !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':stack',
    'powershell -ExecutionPolicy Bypass -File "%CAPTURE_SCRIPT%" -Action stack !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':snapshot',
    'powershell -ExecutionPolicy Bypass -File "%CAPTURE_SCRIPT%" -Action snapshot !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':dry_run',
    'powershell -ExecutionPolicy Bypass -File "%OZONE_SCRIPT%" -Action debug -DryRun !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':jlink_flash',
    'powershell -ExecutionPolicy Bypass -File "%JLINK_SCRIPT%" !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':send',
    'powershell -ExecutionPolicy Bypass -File "%SEND_SCRIPT%" !FORWARD_ARGS!',
    'exit /b %errorlevel%',
    '',
    ':collect_args',
    'if "%~1"=="" exit /b 0',
    'if defined FORWARD_ARGS (',
    '    set "FORWARD_ARGS=!FORWARD_ARGS! "%~1""',
    ') else (',
    '    set "FORWARD_ARGS="%~1""',
    ')',
    'shift',
    'goto :collect_args',
    '',
    ':help',
    'echo AI debug shortcut for S32K396 + J-Link + Ozone',
    'echo.',
    'echo Usage:',
    'echo   tool\ai-debug.cmd debug [PowerShell args]',
    'echo   tool\ai-debug.cmd flash [PowerShell args]',
    'echo   tool\ai-debug.cmd status [PowerShell args]',
    'echo   tool\ai-debug.cmd fault [PowerShell args]',
    'echo   tool\ai-debug.cmd snapshot [PowerShell args]',
    'echo   tool\ai-debug.cmd dry-run [PowerShell args]',
    'echo   tool\ai-debug.cmd jlink-flash [PowerShell args]',
    'echo.',
    'echo Notes:',
    'echo   - snapshot writes text files under .codex\debug-sessions',
    'echo   - jlink-flash needs JLink.exe installed',
    'exit /b 0'
)

Set-Content -LiteralPath $shortcutPath -Value ($batchLines -join [Environment]::NewLine) -Encoding ASCII

[pscustomobject]@{
    ProjectRoot = $resolvedProjectRoot
    ShortcutPath = $shortcutPath
    SkillScripts = $skillScripts
}
