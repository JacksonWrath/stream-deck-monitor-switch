$ErrorActionPreference = 'Stop'

$scriptPath = Join-Path $PSScriptRoot 'Switch-MonitorInputs.ps1'
$shortcutFolder = Join-Path $PSScriptRoot 'Shortcuts'
$powerShellPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$shortcutCreator = New-Object -ComObject WScript.Shell
[IO.Directory]::CreateDirectory($shortcutFolder) | Out-Null

$shortcuts = @(
    @{
        Name = 'Switch to Windows'
        PowerShellOptions = '-NoProfile -NonInteractive -WindowStyle Hidden'
        ScriptOptions = '-Destination Windows'
        WindowStyle = 7
    }
    @{
        Name = 'Switch to Dock'
        PowerShellOptions = '-NoProfile -NonInteractive -WindowStyle Hidden'
        ScriptOptions = '-Destination Dock'
        WindowStyle = 7
    }
    @{
        Name = 'Learn Windows Inputs'
        PowerShellOptions = '-NoProfile -NoExit'
        ScriptOptions = '-Destination Windows -Learn'
        WindowStyle = 1
    }
    @{
        Name = 'Learn Dock Inputs'
        PowerShellOptions = '-NoProfile -NoExit'
        ScriptOptions = '-Destination Dock -Learn -DelaySeconds 30'
        WindowStyle = 1
    }
)

foreach ($definition in $shortcuts) {
    $linkPath = Join-Path $shortcutFolder ($definition.Name + '.lnk')
    $shortcut = $shortcutCreator.CreateShortcut($linkPath)
    $shortcut.TargetPath = $powerShellPath
    $shortcut.Arguments = '{0} -ExecutionPolicy Bypass -File "{1}" {2}' -f
        $definition.PowerShellOptions, $scriptPath, $definition.ScriptOptions
    $shortcut.WorkingDirectory = $PSScriptRoot
    $shortcut.Description = $definition.Name
    $shortcut.WindowStyle = $definition.WindowStyle
    $shortcut.Save()
    Write-Output $linkPath
}
