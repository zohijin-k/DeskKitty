using System;
using System.Collections.Generic;

namespace DeskKitty.Core;

public readonly record struct Vec(double X, double Y);

public readonly record struct Extent(double W, double H);

/// <summary>A rectangle in layout units. Y grows downwards, as it does on Windows.</summary>
public readonly record struct Box(double X, double Y, double W, double H)
{
    public double Right => X + W;
    public double Bottom => Y + H;
    public double MidX => X + W / 2;
    public double MidY => Y + H / 2;
    public Vec Center => new(MidX, MidY);
    public Extent Size => new(W, H);
    public bool Valid =>
        double.IsFinite(X) && double.IsFinite(Y) && double.IsFinite(W) && double.IsFinite(H) && W > 0 && H > 0;

    public Box Inset(double d) => new(X + d, Y + d, W - 2 * d, H - 2 * d);
    public Box Offset(double dx, double dy) => new(X + dx, Y + dy, W, H);
    public bool Contains(Vec p) => p.X >= X && p.X < Right && p.Y >= Y && p.Y < Bottom;
    public bool Contains(Box b) => b.X >= X && b.Y >= Y && b.Right <= Right && b.Bottom <= Bottom;
    public bool Intersects(Box b) => b.X < Right && b.Right > X && b.Y < Bottom && b.Bottom > Y;

    public double Overlap(Box b) =>
        Math.Max(0, Math.Min(Right, b.Right) - Math.Max(X, b.X))
        * Math.Max(0, Math.Min(Bottom, b.Bottom) - Math.Max(Y, b.Y));

    public static double Round(double v) => Math.Round(v, MidpointRounding.AwayFromZero);
}

/// <summary>Names are persisted with the layout. Add new widgets at the end.</summary>
public enum Piece { Clock, Weather, Calendar, Reminders, Shelf, Garden, Monitor, Terminal, Focus, Today, Terminal2, Terminal3, Terminal4 }

public static class Pieces
{
    public static readonly Piece[] All = Enum.GetValues<Piece>();
    public static readonly Piece[] Terminals = [Piece.Terminal, Piece.Terminal2, Piece.Terminal3, Piece.Terminal4];
    /// <summary>One of each widget, without the additional terminals.</summary>
    public static readonly Piece[] Kinds = Array.FindAll(All, p => p == Piece.Terminal || !p.IsTerminal());
    public static bool IsTerminal(this Piece p) => Array.IndexOf(Terminals, p) >= 0;

    private static readonly string[] Labels =
        ["시계", "날씨", "달력", "일정", "폴더", "GitHub 잔디", "시스템 모니터", "터미널", "포모도로", "To do list", "터미널 2", "터미널 3", "터미널 4"];

    public static string Label(this Piece p) => Labels[(int)p];

    public static Extent Minimum(this Piece p) => p switch
    {
        Piece.Focus => new(200, 64),
        Piece.Terminal or Piece.Terminal2 or Piece.Terminal3 or Piece.Terminal4 => new(285, 148),
        Piece.Clock => new(154, 80),
        Piece.Weather => new(122, 62),
        Piece.Calendar => new(146, 60),
        Piece.Reminders => new(146, 121),
        Piece.Today => new(160, 121),
        Piece.Garden => new(218, 98),
        Piece.Monitor => new(146, 98),
        _ => new(155, 66),
    };
}

public sealed class Arrangement : Dictionary<Piece, Box>
{
    public Arrangement() { }
    public Arrangement(IEnumerable<KeyValuePair<Piece, Box>> other) : base(other) { }

    public bool Same(Arrangement other)
    {
        if (Count != other.Count) return false;
        foreach (var (key, box) in this)
            if (!other.TryGetValue(key, out var b) || b != box) return false;
        return true;
    }
}

public static class DisplayLayout
{
    /// <summary>Distance kept between a widget and the edge of the working area.</summary>
    public const double Edge = 8;

    /// <summary>
    /// The screen with the largest visible portion. A disconnected monitor falls back to
    /// the primary screen without replacing the saved position.
    /// </summary>
    public static int Region(Box frame, IReadOnlyList<Box> screens)
    {
        var best = screens.Count > 0 ? 0 : -1;
        double score = 0;
        for (var i = 0; i < screens.Count; i++)
        {
            var size = frame.Overlap(screens[i]);
            if (size > score) (best, score) = (i, size);
        }
        return best;
    }

    public static Box Bounded(Piece key, Box proposed, Box area, Extent shelf, bool horizontal)
    {
        var f = area.Inset(Edge);
        if (f.W < 1 || f.H < 1) return area;
        var min = key.Minimum();
        var w = Math.Min(f.W, Math.Max(min.W, proposed.W));
        var h = Math.Min(f.H, Math.Max(min.H, proposed.H));
        if (key == Piece.Clock)
        {
            h = Box.Round(w * 216 / 418);
            if (h > f.H)
            {
                h = f.H;
                w = Math.Floor(h * 418 / 216);
            }
        }
        if (key == Piece.Shelf)
        {
            var requested = horizontal ? proposed.H / shelf.H : proposed.W / shelf.W;
            var k = Math.Min(Math.Max(0.7, requested), Math.Min(f.W / shelf.W, f.H / shelf.H));
            w = Box.Round(shelf.W * k);
            h = Box.Round(shelf.H * k);
        }
        w = Math.Min(f.W, Math.Max(1, Box.Round(w)));
        h = Math.Min(f.H, Math.Max(1, Box.Round(h)));
        var x = Math.Max(f.X, Math.Min(Box.Round(proposed.X), f.Right - w));
        var y = Math.Max(f.Y, Math.Min(Box.Round(proposed.Y), f.Bottom - h));
        return new(x, y, w, h);
    }

    /// <summary>Try free edges before accepting an overlap on a smaller screen.</summary>
    public static Box? Vacant(Box frame, Box area, IReadOnlyList<Box> occupied)
    {
        var bounds = area.Inset(Edge);
        List<double> xs = [frame.X, bounds.X, bounds.Right - frame.W];
        List<double> ys = [frame.Y, bounds.Y, bounds.Bottom - frame.H];
        foreach (var o in occupied)
        {
            xs.AddRange([o.Right + 16, o.X - 16 - frame.W, o.X, o.Right - frame.W]);
            ys.AddRange([o.Bottom + 16, o.Y - 16 - frame.H, o.Y]);
        }
        Box? result = null;
        var best = double.PositiveInfinity;
        foreach (var x in xs)
            foreach (var y in ys)
            {
                var r = frame with { X = x, Y = y };
                var distance = Math.Abs(x - frame.X) + Math.Abs(y - frame.Y);
                if (distance >= best || !bounds.Contains(r)) continue;
                var free = true;
                foreach (var o in occupied)
                    if (o.Inset(-8).Intersects(r)) { free = false; break; }
                if (free) (result, best) = (r, distance);
            }
        return result;
    }
}
