using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>A launcher that opens when the pointer rests at the left edge of a screen.</summary>
internal sealed class SideDock
{
    private readonly record struct Item(string Name, string Target, string IconPath);
    private readonly List<Item> items = Load();
    private readonly WidgetWindow window;
    private readonly Face face;
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(42) };
    private DateTime? entered;
    private DateTime until;
    private string screenId = "";

    public bool Visible => window.IsVisible;
    public WidgetWindow Window => window;
    private double Height => 76 + 52 * (items.Count - 1);

    private static List<Item> Load()
    {
        var windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        var programs = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86);
        string[] standard =
        [
            Path.Combine(programs, @"Microsoft\Edge\Application\msedge.exe"), Path.Combine(windows, "notepad.exe"),
            Path.Combine(windows, @"System32\calc.exe"),
        ];
        List<Item> list = [new("파일 탐색기", Shell.Home, Path.Combine(windows, "explorer.exe"))];
        foreach (var path in (Settings.Now.DockApps ?? [.. standard]).Where(File.Exists).Distinct(StringComparer.OrdinalIgnoreCase).Take(6))
            list.Add(new(NameOf(path), path, path));
        list.Add(new("다운로드", Shell.Downloads, Shell.Downloads));
        return list;
    }

    private static string NameOf(string path) => Path.GetFileNameWithoutExtension(path).ToLowerInvariant() switch
    {
        "msedge" => "Microsoft Edge",
        "notepad" => "메모장",
        "calc" => "계산기",
        _ => Path.GetFileNameWithoutExtension(path),
    };

    public SideDock()
    {
        face = new(this);
        window = new("보조 Dock", face, Level.Top);
        timer.Tick += (_, _) => Poll();
    }

    public void Enable(bool on)
    {
        timer.IsEnabled = on;
        if (!on) Hide();
    }

    public void Hide()
    {
        entered = null;
        window.SetVisible(false);
        face.Hover = -1;
    }

    public void Close()
    {
        Enable(false);
        window.Hide();
    }

    private void Poll()
    {
        Native.GetCursorPos(out var p);
        if (Displays.At(p.X, p.Y) is not { } screen) { Hide(); return; }
        if (Visible && screen.Id != screenId) Hide();
        Track(screen, screen.ToLayout(p.X, p.Y), DateTime.UtcNow);
    }

    private static bool FullScreen =>
        Native.SHQueryUserNotificationState(out var state) == 0 && state is 3 or 4; // Direct3D full screen or presentation

    public void Track(DisplayInfo screen, Vec p, DateTime now)
    {
        var s = screen.Frame;
        if (!Visible)
        {
            var edge = p.X >= s.X && p.X < s.X + 3 && p.Y > s.Y + 32 && p.Y < s.Bottom - 28;
            // Dragging a window or selecting text to the edge must not open it.
            if (!edge || (Native.GetAsyncKeyState(1) & 0x8000) != 0) { entered = null; return; }
            entered ??= now;
            if ((now - entered.Value).TotalSeconds < 0.14) return;
            if (FullScreen) return;
            var safe = screen.Work;
            var y = Math.Min(safe.Bottom - Height - 8, Math.Max(safe.Y + 8, p.Y - Height / 2));
            screenId = screen.Id;
            window.Place(new(Math.Max(s.X, safe.X) + 7, Math.Round(y), 68, Height));
            window.SetVisible(true);
            window.Raise();
            until = now.AddSeconds(0.65);
        }
        var f = window.Frame;
        if (new Box(f.X - 13, f.Y - 12, f.W + 26, f.H + 24).Contains(p))
        {
            until = now.AddSeconds(0.32);
            face.Hover = face.Hit(p.X - f.X, p.Y - f.Y);
        }
        else if (now > until) Hide();
    }

    private void Open(int i)
    {
        Hide();
        Shell.Open(items[i].Target);
    }

    private sealed class Face(SideDock dock) : Tile("보조 Dock")
    {
        private int hover = -1;

        public int Hover
        {
            get => hover;
            set
            {
                if (hover == value) return;
                hover = value;
                ToolTip = value >= 0 ? dock.items[value].Name : null;
                InvalidateVisual();
            }
        }

        private Rect Slot(int i) => new(11, i == dock.items.Count - 1 ? dock.Height - 56 : 10 + i * 52, 46, 46);

        public int Hit(double x, double y)
        {
            for (var i = 0; i < dock.items.Count; i++) if (Slot(i).Contains(x, y)) return i;
            return -1;
        }

        protected override void OnClick(Point p)
        {
            if (Hit(p.X, p.Y) is >= 0 and var i) dock.Open(i);
        }

        protected override void OnRender(DrawingContext g)
        {
            g.Card(Bounds, 23, 0.85);
            for (var i = 0; i < dock.items.Count; i++)
            {
                var r = Slot(i);
                r.Inflate(i == hover ? 1 : -3, i == hover ? 1 : -3);
                if (Shell.Icon(dock.items[i].IconPath, 96) is { } image) g.DrawImage(image, r);
                else g.Label(dock.items[i].Name[..1], r.X + r.Width / 2, r.Y + r.Height / 2, 18, FontWeights.Bold, align: TextAlignment.Center);
            }
            g.Pill(new(13, dock.Height - 64, 42, 0.8), 0.4, Paint.Brush(Paint.White, 0.3));
        }
    }
}
