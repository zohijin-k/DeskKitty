using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using DeskKitty.Core;

namespace DeskKitty;

internal enum Level { Desk, Normal, Top }

/// <summary>A borderless translucent window positioned in layout units on any monitor.</summary>
internal class WidgetWindow : Window
{
    private bool focusable;
    private Level level;
    private bool placing;

    public nint Handle { get; }
    public Box Frame { get; private set; } = new(0, 0, 10, 10);
    public static bool Quitting { get; set; }

    public WidgetWindow(string title, UIElement? content, Level level = Level.Desk, bool focusable = false)
    {
        this.focusable = focusable;
        Title = title;
        Content = content;
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        ResizeMode = ResizeMode.NoResize;
        ShowInTaskbar = false;
        ShowActivated = focusable && level != Level.Desk;
        WindowStartupLocation = WindowStartupLocation.Manual;
        UseLayoutRounding = true;
        FontFamily = Paint.Font;
        TextOptions.SetTextRenderingMode(this, TextRenderingMode.Grayscale);
        Handle = new WindowInteropHelper(this).EnsureHandle();
        var style = (long)Native.GetWindowLongPtr(Handle, Native.GWL_EXSTYLE) | Native.WS_EX_TOOLWINDOW;
        if (!focusable) style |= Native.WS_EX_NOACTIVATE;
        Native.SetWindowLongPtr(Handle, Native.GWL_EXSTYLE, (nint)style);
        HwndSource.FromHwnd(Handle)!.AddHook(Hook);
        this.level = level;
        if (level == Level.Desk) Desk.Add(Handle);
        else if (level == Level.Top) Topmost = true;
        DpiChanged += (_, _) => Dispatcher.BeginInvoke(() => Place(Frame));
    }

    public Level Level
    {
        get => level;
        set
        {
            if (level == value) return;
            level = value;
            if (value == Level.Desk) Desk.Add(Handle);
            else Desk.Remove(Handle);
            Topmost = value == Level.Top;
            // Desk also changes this flag directly, so the WPF property may already hold the new value and do nothing.
            Native.SetWindowPos(Handle, value == Level.Top ? Native.HWND_TOPMOST : Native.HWND_NOTOPMOST, 0, 0, 0, 0,
                Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE | Native.SWP_NOOWNERZORDER);
            if (value == Level.Desk) Desk.Sync();
        }
    }

    /// <summary>A desktop widget only takes the keyboard while something is written in it.</summary>
    public bool TakesKeyboard
    {
        get => focusable;
        set
        {
            focusable = value;
            var style = (long)Native.GetWindowLongPtr(Handle, Native.GWL_EXSTYLE);
            style = value ? style & ~Native.WS_EX_NOACTIVATE : style | Native.WS_EX_NOACTIVATE;
            Native.SetWindowLongPtr(Handle, Native.GWL_EXSTYLE, (nint)style);
        }
    }

    public void Place(Box frame)
    {
        Frame = frame;
        if (placing) return;
        placing = true;
        try
        {
            var (x, y, w, h) = Displays.For(frame).ToPixels(frame);
            const uint flags = Native.SWP_NOZORDER | Native.SWP_NOACTIVATE | Native.SWP_NOOWNERZORDER;
            Native.SetWindowPos(Handle, 0, x, y, w, h, flags);
            // Crossing to a monitor with another scale lets WPF suggest its own size. Ours wins.
            if (!Native.GetWindowRect(Handle, out var r) || r.Left != x || r.Top != y || r.Right - r.Left != w || r.Bottom - r.Top != h)
                Native.SetWindowPos(Handle, 0, x, y, w, h, flags);
        }
        finally { placing = false; }
    }

    public void SetVisible(bool visible)
    {
        if (visible == IsVisible) return;
        if (visible)
        {
            Show();
            Place(Frame);
            if (level == Level.Desk) Desk.Sync();
        }
        else Hide();
    }

    /// <summary>Show as a dialog centered on another window, whose contents are dimmed meanwhile.</summary>
    protected void ShowOver(WidgetWindow below, double wide, double tall)
    {
        var area = Displays.For(below.Frame).Work.Inset(12);
        Place(new(
            Math.Clamp(below.Frame.MidX - wide / 2, area.X, Math.Max(area.X, area.Right - wide)),
            Math.Clamp(below.Frame.MidY - tall / 2, area.Y, Math.Max(area.Y, area.Bottom - tall)), wide, tall));
        var page = (below.Content as Decorator)?.Child;
        if (page is not null) page.Opacity = 0.35;
        try { ShowDialog(); }
        finally { if (page is not null) page.Opacity = 1; }
    }

    /// <summary>Let clicks reach the desktop underneath.</summary>
    public void PassThrough(bool on)
    {
        var style = (long)Native.GetWindowLongPtr(Handle, Native.GWL_EXSTYLE);
        style = on ? style | Native.WS_EX_TRANSPARENT : style & ~Native.WS_EX_TRANSPARENT;
        Native.SetWindowLongPtr(Handle, Native.GWL_EXSTYLE, (nint)style);
    }

    public void Raise() => Native.SetWindowPos(
        Handle, Topmost ? Native.HWND_TOPMOST : Native.HWND_TOP, 0, 0, 0, 0,
        Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE | Native.SWP_NOOWNERZORDER);

    private nint Hook(nint hwnd, int message, nint w, nint l, ref bool handled)
    {
        switch (message)
        {
            case 0x46 when level == Level.Desk && !Desk.Ordering: // WM_WINDOWPOSCHANGING
                var pos = Marshal.PtrToStructure<Native.WINDOWPOS>(l);
                pos.flags |= Native.SWP_NOZORDER | Native.SWP_NOOWNERZORDER;
                Marshal.StructureToPtr(pos, l, false);
                break;
            case 0x21 when !focusable: // WM_MOUSEACTIVATE
                handled = true;
                return 3;
            case 0x112 when ((int)w & 0xFFF0) is 0xF020 or 0xF030: // WM_SYSCOMMAND minimize or maximize
                handled = true;
                break;
        }
        return 0;
    }

    /// <summary>Widgets are hidden rather than closed. Transient windows call Close directly.</summary>
    public bool Transient { get; init; }
    private bool discarded;

    /// <summary>Close a widget window that is no longer needed.</summary>
    public void Discard()
    {
        discarded = true;
        Close();
    }

    protected override void OnClosing(CancelEventArgs e)
    {
        if (!Quitting && !Transient && !discarded) e.Cancel = true;
        base.OnClosing(e);
    }

    protected override void OnClosed(EventArgs e)
    {
        Desk.Remove(Handle);
        base.OnClosed(e);
    }
}
