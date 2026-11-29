param(
    [Parameter(Mandatory)]
    [ValidateSet('Windows', 'Dock', 'LearnDock')]
    [string]$Destination,
    [ValidateRange(0, 300)]
    [int]$DelaySeconds = 0,
    [switch]$Preview
)

$ErrorActionPreference = 'Stop'
$dockSettingsPath = Join-Path $PSScriptRoot 'DockInputs.json'
$logPath = Join-Path $PSScriptRoot 'Last switch.txt'
$results = [Collections.Generic.List[string]]::new()
$windowsInput = 0x0F
$expectedModels = 'VG27A', 'PG32UCWM'

if (-not ('StreamDeckMonitorDdc' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class StreamDeckMonitorDdc
{
    private const byte InputSelect = 0x60;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct MonitorInfo
    {
        public int Size;
        public int Left, Top, Right, Bottom;
        public int WorkLeft, WorkTop, WorkRight, WorkBottom;
        public uint Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string DeviceName;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DisplayDevice
    {
        public int Size;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string Description;
        public uint Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string Id;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string Key;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct PhysicalMonitor
    {
        public IntPtr Handle;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string Description;
    }

    private delegate bool MonitorCallback(IntPtr monitor, IntPtr dc, IntPtr rect, IntPtr data);

    [DllImport("user32.dll")]
    private static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, MonitorCallback callback, IntPtr data);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfo info);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplayDevices(string adapter, uint index, ref DisplayDevice device, uint flags);

    [DllImport("dxva2.dll")]
    private static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr monitor, out uint count);

    [DllImport("dxva2.dll")]
    private static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr monitor, uint count, [Out] PhysicalMonitor[] physical);

    [DllImport("dxva2.dll")]
    private static extern bool DestroyPhysicalMonitor(IntPtr monitor);

    [DllImport("dxva2.dll", SetLastError = true)]
    private static extern bool GetVCPFeatureAndVCPFeatureReply(IntPtr monitor, byte code, IntPtr type, out uint input, IntPtr maximum);

    [DllImport("dxva2.dll", SetLastError = true)]
    private static extern bool SetVCPFeature(IntPtr monitor, byte code, uint input);

    public sealed class Monitor : IDisposable
    {
        public readonly string Id;
        private readonly IntPtr handle;

        internal Monitor(string id, IntPtr handle)
        {
            Id = id;
            this.handle = handle;
        }

        public uint ReadInput()
        {
            uint input;
            if (GetVCPFeatureAndVCPFeatureReply(handle, InputSelect, IntPtr.Zero, out input, IntPtr.Zero))
                return input;

            throw new InvalidOperationException(String.Format("DDC read failed (0x{0:X8}).", Marshal.GetLastWin32Error()));
        }

        public string RequestInput(uint input)
        {
            if (SetVCPFeature(handle, InputSelect, input))
                return "request accepted";

            return String.Format("DDC write failed (0x{0:X8})", Marshal.GetLastWin32Error());
        }

        public void Dispose()
        {
            DestroyPhysicalMonitor(handle);
        }
    }

    public static Monitor[] Open()
    {
        var monitors = new List<Monitor>();
        bool enumerated = EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate(IntPtr monitor, IntPtr dc, IntPtr rect, IntPtr data)
        {
            var info = new MonitorInfo { Size = Marshal.SizeOf(typeof(MonitorInfo)) };
            var device = new DisplayDevice { Size = Marshal.SizeOf(typeof(DisplayDevice)) };
            uint count;
            if (!GetMonitorInfo(monitor, ref info) ||
                !EnumDisplayDevices(info.DeviceName, 0, ref device, 0) ||
                !GetNumberOfPhysicalMonitorsFromHMONITOR(monitor, out count) || count != 1)
                return true;

            var physical = new PhysicalMonitor[1];
            if (GetPhysicalMonitorsFromHMONITOR(monitor, 1, physical))
                monitors.Add(new Monitor(device.Id, physical[0].Handle));
            return true;
        }, IntPtr.Zero);

        if (enumerated)
            return monitors.ToArray();

        foreach (Monitor monitor in monitors)
            monitor.Dispose();
        throw new InvalidOperationException("Windows could not enumerate the displays.");
    }
}
'@
}

$monitors = @()
$monitorLock = [Threading.Mutex]::new($false, 'Local\StreamDeckMonitorInputs')
$lockAcquired = $false
$failed = $false

try {
    if ($DelaySeconds -gt 0) {
        Write-Host "Waiting $DelaySeconds seconds. Select the dock on both monitors now."
        Start-Sleep -Seconds $DelaySeconds
    }

    try {
        $lockAcquired = $monitorLock.WaitOne(5000)
    } catch [Threading.AbandonedMutexException] {
        $lockAcquired = $true
    }
    if (-not $lockAcquired) {
        throw 'Another monitor switch is still running. Try again in a few seconds.'
    }

    $monitors = [StreamDeckMonitorDdc]::Open()
    $monitorsByModel = @{}
    foreach ($monitor in $monitors) {
        $model = switch -Regex ($monitor.Id) {
            '^MONITOR\\AUS2722\\' { 'VG27A' }
            '^MONITOR\\AUSAA6[AC]\\' { 'PG32UCWM' }
        }
        if ($model) {
            if ($monitorsByModel.ContainsKey($model)) {
                throw "Windows reported more than one $model."
            }
            $monitorsByModel[$model] = $monitor
        }
    }
    $missing = @($expectedModels | Where-Object { -not $monitorsByModel.ContainsKey($_) })

    if ($Destination -eq 'LearnDock') {
        if ($missing.Count -gt 0) {
            throw "Windows could not reach $($missing -join ', '). Both monitors are needed to learn the dock inputs."
        }

        $settings = [ordered]@{}
        foreach ($model in $expectedModels) {
            $inputCode = $monitorsByModel[$model].ReadInput()
            $results.Add(('{0} reports input 0x{1:X2}' -f $model, $inputCode))
            if ($inputCode -lt 1 -or $inputCode -gt 255 -or $inputCode -eq $windowsInput) {
                throw "$model must be displaying the dock to learn its input."
            }
            $settings[$model] = $inputCode
        }
        if (-not $Preview) {
            $settings | ConvertTo-Json | Set-Content -LiteralPath $dockSettingsPath -Encoding ASCII
            $results.Add('Dock inputs saved.')
        }
    } else {
        $inputs = @{ VG27A = $windowsInput; PG32UCWM = $windowsInput }
        if ($Destination -eq 'Dock') {
            if (-not (Test-Path -LiteralPath $dockSettingsPath -PathType Leaf)) {
                throw 'Run the Learn Dock Inputs shortcut first.'
            }
            $settings = Get-Content -LiteralPath $dockSettingsPath -Raw | ConvertFrom-Json
            foreach ($model in $expectedModels) {
                $inputCode = $settings.$model
                if (($inputCode -isnot [int] -and $inputCode -isnot [long]) -or
                    $inputCode -lt 1 -or $inputCode -gt 255 -or $inputCode -eq $windowsInput) {
                    throw "The stored dock input for $model is invalid. Run Learn Dock Inputs again."
                }
                $inputs[$model] = $inputCode
            }
        }

        foreach ($model in $expectedModels) {
            $monitor = $monitorsByModel[$model]
            if (-not $monitor) {
                $results.Add("$model is not available to Windows.")
                $failed = $true
                continue
            }

            $inputCode = $inputs[$model]
            if ($Preview) {
                $status = 'preview'
            } else {
                $status = $monitor.RequestInput($inputCode)
                $failed = $failed -or ($status -ne 'request accepted')
            }
            $results.Add(('{0} to {1} (0x{2:X2}) - {3}' -f $model, $Destination, $inputCode, $status))
        }
    }
} catch {
    $results.Add($_.Exception.Message)
    $failed = $true
} finally {
    try {
        $results.ToArray()
        if ($lockAcquired -and -not $Preview) {
            @((Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Destination) + $results.ToArray() |
                Set-Content -LiteralPath $logPath -Encoding UTF8
        }
    } finally {
        foreach ($monitor in $monitors) {
            $monitor.Dispose()
        }
        if ($lockAcquired) {
            $monitorLock.ReleaseMutex()
        }
        $monitorLock.Dispose()
    }
}

if ($failed) {
    exit 1
}
