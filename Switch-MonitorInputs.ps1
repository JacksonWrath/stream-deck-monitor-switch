param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_-]{0,39}$')]
    [string]$Destination,
    [switch]$Learn,
    [switch]$Preview,
    [ValidateRange(0, 300)]
    [int]$DelaySeconds = 0
)

$ErrorActionPreference = 'Stop'
if ($Destination -eq 'LearnDock') {
    $Destination = 'Dock'
    $Learn = $true
}

$presetFolder = Join-Path $PSScriptRoot 'Presets'
$presetPath = Join-Path $presetFolder "preset-$Destination.json"
$logPath = Join-Path $PSScriptRoot 'Last switch.txt'
$messages = [Collections.Generic.List[string]]::new()
$monitors = @()
$failed = $false
$locked = $false
$mutex = [Threading.Mutex]::new($false, 'Local\DdcMonitorInputSwitch')

try {
    if ($DelaySeconds -gt 0) {
        Write-Host "Waiting $DelaySeconds seconds before running $Destination."
        Start-Sleep -Seconds $DelaySeconds
    }

    try {
        $locked = $mutex.WaitOne(5000)
    } catch [Threading.AbandonedMutexException] {
        $locked = $true
    }
    if (-not $locked) { throw 'Another monitor command is still running.' }

    if (-not ('DdcMonitor' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'MonitorDdc.cs')
    }
    $monitors = [DdcMonitor]::OpenAll()

    if ($Learn) {
        $inputs = @(foreach ($monitor in $monitors) {
            $inputCode = $monitor.ReadInput()
            if ($inputCode -ge 1 -and $inputCode -le 255) {
                $messages.Add(('{0} reports input 0x{1:X2}' -f $monitor.Name, $inputCode))
                [pscustomobject]@{ Id = $monitor.Id; Name = $monitor.Name; Input = [int]$inputCode }
            } else {
                $messages.Add("$($monitor.Name) did not report a DDC input.")
            }
        })
        if (-not $inputs) { throw 'No DDC inputs could be read.' }

        if (-not $Preview) {
            [IO.Directory]::CreateDirectory($presetFolder) | Out-Null
            $tempPath = "$presetPath.tmp"
            $json = ConvertTo-Json -InputObject $inputs
            [IO.File]::WriteAllText($tempPath, $json)
            if ([IO.File]::Exists($presetPath)) {
                [IO.File]::Replace($tempPath, $presetPath, [NullString]::Value)
            } else {
                [IO.File]::Move($tempPath, $presetPath)
            }
            $messages.Add("$Destination inputs saved.")
        }
    } else {
        if (-not (Test-Path -LiteralPath $presetPath -PathType Leaf)) {
            throw "No preset named '$Destination'. Run this script with -Destination $Destination -Learn first."
        }
        $inputs = Get-Content -LiteralPath $presetPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $invalid = $inputs | Where-Object {
            -not $_.Id -or ($_.Input -isnot [int] -and $_.Input -isnot [long]) -or
            $_.Input -lt 1 -or $_.Input -gt 255
        }
        if (-not $inputs -or $invalid) { throw "The '$Destination' preset is invalid. Learn it again." }

        $connected = @{}
        foreach ($monitor in $monitors) { $connected.Add($monitor.Id, $monitor) }
        foreach ($target in $inputs) {
            $monitor = $connected[$target.Id]
            if (-not $monitor) {
                $messages.Add("$($target.Name) is not available to Windows.")
                $failed = $true
                continue
            }

            $status = 'preview'
            if (-not $Preview) {
                $status = $monitor.SetInput($target.Input)
                if ($status) { $failed = $true } else { $status = 'request accepted' }
            }
            $messages.Add(('{0} to {1} (0x{2:X2}) - {3}' -f $target.Name, $Destination, $target.Input, $status))
        }
    }
} catch {
    $messages.Add($_.Exception.GetBaseException().Message)
    $failed = $true
} finally {
    foreach ($monitor in $monitors) { $monitor.Dispose() }
    try {
        if ($locked -and -not $Preview) {
            @((Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Destination) + $messages.ToArray() |
                Set-Content -LiteralPath $logPath -Encoding UTF8
        }
    } finally {
        if ($locked) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

$messages.ToArray()
if ($failed) { exit 1 }
