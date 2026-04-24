Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-S32RepoRoot {
    param(
        [string]$StartPath = $PSScriptRoot
    )

    $resolved = Resolve-Path -LiteralPath $StartPath
    $item = Get-Item -LiteralPath $resolved.Path
    $dir = if ($item.PSIsContainer) { $item } else { $item.Directory }

    while ($null -ne $dir) {
        if (Test-Path -LiteralPath (Join-Path $dir.FullName 'default.gpj')) {
            return $dir.FullName
        }
        $dir = $dir.Parent
    }

    throw "Could not locate the repository root from '$StartPath'. Expected to find default.gpj."
}

function Resolve-S32Path {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [string]$BasePath = (Get-Location).Path
    )

    if ([System.IO.Path]::IsPathRooted($Path)) {
        return [System.IO.Path]::GetFullPath($Path)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $BasePath $Path))
}

function Resolve-S32ExistingPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [string]$BasePath = (Get-Location).Path,

        [string]$Label = 'Path'
    )

    $resolved = Resolve-S32Path -Path $Path -BasePath $BasePath
    if (-not (Test-Path -LiteralPath $resolved)) {
        throw "$Label not found: $resolved"
    }

    return $resolved
}

function Get-S32ArtifactLabel {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProgramFile
    )

    $parent = Split-Path -Path (Split-Path -Path $ProgramFile -Parent) -Leaf
    if ([string]::IsNullOrWhiteSpace($parent)) {
        return 'default'
    }

    return $parent.ToLowerInvariant()
}

function Resolve-S32ProgramFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [string]$ProgramFile,

        [string]$Configuration = 'debug'
    )

    if ($ProgramFile) {
        return Resolve-S32ExistingPath -Path $ProgramFile -BasePath $ProjectRoot -Label 'Program file'
    }

    $candidates = @(
        (Join-Path $ProjectRoot "bin\$Configuration\S32K396.elf"),
        (Join-Path $ProjectRoot "bin\$Configuration\S32K396.hex"),
        (Join-Path $ProjectRoot 'test.hex')
    )

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) {
            return [System.IO.Path]::GetFullPath($candidate)
        }
    }

    $files = @()
    foreach ($root in @((Join-Path $ProjectRoot 'bin'), $ProjectRoot)) {
        if (Test-Path -LiteralPath $root) {
            $files += Get-ChildItem -Path $root -Recurse -File -Include *.elf, *.hex -ErrorAction SilentlyContinue
        }
    }

    $match = $files | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($null -ne $match) {
        return $match.FullName
    }

    throw "Could not resolve a program file. Set -ProgramFile explicitly."
}

function Resolve-OzoneExe {
    param(
        [string]$OzoneExe
    )

    if ($OzoneExe) {
        return Resolve-S32ExistingPath -Path $OzoneExe -Label 'Ozone executable'
    }

    $command = Get-Command Ozone.exe -ErrorAction SilentlyContinue
    if ($null -ne $command) {
        return $command.Source
    }

    foreach ($candidate in @(
        'C:\Program Files\SEGGER\Ozone\Ozone.exe',
        'C:\Program Files (x86)\SEGGER\Ozone\Ozone.exe'
    )) {
        if (Test-Path -LiteralPath $candidate) {
            return $candidate
        }
    }

    throw 'Ozone.exe not found. Install SEGGER Ozone or pass -OzoneExe.'
}

function Resolve-JLinkExe {
    param(
        [string]$JLinkExe
    )

    if ($JLinkExe) {
        return Resolve-S32ExistingPath -Path $JLinkExe -Label 'J-Link executable'
    }

    foreach ($name in @('JLink.exe', 'JLinkCmd.exe')) {
        $command = Get-Command $name -ErrorAction SilentlyContinue
        if ($null -ne $command) {
            return $command.Source
        }
    }

    foreach ($candidate in @(
        'C:\Program Files\SEGGER\JLink\JLink.exe',
        'C:\Program Files (x86)\SEGGER\JLink\JLink.exe'
    )) {
        if (Test-Path -LiteralPath $candidate) {
            return $candidate
        }
    }

    throw 'JLink.exe not found. Install the SEGGER J-Link Software and Documentation Pack or pass -JLinkExe.'
}

function Ensure-S32ParentDirectory {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $parent = Split-Path -Path $Path -Parent
    if (-not [string]::IsNullOrWhiteSpace($parent)) {
        [void](New-Item -ItemType Directory -Path $parent -Force)
    }
}

function Convert-S32ToOzoneString {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text
    )

    return $Text.Replace('\', '/').Replace('"', '\"')
}

function Resolve-S32ProbeId {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('USB', 'IP')]
        [string]$HostInterface,

        [string]$ProbeId
    )

    if ($HostInterface -eq 'USB') {
        if ([string]::IsNullOrWhiteSpace($ProbeId)) {
            return '0'
        }

        return $ProbeId
    }

    if ([string]::IsNullOrWhiteSpace($ProbeId)) {
        throw 'ProbeId must be set to an IP address or hostname when HostInterface is IP.'
    }

    return $ProbeId
}

function Resolve-S32OzoneProjectFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$ProgramFile,

        [string]$ProjectFile,

        [string]$Device = 'S32K396_M7_0'
    )

    if ($ProjectFile) {
        return Resolve-S32Path -Path $ProjectFile -BasePath $ProjectRoot
    }

    $artifactLabel = Get-S32ArtifactLabel -ProgramFile $ProgramFile
    $safeDevice = ($Device -replace '[^A-Za-z0-9_.-]', '_')
    return [System.IO.Path]::GetFullPath((Join-Path $ProjectRoot ".codex\ozone\$artifactLabel\$safeDevice.jdebug"))
}

function Write-S32OzoneProjectFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$ProgramFile,

        [Parameter(Mandatory = $true)]
        [string]$ProjectFile,

        [ValidateSet('USB', 'IP')]
        [string]$HostInterface = 'USB',

        [string]$ProbeId = '0',

        [ValidateSet('SWD', 'JTAG')]
        [string]$TargetInterface = 'SWD',

        [int]$SpeedKhz = 4000,

        [string]$Device = 'S32K396_M7_0',

        [string]$JLinkScriptFile,

        [string]$StartupSymbol = 'main_core0'
    )

    Ensure-S32ParentDirectory -Path $ProjectFile

    $artifactLabel = Get-S32ArtifactLabel -ProgramFile $ProgramFile
    $logFile = [System.IO.Path]::GetFullPath((Join-Path $ProjectRoot ".codex\ozone\logs\$artifactLabel-jlink.log"))
    Ensure-S32ParentDirectory -Path $logFile

    $resolvedProbeId = Resolve-S32ProbeId -HostInterface $HostInterface -ProbeId $ProbeId

    $lines = @(
        '/*********************************************************************',
        ' * Auto-generated by Invoke-OzoneSession.ps1',
        ' * Update inputs via the PowerShell wrapper instead of editing by hand.',
        ' *********************************************************************/',
        'void OnProjectLoad (void) {',
        ('  Project.SetDevice ("{0}");' -f (Convert-S32ToOzoneString -Text $Device)),
        ('  Project.SetHostIF ("{0}", "{1}");' -f $HostInterface, (Convert-S32ToOzoneString -Text $resolvedProbeId)),
        ('  Project.SetTargetIF ("{0}");' -f $TargetInterface),
        ('  Project.SetTIFSpeed ("{0} kHz");' -f $SpeedKhz),
        ('  Project.AddSearchPath ("{0}");' -f (Convert-S32ToOzoneString -Text $ProjectRoot)),
        ('  Project.SetJLinkLogFile ("{0}");' -f (Convert-S32ToOzoneString -Text $logFile))
    )

    if ($null -ne $StartupSymbol) {
        $escapedStartupSymbol = Convert-S32ToOzoneString -Text $StartupSymbol
        $lines += ('  Edit.SysVar(VAR_STARTUP_COMPLETION_POINT, "{0}");' -f $escapedStartupSymbol)
        $lines += ('  Edit.SysVar(VAR_BREAK_AT_THIS_SYMBOL, "{0}");' -f $escapedStartupSymbol)
    }

    if ($JLinkScriptFile) {
        $resolvedScript = Resolve-S32ExistingPath -Path $JLinkScriptFile -BasePath $ProjectRoot -Label 'J-Link script file'
        $lines += ('  Project.SetJLinkScript ("{0}");' -f (Convert-S32ToOzoneString -Text $resolvedScript))
    }

    $lines += @(
        ('  File.Open ("{0}");' -f (Convert-S32ToOzoneString -Text $ProgramFile)),
        '}',
        ''
    )

    $content = ($lines -join "`r`n")
    Set-Content -LiteralPath $ProjectFile -Value $content -Encoding ASCII
    return $ProjectFile
}

function Wait-S32OzoneSocket {
    param(
        [int]$Port = 19020,
        [int]$TimeoutSec = 20
    )

    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        $client = $null
        try {
            $client = New-Object System.Net.Sockets.TcpClient
            $async = $client.BeginConnect('127.0.0.1', $Port, $null, $null)
            if ($async.AsyncWaitHandle.WaitOne(500)) {
                $client.EndConnect($async)
                return $client
            }
        } catch {
        } finally {
            if ($null -ne $client -and -not $client.Connected) {
                $client.Dispose()
            }
        }

        Start-Sleep -Milliseconds 300
    }

    throw "Timed out waiting for Ozone automation socket on 127.0.0.1:$Port."
}

function Read-S32OzoneSocketText {
    param(
        [Parameter(Mandatory = $true)]
        [System.Net.Sockets.TcpClient]$Client,

        [int]$WaitMs = 150
    )

    Start-Sleep -Milliseconds $WaitMs

    $stream = $Client.GetStream()
    $buffer = New-Object byte[] 4096
    $builder = New-Object System.Text.StringBuilder

    while ($stream.DataAvailable) {
        $count = $stream.Read($buffer, 0, $buffer.Length)
        if ($count -le 0) {
            break
        }

        [void]$builder.Append([System.Text.Encoding]::UTF8.GetString($buffer, 0, $count))
        Start-Sleep -Milliseconds 50
    }

    return $builder.ToString()
}

function Invoke-S32OzoneSocketCommands {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Commands,

        [int]$Port = 19020,

        [int]$TimeoutSec = 20
    )

    $client = Wait-S32OzoneSocket -Port $Port -TimeoutSec $TimeoutSec
    try {
        $stream = $client.GetStream()
        $encoding = New-Object System.Text.UTF8Encoding($false)
        $writer = New-Object System.IO.StreamWriter($stream, $encoding, 1024, $true)
        $writer.NewLine = "`n"
        $writer.AutoFlush = $true

        $responses = @()
        $banner = Read-S32OzoneSocketText -Client $client -WaitMs 250
        if (-not [string]::IsNullOrWhiteSpace($banner)) {
            $responses += [pscustomobject]@{
                Command  = '<banner>'
                Response = $banner.Trim()
            }
        }

        foreach ($command in $Commands) {
            $writer.WriteLine($command)
            $response = Read-S32OzoneSocketText -Client $client -WaitMs 250
            $responses += [pscustomobject]@{
                Command  = $command
                Response = $response.Trim()
            }
        }

        return $responses
    } finally {
        if ($null -ne $client) {
            $client.Dispose()
        }
    }
}

function Test-S32OzoneSocket {
    param(
        [int]$Port = 19020,
        [int]$TimeoutMs = 500
    )

    $client = $null
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $async = $client.BeginConnect('127.0.0.1', $Port, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne($TimeoutMs)) {
            return $false
        }

        $client.EndConnect($async)
        return $true
    } catch {
        return $false
    } finally {
        if ($null -ne $client) {
            $client.Dispose()
        }
    }
}

function Get-S32OzoneReturnedValueText {
    param(
        [string]$Response
    )

    if ([string]::IsNullOrWhiteSpace($Response)) {
        return $null
    }

    $matches = [regex]::Matches($Response, 'returns\s+([^,\r\n]+)')
    if ($matches.Count -gt 0) {
        return $matches[$matches.Count - 1].Groups[1].Value.Trim()
    }

    return $null
}

function Get-S32OzoneDataValueText {
    param(
        [string]$Response
    )

    if ([string]::IsNullOrWhiteSpace($Response)) {
        return $null
    }

    $matches = [regex]::Matches($Response, 'data\s+is\s+([^,\r\n]+)')
    if ($matches.Count -gt 0) {
        return $matches[$matches.Count - 1].Groups[1].Value.Trim()
    }

    return $null
}

function Convert-S32OzoneValueToUInt64 {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ValueText
    )

    $trimmed = $ValueText.Trim()
    if ($trimmed -match '^0x[0-9A-Fa-f]+$') {
        return [Convert]::ToUInt64($trimmed.Substring(2), 16)
    }

    return [Convert]::ToUInt64($trimmed, 10)
}

function Format-S32Hex {
    param(
        [UInt64]$Value,
        [int]$Digits = 8
    )

    return ('0x{0}' -f $Value.ToString(('X{0}' -f $Digits)))
}

function Format-S32CommandLine {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Executable,

        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $parts = @('"{0}"' -f $Executable)
    foreach ($argument in $Arguments) {
        if ($argument -match '\s') {
            $parts += ('"{0}"' -f $argument.Replace('"', '""'))
        } else {
            $parts += $argument
        }
    }

    return ($parts -join ' ')
}
