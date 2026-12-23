using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using DeskKitty.Core;

namespace DeskKitty;

internal static class Displays
{
    public static List<DisplayInfo> All { get; private set; } = [];
    public static DisplayInfo Primary => All[0];

    /// <summary>Returns true when a monitor, resolution, scale or taskbar area changed.</summary>
    public static bool Refresh()
    {
        var next = Read();
        if (next.Count == 0 || next.SequenceEqual(All)) return false;
        All = next;
        return true;
    }

    public static Vec Cursor(out DisplayInfo display)
    {
        Native.GetCursorPos(out var p);
        display = At(p.X, p.Y) ?? Primary;
        return display.ToLayout(p.X, p.Y);
    }

    /// <summary>The monitor that contains a physical point.</summary>
    public static DisplayInfo? At(int x, int y) => All.FirstOrDefault(d =>
        x >= d.Frame.X && y >= d.Frame.Y && x < d.Frame.X + d.Frame.W * d.Scale && y < d.Frame.Y + d.Frame.H * d.Scale);

    public static DisplayInfo For(Box box) => All[Math.Max(0, DisplayLayout.Region(box, [.. All.Select(d => d.Frame)]))];

    private static List<DisplayInfo> Read()
    {
        var list = new List<(bool Primary, DisplayInfo Info)>();
        var panels = InternalPanels();
        Native.EnumDisplayMonitors(0, 0, (monitor, _, _, _) =>
        {
            var info = new Native.MONITORINFOEX { cbSize = Marshal.SizeOf<Native.MONITORINFOEX>() };
            if (!Native.GetMonitorInfoW(monitor, ref info)) return true;
            var scale = Native.GetDpiForMonitor(monitor, 0, out var dpi, out _) == 0 && dpi > 0 ? Math.Max(1, dpi / 96.0) : 1;
            Box Convert(Native.RECT r) => new(
                info.rcMonitor.Left + (r.Left - info.rcMonitor.Left) / scale,
                info.rcMonitor.Top + (r.Top - info.rcMonitor.Top) / scale,
                (r.Right - r.Left) / scale, (r.Bottom - r.Top) / scale);
            var device = new Native.DISPLAY_DEVICE { cb = Marshal.SizeOf<Native.DISPLAY_DEVICE>() };
            var id = Native.EnumDisplayDevicesW(info.szDevice, 0, ref device, 1) && device.DeviceID.Length > 0
                ? device.DeviceID : info.szDevice;
            var inside = panels.Contains(info.szDevice);
            list.Add(((info.dwFlags & 1) != 0,
                new(inside ? "internal" : id, Convert(info.rcMonitor), Convert(info.rcWork), scale, inside)));
            return true;
        }, 0);
        return DisplayInfo.Distinct([.. list.OrderByDescending(d => d.Primary).Select(d => d.Info)]);
    }

    /// <summary>GDI device names of built-in laptop panels.</summary>
    private static HashSet<string> InternalPanels()
    {
        const int pathSize = 72, modeSize = 64;
        var result = new HashSet<string>();
        if (Native.GetDisplayConfigBufferSizes(2, out var paths, out var modes) != 0) return result;
        var path = new byte[paths * pathSize];
        if (Native.QueryDisplayConfig(2, ref paths, path, ref modes, new byte[modes * modeSize], 0) != 0) return result;
        for (var i = 0; i < paths; i++)
        {
            var p = path.AsSpan(i * pathSize, pathSize);
            // LVDS, embedded DisplayPort, embedded UDI and "internal".
            if (BitConverter.ToUInt32(p[36..]) is not (6 or 11 or 13 or 0x80000000)) continue;
            var packet = new byte[84];
            BitConverter.TryWriteBytes(packet.AsSpan(0), 1);
            BitConverter.TryWriteBytes(packet.AsSpan(4), packet.Length);
            p[..12].CopyTo(packet.AsSpan(8));
            if (Native.DisplayConfigGetDeviceInfo(packet) == 0)
                result.Add(Encoding.Unicode.GetString(packet, 20, 64).TrimEnd('\0'));
        }
        return result;
    }
}
