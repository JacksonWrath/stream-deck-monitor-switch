function Enter-DdcMonitorLock {
    $mutex = [Threading.Mutex]::new($false, 'Local\DdcMonitorInputSwitch')
    try {
        try {
            $locked = $mutex.WaitOne(5000)
        } catch [Threading.AbandonedMutexException] {
            $locked = $true
        }
        if (-not $locked) { throw 'Another monitor command is still running.' }
        return $mutex
    } catch {
        $mutex.Dispose()
        throw
    }
}

function Open-DdcMonitors {
    if (-not ('DdcMonitor' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'MonitorDdc.cs')
    }
    [DdcMonitor]::OpenAll()
}

function Read-DdcInputPreset {
    param([string]$Path, [string]$Name)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "No preset named '$Name'. Run this script with -Destination $Name -Learn first."
    }

    $inputs = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $invalid = $inputs | Where-Object {
        -not $_.Id -or ($_.Input -isnot [int] -and $_.Input -isnot [long]) -or
        $_.Input -lt 1 -or $_.Input -gt 255
    }
    if (-not $inputs -or $invalid) { throw "The '$Name' preset is invalid. Learn it again." }
    $inputs
}
