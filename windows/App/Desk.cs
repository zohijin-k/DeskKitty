using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Windows.Threading;

namespace DeskKitty;

/// <summary>
/// Windows has no public level between desktop icons and applications. Keep widgets directly
/// above the window that hosts the icons, including while "Show desktop" (Win+D) raises it.
/// </summary>
internal static class Desk
{
    private static readonly HashSet<nint> Members = [];
    private static Native.WinEvent? callback;
    private static nint hook, host;
    private static DispatcherTimer? settle;
    private static int settleSteps;

    /// <summary>True while this class moves windows, so their own guard lets it through.</summary>
    public static bool Ordering { get; private set; }

    public static void Start()
    {
        settle = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(120) };
        settle.Tick += (_, _) =>
        {
            Sync();
            if (++settleSteps >= 6) settle.Stop();
        };
        callback = (_, _, _, _, _, _, _) =>
        {
            Sync();
            settleSteps = 0;
            settle.Start();
        };
        hook = Native.SetWinEventHook(3, 3, 0, callback, 0, 0, 0);
    }

    public static void Stop()
    {
        if (hook != 0) Native.UnhookWinEvent(hook);
        hook = 0;
        settle?.Stop();
    }

    public static void Add(nint hwnd) => Members.Add(hwnd);
    public static void Remove(nint hwnd) => Members.Remove(hwnd);

    /// <summary>The top-level window behind the icons is Progman or, in some states, a WorkerW.</summary>
    public static nint Host
    {
        get
        {
            static bool Holds(nint h) => Native.FindWindowExW(h, 0, "SHELLDLL_DefView", null) != 0;
            if (host != 0 && Native.IsWindow(host) && Holds(host)) return host;
            host = 0;
            Native.EnumWindows((h, _) =>
            {
                var name = new StringBuilder(64);
                Native.GetClassNameW(h, name, 64);
                if (name.ToString() is not ("Progman" or "WorkerW") || !Holds(h)) return true;
                host = h;
                return false;
            }, 0);
            return host;
        }
    }

    public static List<nint> Order()
    {
        var order = new List<nint>();
        Native.EnumWindows((h, _) => { order.Add(h); return true; }, 0);
        return order;
    }

    /// <summary>Put one widget in front of the other widgets without leaving the desktop level.</summary>
    public static void Lift(nint hwnd)
    {
        if (Ordering || !Members.Contains(hwnd)) return;
        var order = Order();
        var first = order.FindIndex(h => Members.Contains(h) && Native.IsWindowVisible(h) && Topmost(h) == Topmost(hwnd));
        if (first < 0 || order[first] == hwnd) return;
        Ordering = true;
        try
        {
            Native.SetWindowPos(hwnd, first == 0 ? Native.HWND_TOP : order[first - 1], 0, 0, 0, 0,
                Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE | Native.SWP_NOOWNERZORDER);
        }
        finally { Ordering = false; }
        Sync();
    }

    private static bool Topmost(nint h) => ((long)Native.GetWindowLongPtr(h, Native.GWL_EXSTYLE) & Native.WS_EX_TOPMOST) != 0;

    public static void Sync()
    {
        if (Members.Count == 0 || Ordering) return;
        Ordering = true;
        try
        {
            const uint flags = Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE | Native.SWP_NOOWNERZORDER;
            var desktop = Host;
            if (desktop == 0)
            {
                foreach (var h in Members) Native.SetWindowPos(h, Native.HWND_BOTTOM, 0, 0, 0, 0, flags);
                return;
            }
            var order = Order();
            var floor = order.IndexOf(desktop);
            var shown = order.Where(h => Members.Contains(h) && Native.IsWindowVisible(h)).ToList();
            if (floor < 0 || shown.Count == 0) return;
            // The lowest visible application above the desktop. Widgets belong right below it.
            var ceiling = floor - 1;
            while (ceiling >= 0 && (Members.Contains(order[ceiling]) || !Native.IsWindowVisible(order[ceiling]))) ceiling--;
            var pinned = shown.Where(Topmost).ToList();
            var above = ceiling >= 0 ? order[ceiling] : 0;
            var top = above == 0 || Topmost(above);
            if (shown.All(h => order.IndexOf(h) is var i && i > ceiling && i < floor) && (top || pinned.Count == 0)) return;
            if (!top)
                foreach (var h in pinned) Native.SetWindowPos(h, Native.HWND_NOTOPMOST, 0, 0, 0, 0, flags);
            foreach (var h in shown) Native.SetWindowPos(h, top ? Native.HWND_TOP : above, 0, 0, 0, 0, flags);
            if (!top) return;
            // A background process may not be allowed above a raised desktop. The topmost band always works
            // and the next application that opens moves the widgets back down.
            order = Order();
            floor = order.IndexOf(desktop);
            foreach (var h in shown)
                if (order.IndexOf(h) > floor) Native.SetWindowPos(h, Native.HWND_TOPMOST, 0, 0, 0, 0, flags);
        }
        finally { Ordering = false; }
    }
}
