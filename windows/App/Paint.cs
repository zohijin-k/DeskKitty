using System;
using System.Collections.Generic;
using System.Globalization;
using System.Windows;
using System.Windows.Media;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>Small drawing vocabulary shared by every widget.</summary>
internal static class Paint
{
    public static readonly FontFamily Font = new("Segoe UI Variable Text, Segoe UI, Malgun Gothic");
    public static readonly FontFamily Mono = new("Cascadia Mono, Consolas, Malgun Gothic");
    public const int White = 0xffffff;

    private static readonly Dictionary<(int, byte), SolidColorBrush> Brushes = [];
    private static readonly Dictionary<(int, int, bool), LinearGradientBrush> Gradients = [];
    private static readonly Dictionary<(int, double), Pen> Pens = [];

    public static SolidColorBrush Brush(int hex, double alpha = 1)
    {
        var a = (byte)Math.Round(Math.Clamp(alpha, 0, 1) * 255);
        if (Brushes.TryGetValue((hex, a), out var brush)) return brush;
        brush = new(Color(hex, a));
        brush.Freeze();
        return Brushes[(hex, a)] = brush;
    }

    private static Color Color(int hex, byte a) =>
        System.Windows.Media.Color.FromArgb(a, (byte)(hex >> 16), (byte)(hex >> 8), (byte)hex);

    public static Pen Line(int hex, double alpha, double width, bool round = false)
    {
        var pen = new Pen(Brush(hex, alpha), width);
        if (round) (pen.StartLineCap, pen.EndLineCap, pen.LineJoin) = (PenLineCap.Round, PenLineCap.Round, PenLineJoin.Round);
        pen.Freeze();
        return pen;
    }

    public static void Pill(this DrawingContext g, Rect r, double radius, Brush? fill, Pen? line = null)
    {
        if (r.Width <= 0 || r.Height <= 0) return;
        g.DrawRoundedRectangle(fill, line, r, radius, radius);
    }

    /// <summary>
    /// Desktop widgets cannot blur the wallpaper without losing their corners, so the dark tint is
    /// a little stronger than on macOS to keep white text readable on bright pictures.
    /// </summary>
    public static void Card(this DrawingContext g, Rect r, double radius = 17, double opacity = 0.62)
    {
        var key = ((int)Math.Round(opacity * 100), 0, true);
        if (!Gradients.TryGetValue(key, out var fill))
        {
            var a = opacity * 255;
            fill = new(
                Color(0x3d4256, (byte)Math.Round(a)), Color(0x171a2a, (byte)Math.Round(Math.Min(255, a * 1.08))),
                new Point(0.25, 0), new Point(0.6, 1));
            fill.Freeze();
            Gradients[key] = fill;
        }
        g.Pill(new(r.X + 0.5, r.Y + 0.5, Math.Max(1, r.Width - 1), Math.Max(1, r.Height - 1)), radius, fill, Edge);
    }

    private static readonly Pen Edge = Line(White, 0.27, 1);

    public static FormattedText Text(
        string value, double size, FontWeight weight, Brush tint, FontFamily? font = null) => new(
            value, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight,
            new Typeface(font ?? Font, FontStyles.Normal, weight, FontStretches.Normal), size, tint, null,
            TextFormattingMode.Ideal, 1.25);

    /// <summary>Draw text centered vertically on <paramref name="y"/>. Returns its width.</summary>
    public static double Label(
        this DrawingContext g, string value, double x, double y, double size, FontWeight weight,
        int hex = White, double alpha = 1, TextAlignment align = TextAlignment.Left, double max = 0, FontFamily? font = null)
    {
        var text = Text(value, size, weight, Brush(hex, alpha), font);
        if (max > 0)
        {
            text.MaxTextWidth = max;
            text.MaxLineCount = 1;
            text.Trimming = TextTrimming.CharacterEllipsis;
        }
        var width = text.Width;
        var left = align switch { TextAlignment.Center => x - width / 2, TextAlignment.Right => x - width, _ => x };
        g.DrawText(text, new(left, y - text.Height / 2));
        return width;
    }

    public static Rect Rect(Box b) => new(b.X, b.Y, b.W, b.H);
}

/// <summary>Icons on a 24 unit grid. They look the same on Windows 10 and 11.</summary>
internal static class Icon
{
    public static readonly Geometry Play = Shape("M7.5,4.6 C7.5,3.5 8.7,2.8 9.6,3.4 L20.2,10.7 C21.1,11.3 21.1,12.7 20.2,13.3 L9.6,20.6 C8.7,21.2 7.5,20.5 7.5,19.4 Z");
    public static readonly Geometry Pause = Shape("M7,3.5 H9 A1.5,1.5 0 0 1 10.5,5 V19 A1.5,1.5 0 0 1 9,20.5 H7 A1.5,1.5 0 0 1 5.5,19 V5 A1.5,1.5 0 0 1 7,3.5 Z M15,3.5 H17 A1.5,1.5 0 0 1 18.5,5 V19 A1.5,1.5 0 0 1 17,20.5 H15 A1.5,1.5 0 0 1 13.5,19 V5 A1.5,1.5 0 0 1 15,3.5 Z");
    public static readonly Geometry Next = Shape("M4,5.6 C4,4.5 5.2,3.9 6.1,4.5 L15,10.8 V5 A1.5,1.5 0 0 1 16.5,3.5 H18 A1.5,1.5 0 0 1 19.5,5 V19 A1.5,1.5 0 0 1 18,20.5 H16.5 A1.5,1.5 0 0 1 15,19 V13.2 L6.1,19.5 C5.2,20.1 4,19.5 4,18.4 Z");
    public static readonly Geometry Stop = Shape("M12,2 A10,10 0 1 1 11.99,2 Z M9,7.6 A1.4,1.4 0 0 0 7.6,9 V15 A1.4,1.4 0 0 0 9,16.4 H15 A1.4,1.4 0 0 0 16.4,15 V9 A1.4,1.4 0 0 0 15,7.6 Z");
    // Stroked shapes
    public static readonly Geometry Restart = Shape("M4.5,12 A7.5,7.5 0 1 0 7.2,6.2 M7.6,2.6 L6.8,6.8 L11,7.6");
    public static readonly Geometry Refresh = Shape("M19.5,12 A7.5,7.5 0 1 1 16.8,6.2 M16.4,2.6 L17.2,6.8 L13,7.6");
    public static readonly Geometry Check = Shape("M12,3 A9,9 0 1 1 11.99,3 M8,12.3 L11,15.2 L16.2,9.4");
    public static readonly Geometry List = Shape("M9.5,6 H20 M9.5,12 H20 M9.5,18 H20 M4.4,6 H4.5 M4.4,12 H4.5 M4.4,18 H4.5");
    public static readonly Geometry Prompt = Shape("M5,4 H19 A2,2 0 0 1 21,6 V18 A2,2 0 0 1 19,20 H5 A2,2 0 0 1 3,18 V6 A2,2 0 0 1 5,4 Z M7,9 L10,11.8 L7,14.6 M12.4,15 H16.5");
    public static readonly Geometry Eraser = Shape("M9.2,19.5 L4,14.3 A1.6,1.6 0 0 1 4,12 L12.6,3.6 A1.6,1.6 0 0 1 14.8,3.6 L20.2,9 A1.6,1.6 0 0 1 20.2,11.2 L12,19.5 Z M8.4,8 L15.8,15.4 M12,19.5 H20");
    public static readonly Geometry Expand = Shape("M4,10 V4 H10 M4,4 L10.5,10.5 M20,14 V20 H14 M20,20 L13.5,13.5");
    public static readonly Geometry Collapse = Shape("M4.5,10.5 H10.5 V4.5 M10.5,10.5 L4,4 M19.5,13.5 H13.5 V19.5 M13.5,13.5 L20,20");
    public static readonly Geometry Enter = Shape("M19.5,5 V11 A3,3 0 0 1 16.5,14 H5 M9,9.6 L4.6,14 L9,18.4");
    public static readonly Geometry Trash = Shape("M4,6.5 H20 M9,6.5 V4.5 A1,1 0 0 1 10,3.5 H14 A1,1 0 0 1 15,4.5 V6.5 M6,6.5 L6.9,19 A1.6,1.6 0 0 0 8.5,20.5 H15.5 A1.6,1.6 0 0 0 17.1,19 L18,6.5 M10,10.5 V16.5 M14,10.5 V16.5");
    public static readonly Geometry Plus = Shape("M12,4.5 V19.5 M4.5,12 H19.5");
    public static readonly Geometry Cross = Shape("M6,6 L18,18 M18,6 L6,18");
    public static readonly Geometry Left = Shape("M14.5,5.5 L8,12 L14.5,18.5");
    public static readonly Geometry Right = Shape("M9.5,5.5 L16,12 L9.5,18.5");
    public static readonly Geometry More = Shape("M5,10.8 A1.2,1.2 0 1 1 4.99,10.8 Z M12,10.8 A1.2,1.2 0 1 1 11.99,10.8 Z M19,10.8 A1.2,1.2 0 1 1 18.99,10.8 Z");
    public static readonly Geometry Cat = Shape("M4.2,3.4 C4.2,2.3 5.4,1.8 6.2,2.4 L9.3,4.9 C11,4.5 13,4.5 14.7,4.9 L17.8,2.4 C18.6,1.8 19.8,2.3 19.8,3.4 V9 C21,10.5 21.5,12 21.5,13.6 C21.5,18.4 17.3,21.8 12,21.8 C6.7,21.8 2.5,18.4 2.5,13.6 C2.5,12 3,10.5 4.2,9 Z");
    private static readonly Geometry Tick = Shape("M7.6,13.3 L10.8,16.4 L16.6,10");
    public static readonly Geometry Branch = Shape("M6,6.4 V17.6 M6,15 C6,10.5 17.5,13.5 17.5,8.6");

    private static readonly Geometry CloudShape = Shape("M6.6,19.5 A4.9,4.9 0 0 1 6,9.8 A6.3,6.3 0 0 1 18,9.1 A5.3,5.3 0 0 1 17.6,19.5 Z");

    private static Geometry Shape(string path)
    {
        var g = Geometry.Parse(path);
        g.Freeze();
        return g;
    }

    public static void Draw(this DrawingContext g, Geometry icon, double x, double y, double size, bool filled, int hex = Paint.White, double alpha = 1, double stroke = 1.8)
    {
        g.PushTransform(new MatrixTransform(size / 24, 0, 0, size / 24, x - size / 2, y - size / 2));
        g.DrawGeometry(filled ? Paint.Brush(hex, alpha) : null, filled ? null : Paint.Line(hex, alpha, stroke, true), icon);
        g.Pop();
    }

    /// <summary>The check box of a categorized to-do: a cat face that fills with the category color.</summary>
    public static void Mark(this DrawingContext g, bool done, int hex, double x, double y, double size)
    {
        g.Draw(Cat, x, y, size, true, done ? hex : 0x131424, done ? 1 : 0.28);
        // An open box needs a clear outline to stand out on any wallpaper.
        if (done) g.Draw(Tick, x, y, size, false, 0x1d2133, 1, 2.6);
        else g.Draw(Cat, x, y, size, false, Paint.White, 0.95, 2.2);
    }

    /// <summary>How far down the middle of the face is in a frame that just holds the head with its ears.</summary>
    public const double FaceLevel = 0.58;

    /// <summary>A plain cat head in place of a circle, centered on the face and measured with the ears.</summary>
    public static void Head(this DrawingContext g, double x, double y, double height, double alpha) =>
        g.Draw(Cat, x, y - height * 0.07, height * 1.2, true, Paint.White, alpha);

    /// <summary>Weather symbol centered on a point.</summary>
    public static void Weather(this DrawingContext g, Sky sky, bool day, double x, double y, double size)
    {
        const int warm = 0xffe3a3, pale = 0xdfe6ff, blue = 0x9be1ff;
        g.PushTransform(new MatrixTransform(size / 24, 0, 0, size / 24, x - size / 2, y - size / 2));
        void Sun(double cx, double cy, double r)
        {
            g.DrawEllipse(Paint.Brush(warm), null, new(cx, cy), r, r);
            for (var i = 0; i < 8; i++)
            {
                var (s, c) = Math.SinCos(i * Math.PI / 4);
                g.DrawLine(Paint.Line(warm, 1, 1.9, true), new(cx + c * r * 1.55, cy + s * r * 1.55), new(cx + c * r * 2, cy + s * r * 2));
            }
        }
        void Moon(double cx, double cy, double r)
        {
            var moon = Geometry.Combine(
                new EllipseGeometry(new Point(cx, cy), r, r),
                new EllipseGeometry(new Point(cx + r * 0.62, cy - r * 0.45), r * 0.88, r * 0.88), GeometryCombineMode.Exclude, null);
            g.DrawGeometry(Paint.Brush(pale), null, moon);
        }
        void Cloud(double dx, double dy, double k)
        {
            g.PushTransform(new MatrixTransform(k, 0, 0, k, dx, dy));
            g.DrawGeometry(Paint.Brush(Paint.White), null, CloudShape);
            g.Pop();
        }
        void Drops(int hex, double length, params double[] xs)
        {
            foreach (var d in xs) g.DrawLine(Paint.Line(hex, 1, 2, true), new(d, 18.4), new(d - length * 0.45, 18.4 + length));
        }
        switch (sky)
        {
            case Sky.Clear when day: Sun(12, 12, 5.2); break;
            case Sky.Clear: Moon(11.4, 12.6, 8.4); break;
            case Sky.Partly:
                if (day) Sun(15.8, 7.6, 3.6); else Moon(16.6, 7.8, 5.6);
                Cloud(-1.2, 3.4, 0.9);
                break;
            case Sky.Fog:
                Cloud(1.8, -3.4, 0.85);
                g.DrawLine(Paint.Line(pale, 0.9, 2, true), new(4, 17), new(20, 17));
                g.DrawLine(Paint.Line(pale, 0.9, 2, true), new(7, 21), new(17, 21));
                break;
            case Sky.Drizzle: Cloud(1.8, -3.4, 0.85); Drops(blue, 2, 9, 15.4); break;
            case Sky.Rain: Cloud(1.8, -3.4, 0.85); Drops(blue, 4.4, 8, 12.8, 17.6); break;
            case Sky.Snow:
                Cloud(1.8, -3.4, 0.85);
                foreach (var (sx, sy) in new[] { (7.5, 18.4), (12.0, 21.4), (16.5, 18.4) })
                    g.DrawEllipse(Paint.Brush(pale), null, new(sx, sy), 1.5, 1.5);
                break;
            case Sky.Thunder:
                Cloud(1.8, -3.4, 0.85);
                g.DrawGeometry(Paint.Brush(warm), null, Shape("M12.8,14 L8.6,19.4 H11.6 L10.4,23.4 L15.4,17.8 H12.2 L14.4,14 Z"));
                break;
            default: Cloud(0, -1, 1); break;
        }
        g.Pop();
    }
}
