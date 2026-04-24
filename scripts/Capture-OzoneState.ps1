[CmdletBinding()]
param(
    [ValidateSet('status', 'regs', 'fault', 'stack', 'snapshot')]
    [string]$Action = 'snapshot',

    [string]$ProjectRoot,

    [string]$ProgramFile,

    [string]$ProjectFile,

    [string]$Device = 'S32K396_M7_0',

    [int]$Port = 19020,

    [int]$StackWords = 32,

    [string]$OutputDir,

    [switch]$NoHalt,

    [switch]$DryRun
)

. (Join-Path $PSScriptRoot '_common.ps1')

function Invoke-QueryBatch {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Commands
    )

    return Invoke-S32OzoneSocketCommands -Commands $Commands -Port $Port -TimeoutSec 20
}

function Convert-ResponsesToMap {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Responses
    )

    $map = @{}
    foreach ($response in $Responses) {
        $map[$response.Command] = $response.Response
    }

    return $map
}

function Get-RegisterCapture {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Names
    )

    $commands = @()
    foreach ($name in $Names) {
        $commands += ('Target.GetReg("{0}");' -f $name)
    }

    $responses = Invoke-QueryBatch -Commands $commands
    $items = foreach ($name in $Names) {
        $command = 'Target.GetReg("{0}");' -f $name
        $raw = ($responses | Where-Object { $_.Command -eq $command } | Select-Object -First 1).Response
        $valueText = Get-S32OzoneReturnedValueText -Response $raw
        [pscustomobject]@{
            Name      = $name
            ValueText = $valueText
            Value     = if ($valueText) { Convert-S32OzoneValueToUInt64 -ValueText $valueText } else { $null }
            Raw       = $raw
        }
    }

    return [pscustomobject]@{
        Commands  = $commands
        Responses = $responses
        Items     = $items
    }
}

function Get-MemoryCapture {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Addresses
    )

    $commands = @()
    $lookup = @{}
    foreach ($name in $Addresses.Keys) {
        $addressValue = [Convert]::ToUInt64([string]$Addresses[$name], 10)
        $command = ('Target.ReadU32({0});' -f (Format-S32Hex -Value $addressValue))
        $commands += $command
        $lookup[$command] = $name
    }

    $responses = Invoke-QueryBatch -Commands $commands
    $items = foreach ($command in $commands) {
        $name = $lookup[$command]
        $raw = ($responses | Where-Object { $_.Command -eq $command } | Select-Object -First 1).Response
        $valueText = Get-S32OzoneDataValueText -Response $raw
        if (-not $valueText) {
            $valueText = Get-S32OzoneReturnedValueText -Response $raw
        }
        $addressValue = [Convert]::ToUInt64([string]$Addresses[$name], 10)
        [pscustomobject]@{
            Name      = $name
            Address   = $addressValue
            AddressHex = Format-S32Hex -Value $addressValue
            ValueText = $valueText
            Value     = if ($valueText) { Convert-S32OzoneValueToUInt64 -ValueText $valueText } else { $null }
            Raw       = $raw
        }
    }

    return [pscustomobject]@{
        Commands  = $commands
        Responses = $responses
        Items     = $items
    }
}

function Get-StackCapture {
    param(
        [UInt64]$StackPointer,
        [int]$Words
    )

    $commands = @()
    for ($index = 0; $index -lt $Words; $index++) {
        $address = $StackPointer + ([UInt64]($index * 4))
        $commands += ('Target.ReadU32({0});' -f (Format-S32Hex -Value $address))
    }

    $responses = Invoke-QueryBatch -Commands $commands
    $items = for ($index = 0; $index -lt $Words; $index++) {
        $address = $StackPointer + ([UInt64]($index * 4))
        $command = ('Target.ReadU32({0});' -f (Format-S32Hex -Value $address))
        $raw = ($responses | Where-Object { $_.Command -eq $command } | Select-Object -First 1).Response
        $valueText = Get-S32OzoneDataValueText -Response $raw
        if (-not $valueText) {
            $valueText = Get-S32OzoneReturnedValueText -Response $raw
        }
        [pscustomobject]@{
            Index      = $index
            Address    = $address
            AddressHex = Format-S32Hex -Value $address
            ValueText  = $valueText
            Value      = if ($valueText) { Convert-S32OzoneValueToUInt64 -ValueText $valueText } else { $null }
            Raw        = $raw
        }
    }

    return [pscustomobject]@{
        StackPointer = $StackPointer
        Commands     = $commands
        Responses    = $responses
        Items        = $items
    }
}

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
$mapFile = [System.IO.Path]::ChangeExtension($resolvedProgramFile, '.map')
$socketOpen = Test-S32OzoneSocket -Port $Port

$status = [pscustomobject]@{
    ProjectRoot  = $resolvedProjectRoot
    ProgramFile  = $resolvedProgramFile
    MapFile      = if (Test-Path -LiteralPath $mapFile) { $mapFile } else { $null }
    ProjectFile  = $resolvedProjectFile
    Device       = $Device
    Port         = $Port
    OzoneRunning = $socketOpen
}

if ($Action -eq 'status') {
    $status
    return
}

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$resolvedOutputDir = if ($OutputDir) {
    Resolve-S32Path -Path $OutputDir -BasePath $resolvedProjectRoot
} else {
    [System.IO.Path]::GetFullPath((Join-Path $resolvedProjectRoot ".codex\debug-sessions\$timestamp"))
}

if ($DryRun) {
    [pscustomobject]@{
        Action      = $Action
        Status      = $status
        StackWords  = $StackWords
        OutputDir   = $resolvedOutputDir
    }
    return
}

if (-not $socketOpen) {
    throw "Ozone automation socket is not reachable on port $Port. Start a session with 'tool\ai-debug.cmd debug' or 'tool\ai-debug.cmd open' first."
}

if (-not $NoHalt) {
    $haltResponses = Invoke-QueryBatch -Commands @('Debug.Halt();')
} else {
    $haltResponses = @()
}

$coreRegisterNames = @('PC', 'LR', 'SP', 'MSP', 'PSP', 'xPSR', 'CONTROL', 'PRIMASK', 'BASEPRI', 'FAULTMASK')
$coreCapture = Get-RegisterCapture -Names $coreRegisterNames
$spItem = $coreCapture.Items | Where-Object { $_.Name -eq 'SP' } | Select-Object -First 1
$stackPointer = if ($spItem -and $null -ne $spItem.Value) { [UInt64]$spItem.Value } else { [UInt64]0 }

$faultMemory = @{
    'VTOR'  = 3758157064
    'ICSR'  = 3758157060
    'SHCSR' = 3758157092
    'CFSR'  = 3758157096
    'HFSR'  = 3758157100
    'DFSR'  = 3758157104
    'MMFAR' = 3758157108
    'BFAR'  = 3758157112
    'AFSR'  = 3758157116
}
$faultCapture = Get-MemoryCapture -Addresses $faultMemory

$stackCapture = $null
if (($Action -eq 'stack' -or $Action -eq 'snapshot') -and $stackPointer -ne 0) {
    $stackCapture = Get-StackCapture -StackPointer $stackPointer -Words $StackWords
}

$result = [ordered]@{
    Action          = $Action
    Status          = $status
    HaltResponses   = $haltResponses
    CoreRegisters   = $coreCapture.Items
    FaultRegisters  = $faultCapture.Items
}

if ($stackCapture) {
    $result['Stack'] = $stackCapture.Items
}

if ($Action -eq 'regs') {
    [pscustomobject]$result
    return
}

if ($Action -eq 'fault') {
    [pscustomobject]$result
    return
}

if ($Action -eq 'stack') {
    [pscustomobject]$result
    return
}

$summary = [pscustomobject]@{
    CapturedAt     = (Get-Date).ToString('s')
    Action         = $Action
    ProjectRoot    = $resolvedProjectRoot
    ProgramFile    = $resolvedProgramFile
    MapFile        = if (Test-Path -LiteralPath $mapFile) { $mapFile } else { $null }
    ProjectFile    = $resolvedProjectFile
    Device         = $Device
    Port           = $Port
    StackWords     = $StackWords
    OutputDir      = $resolvedOutputDir
}

[void](New-Item -ItemType Directory -Path $resolvedOutputDir -Force)

$summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $resolvedOutputDir 'summary.json') -Encoding ASCII

$coreCapture.Items | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $resolvedOutputDir 'core-registers.json') -Encoding ASCII
$faultCapture.Items | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $resolvedOutputDir 'fault-registers.json') -Encoding ASCII

$coreText = foreach ($item in $coreCapture.Items) {
    '{0,-10} {1}' -f $item.Name, $item.ValueText
}
$coreText | Set-Content -LiteralPath (Join-Path $resolvedOutputDir 'core-registers.txt') -Encoding ASCII

$faultText = foreach ($item in $faultCapture.Items) {
    '{0,-10} {1} {2}' -f $item.Name, $item.AddressHex, $item.ValueText
}
$faultText | Set-Content -LiteralPath (Join-Path $resolvedOutputDir 'fault-registers.txt') -Encoding ASCII

if ($stackCapture) {
    $stackCapture.Items | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $resolvedOutputDir 'stack.json') -Encoding ASCII
    $stackText = foreach ($item in $stackCapture.Items) {
        '[{0,2}] {1} {2}' -f $item.Index, $item.AddressHex, $item.ValueText
    }
    $stackText | Set-Content -LiteralPath (Join-Path $resolvedOutputDir 'stack.txt') -Encoding ASCII
}

$rawLines = @()
foreach ($entry in $haltResponses + $coreCapture.Responses + $faultCapture.Responses + $(if ($stackCapture) { $stackCapture.Responses } else { @() })) {
    $rawLines += ('>>> {0}' -f $entry.Command)
    if (-not [string]::IsNullOrWhiteSpace($entry.Response)) {
        $rawLines += $entry.Response.TrimEnd()
    }
    $rawLines += ''
}
$rawLines | Set-Content -LiteralPath (Join-Path $resolvedOutputDir 'ozone-raw.log') -Encoding ASCII

[pscustomobject]@{
    OutputDir = $resolvedOutputDir
    Summary   = $summary
}

