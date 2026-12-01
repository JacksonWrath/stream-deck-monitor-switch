param(
    [Parameter(Mandatory, ParameterSetName = 'List')]
    [switch]$List,
    [Parameter(Mandatory, ParameterSetName = 'Set')]
    [string]$MonitorId,
    [Parameter(Mandatory, ParameterSetName = 'Set')]
    [ValidateRange(0, 100)]
    [int]$Level
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'MonitorDdc.ps1')

function Get-DdcDisplayName {
    param([string]$Id)

    $parts = $Id.Split('#')
    if ($parts.Count -lt 3) { return }
    $path = 'HKLM:\SYSTEM\CurrentControlSet\Enum\DISPLAY\{0}\{1}\Device Parameters' -f $parts[1], $parts[2]
    $edid = Get-ItemPropertyValue -LiteralPath $path -Name EDID -ErrorAction SilentlyContinue

    # The EDID base block has four 18-byte descriptors. Tag 0xFC is the display name.
    foreach ($offset in 54, 72, 90, 108) {
        if ($edid.Length -ge ($offset + 18) -and $edid[$offset] -eq 0 -and
            $edid[$offset + 1] -eq 0 -and $edid[$offset + 2] -eq 0 -and $edid[$offset + 3] -eq 0xFC) {
            return [Text.Encoding]::ASCII.GetString($edid, $offset + 5, 13).Trim([char[]]@(0, 10, 13, 32))
        }
    }
}

function Get-BrightnessTargets {
    param($Monitors)

    # Start with the identities learned by the input presets, then include newly connected displays.
    $learned = [ordered]@{}
    $presetFolder = Join-Path $PSScriptRoot 'Presets'
    if (Test-Path -LiteralPath $presetFolder -PathType Container) {
        foreach ($file in (Get-ChildItem -LiteralPath $presetFolder -Filter 'preset-*.json' -File | Sort-Object Name)) {
            try {
                $entries = Read-DdcInputPreset -Path $file.FullName -Name $file.BaseName.Substring(7)
            } catch {
                Write-Verbose "Skipping $($file.Name). $($_.Exception.Message)"
                continue
            }
            foreach ($entry in $entries) {
                if (-not $learned.Contains($entry.Id)) { $learned.Add($entry.Id, $entry) }
            }
        }
    }

    $targets = [ordered]@{}
    foreach ($id in $learned.Keys) { $targets.Add($id, $null) }
    foreach ($monitor in $Monitors) {
        [uint32]$maximum = 0
        $current = $monitor.ReadBrightness([ref]$maximum)
        if ($null -eq $current -or $maximum -eq 0) { continue }

        $saved = $learned[$monitor.Id]
        $name = Get-DdcDisplayName -Id $monitor.Id
        if (-not $name) { $name = $saved.Name }
        if (-not $name) { $name = $monitor.Name }
        $id = $monitor.Id
        if ($saved) { $id = $saved.Id }
        $targets[$id] = [pscustomobject]@{
            Name = $name
            Level = [int][Math]::Round(100.0 * $current / $maximum)
            Id = $id
        }
    }
    $targets.Values | Where-Object { $null -ne $_ }
}

$mutex = Enter-DdcMonitorLock
$monitors = @()
try {
    $monitors = @(Open-DdcMonitors)
    if ($List) {
        Get-BrightnessTargets -Monitors $monitors
        return
    }

    $monitor = $monitors | Where-Object Id -EQ $MonitorId | Select-Object -First 1
    if (-not $monitor) { throw 'The selected monitor is not available to Windows.' }

    [uint32]$maximum = 0
    $current = $monitor.ReadBrightness([ref]$maximum)
    if ($null -eq $current -or $maximum -eq 0) {
        throw "$($monitor.Name) did not report a DDC brightness range."
    }

    $value = [uint32][Math]::Round($Level * $maximum / 100.0, [MidpointRounding]::AwayFromZero)
    if ($current -ne $value) {
        # A monitor can briefly reject another write after a brightness change.
        for ($attempt = 1; $attempt -le 3; $attempt++) {
            $failure = $monitor.SetBrightness($value)
            if (-not $failure) { break }
            if ($attempt -lt 3) { Start-Sleep -Milliseconds (500 * $attempt) }
        }
        if ($failure) { throw "$($monitor.Name): $failure" }
    }
    "$($monitor.Name) brightness request accepted ($Level%)."
} finally {
    try {
        foreach ($monitor in $monitors) { $monitor.Dispose() }
    } finally {
        $mutex.ReleaseMutex()
        $mutex.Dispose()
    }
}
