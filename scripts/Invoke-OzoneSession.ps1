[CmdletBinding()]
param(
    [ValidateSet('open', 'debug', 'flash', 'attach', 'attach-halt')]
    [string]$Action = 'debug',

    [string]$ProjectRoot,

    [string]$ProgramFile,

    [string]$ProjectFile,

    [string]$OzoneExe,

    [string]$Device = 'S32K396_M7_0',

    [ValidateSet('USB', 'IP')]
    [string]$HostInterface = 'USB',

    [string]$ProbeId = '0',

    [ValidateSet('SWD', 'JTAG')]
    [string]$TargetInterface = 'SWD',

    [int]$SpeedKhz = 4000,

    [int]$Port = 19020,

    [string]$JLinkScriptFile,

    [string]$StartupSymbol = 'main_core0',

    [string[]]$Command,

    [switch]$ContinueAfterStart,

    [switch]$KeepOpen,

    [switch]$DryRun
)

. (Join-Path $PSScriptRoot '_common.ps1')

$resolvedProjectRoot = if ($ProjectRoot) {
    Resolve-S32ExistingPath -Path $ProjectRoot -Label 'Project root'
} else {
    try {
        Get-S32RepoRoot -StartPath (Get-Location).Path
    } catch {
        Get-S32RepoRoot -StartPath $PSScriptRoot
    }
}

$resolvedProgramFile = Resolve-S32ProgramFile -ProjectRoot $resolvedProjectRoot -ProgramFile $ProgramFile
$resolvedProjectFile = Resolve-S32OzoneProjectFile -ProjectRoot $resolvedProjectRoot -ProgramFile $resolvedProgramFile -ProjectFile $ProjectFile -Device $Device
$resolvedOzoneExe = Resolve-OzoneExe -OzoneExe $OzoneExe
$resolvedProbeId = Resolve-S32ProbeId -HostInterface $HostInterface -ProbeId $ProbeId

$null = Write-S32OzoneProjectFile `
    -ProjectRoot $resolvedProjectRoot `
    -ProgramFile $resolvedProgramFile `
    -ProjectFile $resolvedProjectFile `
    -HostInterface $HostInterface `
    -ProbeId $resolvedProbeId `
    -TargetInterface $TargetInterface `
    -SpeedKhz $SpeedKhz `
    -Device $Device `
    -JLinkScriptFile $JLinkScriptFile `
    -StartupSymbol $StartupSymbol

$ozoneArguments = @(
    $resolvedProjectFile,
    '-port',
    $Port.ToString()
)

$socketCommands = @()
switch ($Action) {
    'open' {
    }
    'debug' {
        $socketCommands += 'Debug.SetConnectMode(CM_DOWNLOAD_RESET);'
        $socketCommands += 'Debug.Start();'
        if ($ContinueAfterStart) {
            $socketCommands += 'Debug.Continue();'
        }
    }
    'flash' {
        $socketCommands += 'Debug.SetConnectMode(CM_DOWNLOAD_RESET);'
        $socketCommands += 'Debug.Start();'
        $socketCommands += 'Debug.Continue();'
        if (-not $KeepOpen) {
            $socketCommands += 'Debug.Disconnect();'
            $socketCommands += 'File.Exit();'
        }
    }
    'attach' {
        $socketCommands += 'Debug.SetConnectMode(CM_ATTACH);'
        $socketCommands += 'Debug.Start();'
        if ($ContinueAfterStart) {
            $socketCommands += 'Debug.Continue();'
        }
    }
    'attach-halt' {
        $socketCommands += 'Debug.SetConnectMode(CM_ATTACH_HALT);'
        $socketCommands += 'Debug.Start();'
        if ($ContinueAfterStart) {
            $socketCommands += 'Debug.Continue();'
        }
    }
}

if ($Command) {
    $socketCommands += $Command
}

$summary = [pscustomobject]@{
    Action          = $Action
    ProjectRoot     = $resolvedProjectRoot
    ProgramFile     = $resolvedProgramFile
    ProjectFile     = $resolvedProjectFile
    OzoneExe        = $resolvedOzoneExe
    Device          = $Device
    HostInterface   = $HostInterface
    ProbeId         = $resolvedProbeId
    TargetInterface = $TargetInterface
    SpeedKhz        = $SpeedKhz
    Port            = $Port
    StartupSymbol   = $StartupSymbol
    CommandLine     = (Format-S32CommandLine -Executable $resolvedOzoneExe -Arguments $ozoneArguments)
    SocketCommands  = $socketCommands
}

if ($DryRun) {
    $summary
    return
}

$process = Start-Process -FilePath $resolvedOzoneExe -ArgumentList $ozoneArguments -PassThru

if ($socketCommands.Count -eq 0) {
    $summary | Add-Member -NotePropertyName ProcessId -NotePropertyValue $process.Id
    $summary
    return
}

$responses = Invoke-S32OzoneSocketCommands -Commands $socketCommands -Port $Port -TimeoutSec 25
$summary | Add-Member -NotePropertyName ProcessId -NotePropertyValue $process.Id
$summary | Add-Member -NotePropertyName Responses -NotePropertyValue $responses
$summary

