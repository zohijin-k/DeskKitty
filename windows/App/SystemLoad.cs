using System;
using System.IO;
using System.Runtime.InteropServices;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>CPU counters accumulate since boot, so the first reading only provides a baseline.</summary>
internal sealed class SystemLoad
{
    private ulong idle, busy;
    private bool ready;
    private DateTime diskDue;
    private readonly nint low = Native.CreateMemoryResourceNotification(0);

    public double? Cpu { get; private set; }
    public double? Disk { get; private set; }
    public MemoryLoad? Memory { get; private set; }

    public void Sample()
    {
        if (Native.GetSystemTimes(out var nextIdle, out var kernel, out var user))
        {
            var total = kernel + user; // Kernel time includes idle time.
            if (ready && total > busy)
                Cpu = Math.Clamp(100 * (1 - (double)(nextIdle - idle) / (total - busy)), 0, 100);
            (idle, busy, ready) = (nextIdle, total, true);
        }
        var status = new Native.MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<Native.MEMORYSTATUSEX>() };
        Memory = Native.GlobalMemoryStatusEx(ref status)
            ? new(status.ullTotalPhys, status.ullAvailPhys, status.ullTotalPageFile - status.ullAvailPageFile, status.ullTotalPageFile,
                low != 0 && Native.QueryMemoryResourceNotification(low, out var state) ? state : null)
            : null;
        if (DateTime.Now < diskDue) return;
        diskDue = DateTime.Now.AddMinutes(1);
        try
        {
            var drive = new DriveInfo(Path.GetPathRoot(Shell.Home)!);
            Disk = 100 * (1 - (double)drive.AvailableFreeSpace / drive.TotalSize);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException) { Disk = null; }
    }

    public void Show(double cpu, double disk, MemoryLoad memory) => (Cpu, Disk, Memory) = (cpu, disk, memory);
}
