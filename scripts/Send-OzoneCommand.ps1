[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string[]]$Command,

    [int]$Port = 19020,

    [switch]$DryRun
)

. (Join-Path $PSScriptRoot '_common.ps1')

if ($DryRun) {
    [pscustomobject]@{
        Port     = $Port
        Commands = $Command
    }
    return
}

$responses = Invoke-S32OzoneSocketCommands -Commands $Command -Port $Port -TimeoutSec 20
[pscustomobject]@{
    Port      = $Port
    Commands  = $Command
    Responses = $responses
}
