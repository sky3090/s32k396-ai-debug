[CmdletBinding()]
param(
    [string]$ProjectRoot,

    [string]$ProgramFile,

    [string]$JLinkExe,

    [string]$Device = 'S32K396_M7_0',

    [ValidateSet('USB', 'IP')]
    [string]$HostInterface = 'USB',

    [string]$ProbeId = '0',

    [ValidateSet('SWD', 'JTAG')]
    [string]$TargetInterface = 'SWD',

    [int]$SpeedKhz = 4000,

    [switch]$KeepHalted,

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
$resolvedJLinkExe = $null
$jlinkResolutionError = $null
try {
    $resolvedJLinkExe = Resolve-JLinkExe -JLinkExe $JLinkExe
} catch {
    $jlinkResolutionError = $_.Exception.Message
    if (-not $DryRun) {
        throw
    }
}
$resolvedProbeId = Resolve-S32ProbeId -HostInterface $HostInterface -ProbeId $ProbeId

$artifactLabel = Get-S32ArtifactLabel -ProgramFile $resolvedProgramFile
$commandFile = [System.IO.Path]::GetFullPath((Join-Path $resolvedProjectRoot ".codex\ozone\jlink\$artifactLabel-flash.jlink"))
Ensure-S32ParentDirectory -Path $commandFile

$jlinkCommands = @(
    'r',
    'h',
    ('loadfile "{0}"' -f $resolvedProgramFile)
)

if ($KeepHalted) {
    $jlinkCommands += 'r'
    $jlinkCommands += 'h'
} else {
    $jlinkCommands += 'r'
    $jlinkCommands += 'g'
}

$jlinkCommands += 'exit'
Set-Content -LiteralPath $commandFile -Value ($jlinkCommands -join "`r`n") -Encoding ASCII

$arguments = @(
    '-Device', $Device,
    '-If', $TargetInterface,
    '-Speed', $SpeedKhz.ToString(),
    '-AutoConnect', '1',
    '-ExitOnError', '1',
    '-NoGui', '1'
)

if ($HostInterface -eq 'USB') {
    $arguments += @('-USB', $resolvedProbeId)
} else {
    $arguments += @('-IP', $resolvedProbeId)
}

$arguments += @('-CommandFile', $commandFile)

$summary = [pscustomobject]@{
    ProjectRoot     = $resolvedProjectRoot
    ProgramFile     = $resolvedProgramFile
    CommandFile     = $commandFile
    JLinkExe        = $resolvedJLinkExe
    JLinkStatus     = if ($resolvedJLinkExe) { 'resolved' } else { $jlinkResolutionError }
    Device          = $Device
    HostInterface   = $HostInterface
    ProbeId         = $resolvedProbeId
    TargetInterface = $TargetInterface
    SpeedKhz        = $SpeedKhz
    KeepHalted      = [bool]$KeepHalted
    CommandLine     = if ($resolvedJLinkExe) {
        Format-S32CommandLine -Executable $resolvedJLinkExe -Arguments $arguments
    } else {
        $null
    }
}

if ($DryRun) {
    $summary
    return
}

$process = Start-Process -FilePath $resolvedJLinkExe -ArgumentList $arguments -Wait -PassThru
$summary | Add-Member -NotePropertyName ExitCode -NotePropertyValue $process.ExitCode
$summary

