using System;
using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

namespace DeskKitty;

/// <summary>The cat in the notification area.</summary>
internal sealed class Tray : IDisposable
{
    private readonly Forms.NotifyIcon icon = new() { Text = "DeskKitty" };
    private bool? light;

    public Tray(Action menu)
    {
        icon.MouseUp += (_, e) =>
        {
            if (e.Button is Forms.MouseButtons.Left or Forms.MouseButtons.Right) menu();
        };
        icon.BalloonTipClicked += (_, _) => menu();
        Recolor();
        icon.Visible = true;
    }

    /// <summary>Follow the taskbar theme, which can differ from the application theme.</summary>
    public void Recolor()
    {
        using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
        var next = key?.GetValue("SystemUsesLightTheme") is 1;
        if (next == light) return;
        light = next;
        var old = icon.Icon;
        icon.Icon = Render(next ? 0x202020 : Paint.White);
        old?.Dispose();
    }

    public void Welcome() => icon.ShowBalloonTip(
        10_000, "DeskKitty가 실행 중입니다", "작업 표시줄 오른쪽 ∧ 안의 고양이를 누르거나 위젯을 우클릭하면 메뉴가 열립니다.", Forms.ToolTipIcon.None);

    /// <summary>The same head, eyes and muzzle as the macOS menu bar icon.</summary>
    public static Geometry Cat()
    {
        var head = Geometry.Parse("M4,52 C2,70 1,90 5,92 C10,95 26,83 33,77 C44,80 56,80 67,77 C74,83 90,95 95,92 C99,90 98,70 96,52 C109,16 75,9 50,9 C25,9 -9,16 4,52 Z");
        var chin = Geometry.Parse("M50,48 C45,40 49,26 29,20 C11,14 14,3 5,-3 C28,-9 70,-9 90,-4 C87,11 83,14 67,19 C52,24 56,38 50,48 Z");
        Geometry shape = head;
        foreach (var x in new[] { 26.0, 62 })
            shape = Geometry.Combine(shape, new EllipseGeometry(new Rect(x, 35, 12, 20)), GeometryCombineMode.Exclude, null);
        shape = Geometry.Combine(shape, chin, GeometryCombineMode.Exclude, null);
        shape = Geometry.Combine(shape, new EllipseGeometry(new Rect(45, 21, 10, 8)), GeometryCombineMode.Union, null);
        return shape;
    }

    public static BitmapSource Picture(int size, int hex)
    {
        var visual = new DrawingVisual();
        using (var g = visual.RenderOpen())
        {
            var k = size / 106.0;
            g.PushTransform(new MatrixTransform(k, 0, 0, -k, size * 0.028, size * 0.98));
            g.DrawGeometry(Paint.Brush(hex), null, Cat());
        }
        var image = new RenderTargetBitmap(size, size, 96, 96, PixelFormats.Pbgra32);
        image.Render(visual);
        return image;
    }

    private static System.Drawing.Icon Render(int hex)
    {
        using var png = new MemoryStream();
        var encoder = new PngBitmapEncoder { Frames = { BitmapFrame.Create(Picture(32, hex)) } };
        encoder.Save(png);
        using var ico = new MemoryStream();
        using var w = new BinaryWriter(ico);
        w.Write((short)0);
        w.Write((short)1);
        w.Write((short)1);
        w.Write([32, 32, 0, 0]);
        w.Write((short)1);
        w.Write((short)32);
        w.Write((int)png.Length);
        w.Write(22);
        w.Write(png.ToArray());
        ico.Position = 0;
        return new(ico);
    }

    public void Dispose()
    {
        icon.Visible = false;
        icon.Dispose();
    }
}

/// <summary>Per-user start at sign-in. Off until the user turns it on.</summary>
internal static class AutoStart
{
    private const string Path = @"Software\Microsoft\Windows\CurrentVersion\Run", Name = "DeskKitty";
    private static string Command => $"\"{Environment.ProcessPath}\"";

    public static bool On
    {
        get
        {
            using var key = Registry.CurrentUser.OpenSubKey(Path);
            return key?.GetValue(Name) is string;
        }
        set
        {
            using var key = Registry.CurrentUser.CreateSubKey(Path);
            if (value) key.SetValue(Name, Command); else key.DeleteValue(Name, false);
        }
    }

    /// <summary>Point an existing entry at this copy after the app folder was moved.</summary>
    public static void Repair()
    {
        using var key = Registry.CurrentUser.OpenSubKey(Path);
        if (key?.GetValue(Name) is string old && old != Command && !File.Exists(old.Trim('"'))) On = true;
    }
}
