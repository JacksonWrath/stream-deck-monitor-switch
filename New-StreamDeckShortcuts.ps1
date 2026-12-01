$ErrorActionPreference = 'Stop'

$inputScript = Join-Path $PSScriptRoot 'Switch-MonitorInputs.ps1'
$brightnessScript = Join-Path $PSScriptRoot 'Set-MonitorBrightness.ps1'
$shortcutFolder = Join-Path $PSScriptRoot 'Shortcuts'
$powerShellPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$hiddenOptions = '-NoProfile -NonInteractive -WindowStyle Hidden'

function Read-ShortcutNumbers {
    param([string]$Prompt, [int]$Minimum, [int]$Maximum, [string]$Default)

    while ($true) {
        $answer = ([string](Read-Host $Prompt)).Trim()
        if (-not $answer) { $answer = $Default }
        $parts = $answer -split ','
        $numbers = @(foreach ($part in $parts) {
            $number = 0
            if ([int]::TryParse($part, [ref]$number) -and $number -ge $Minimum -and $number -le $Maximum) {
                $number
            }
        })
        if ($numbers.Count -eq $parts.Count) { return ($numbers | Select-Object -Unique) }
        Write-Host "Enter comma-separated whole numbers from $Minimum to $Maximum."
    }
}

$shortcuts = @(
    @{
        Name = 'Switch to Windows'
        ScriptPath = $inputScript
        PowerShellOptions = $hiddenOptions
        ScriptOptions = '-Destination Windows'
        WindowStyle = 7
    }
    @{
        Name = 'Switch to Dock'
        ScriptPath = $inputScript
        PowerShellOptions = $hiddenOptions
        ScriptOptions = '-Destination Dock'
        WindowStyle = 7
    }
    @{
        Name = 'Learn Windows Inputs'
        ScriptPath = $inputScript
        PowerShellOptions = '-NoProfile -NoExit'
        ScriptOptions = '-Destination Windows -Learn'
        WindowStyle = 1
    }
    @{
        Name = 'Learn Dock Inputs'
        ScriptPath = $inputScript
        PowerShellOptions = '-NoProfile -NoExit'
        ScriptOptions = '-Destination Dock -Learn -DelaySeconds 30'
        WindowStyle = 1
    }
)

if (([string](Read-Host 'Generate brightness shortcuts? [y/N]')).Trim() -in 'y', 'yes') {
    $monitors = @()
    try {
        $monitors = @(& $brightnessScript -List)
        if ($monitors.Count -eq 0) { Write-Warning 'No connected monitors reported DDC brightness.' }
    } catch {
        Write-Warning "Could not list brightness controls. $($_.Exception.GetBaseException().Message)"
    }
    if ($monitors.Count -gt 0) {
        for ($index = 0; $index -lt $monitors.Count; $index++) {
            $monitor = $monitors[$index]
            Write-Host ('{0}. {1} [{2}], brightness {3}%' -f ($index + 1), $monitor.Name, $monitor.Id.Split('#')[1], $monitor.Level)
        }
        $selection = Read-ShortcutNumbers -Prompt 'Which monitors? Enter numbers separated by commas' -Minimum 1 -Maximum $monitors.Count
        $levels = Read-ShortcutNumbers -Prompt 'Brightness levels [20,40,60,80,100]' -Minimum 0 -Maximum 100 -Default '20,40,60,80,100'

        $hashAlgorithm = [Security.Cryptography.SHA256]::Create()
        try {
            $shortcuts += @(foreach ($number in $selection) {
                $monitor = $monitors[$number - 1]
                $name = ($monitor.Name -replace '[<>:"/\\|?*\x00-\x1F]', '_').Trim()
                # Keep filenames tied to the same display ID, including for identical models.
                $hash = $hashAlgorithm.ComputeHash([Text.Encoding]::UTF8.GetBytes($monitor.Id.ToUpperInvariant()))
                $suffix = [BitConverter]::ToString($hash, 0, 5).Replace('-', '')
                foreach ($level in $levels) {
                    @{
                        Name = "$name Brightness $level% ($suffix)"
                        ScriptPath = $brightnessScript
                        PowerShellOptions = $hiddenOptions
                        ScriptOptions = '-MonitorId "{0}" -Level {1}' -f $monitor.Id, $level
                        WindowStyle = 7
                    }
                }
            })
        } finally {
            $hashAlgorithm.Dispose()
        }
    }
}

$shortcutCreator = New-Object -ComObject WScript.Shell
[IO.Directory]::CreateDirectory($shortcutFolder) | Out-Null
foreach ($definition in $shortcuts) {
    $linkPath = Join-Path $shortcutFolder ($definition.Name + '.lnk')
    $shortcut = $shortcutCreator.CreateShortcut($linkPath)
    $shortcut.TargetPath = $powerShellPath
    $shortcut.Arguments = '{0} -ExecutionPolicy Bypass -File "{1}" {2}' -f
        $definition.PowerShellOptions, $definition.ScriptPath, $definition.ScriptOptions
    $shortcut.WorkingDirectory = $PSScriptRoot
    $shortcut.Description = $definition.Name
    $shortcut.WindowStyle = $definition.WindowStyle
    $shortcut.Save()
    Write-Output $linkPath
}
