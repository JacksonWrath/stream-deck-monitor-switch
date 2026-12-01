using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

// The monitor interface path lets a preset identify a display independently of its desktop number.
public sealed class DdcMonitor : IDisposable
{
    private const byte InputSelect = 0x60;
    private const byte Brightness = 0x10;
    private const uint GetMonitorInterfaceName = 1;
    private readonly IntPtr handle;

    public string Id { get; private set; }
    public string Name { get; private set; }

    private DdcMonitor(string id, string name, IntPtr handle)
    {
        Id = id;
        Name = name;
        this.handle = handle;
    }

    public static DdcMonitor[] OpenAll()
    {
        var monitors = new List<DdcMonitor>();
        bool enumerated = EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (monitor, dc, rect, data) =>
        {
            var info = new MonitorInfo { Size = Marshal.SizeOf(typeof(MonitorInfo)) };
            var device = new DisplayDevice { Size = Marshal.SizeOf(typeof(DisplayDevice)) };
            uint count;
            if (GetMonitorInfo(monitor, ref info) &&
                EnumDisplayDevices(info.DeviceName, 0, ref device, GetMonitorInterfaceName) &&
                !String.IsNullOrEmpty(device.Id) &&
                GetNumberOfPhysicalMonitorsFromHMONITOR(monitor, out count) && count == 1)
            {
                var physical = new PhysicalMonitor[1];
                if (GetPhysicalMonitorsFromHMONITOR(monitor, 1, physical))
                    monitors.Add(new DdcMonitor(device.Id, physical[0].Name, physical[0].Handle));
            }
            return true;
        }, IntPtr.Zero);

        if (enumerated)
            return monitors.ToArray();

        foreach (DdcMonitor monitor in monitors)
            monitor.Dispose();
        throw new InvalidOperationException("Windows could not enumerate the displays.");
    }

    public uint? ReadInput()
    {
        uint maximum;
        return ReadFeature(InputSelect, out maximum);
    }

    public string SetInput(uint input)
    {
        return SetFeature(InputSelect, input);
    }

    public uint? ReadBrightness(out uint maximum)
    {
        return ReadFeature(Brightness, out maximum);
    }

    public string SetBrightness(uint value)
    {
        return SetFeature(Brightness, value);
    }

    private uint? ReadFeature(byte code, out uint maximum)
    {
        uint current;
        if (GetVCPFeatureAndVCPFeatureReply(handle, code, IntPtr.Zero, out current, out maximum))
            return current;
        return null;
    }

    private string SetFeature(byte code, uint value)
    {
        if (SetVCPFeature(handle, code, value))
            return null;
        return String.Format("DDC write failed (0x{0:X8})", Marshal.GetLastWin32Error());
    }

    public void Dispose()
    {
        DestroyPhysicalMonitor(handle);
    }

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
        public string Name;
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
    [DllImport("dxva2.dll")]
    private static extern bool GetVCPFeatureAndVCPFeatureReply(IntPtr monitor, byte code, IntPtr type, out uint current, out uint maximum);
    [DllImport("dxva2.dll", SetLastError = true)]
    private static extern bool SetVCPFeature(IntPtr monitor, byte code, uint input);
}
