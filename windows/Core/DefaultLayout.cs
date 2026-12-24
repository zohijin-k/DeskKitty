using System;
using System.Collections.Generic;
using System.Linq;

namespace DeskKitty.Core;

public enum ShelfPlace { BottomRight, BottomCenter, BelowClock, RightColumn, LeftColumn }

public static class CardSizes
{
    /// <summary>Small, medium and large sizes for weather, calendar and to-do cards.</summary>
    public static readonly Extent[][] Options =
    [
        [new(142, 72), new(164, 82), new(188, 94)],
        [new(304, 64), new(344, 82), new(392, 90)],
        [new(184, 124), new(208, 136), new(216, 178)],
    ];
}

public sealed record LayoutOptions
{
    public bool Corner { get; init; } = true;
    public double ClockPercent { get; init; } = 115;
    public Extent Weather { get; init; } = CardSizes.Options[0][0];
    public Extent Calendar { get; init; } = CardSizes.Options[1][0];
    public Extent Reminders { get; init; } = CardSizes.Options[2][2];
    public ShelfPlace Shelf { get; init; } = ShelfPlace.BottomRight;
    public int Folders { get; init; }
    public HashSet<Piece> Visible { get; init; } = [.. Pieces.Kinds];
}

/// <summary>
/// The arrangement before anything is dragged. Windows keeps desktop icons on the left, so the
/// group starts at the top right and leaves a column free on the left.
/// </summary>
public static class DefaultLayout
{
    public const double IconColumn = 180;
    public const double StripHeight = 96;
    private const double Margin = 32;
    private const double Gap = 16;

    public static bool Horizontal(ShelfPlace place) => place is not (ShelfPlace.RightColumn or ShelfPlace.LeftColumn);

    public static Extent ShelfSize(ShelfPlace place, int folders) => Horizontal(place)
        ? new(16 + Math.Max(2, folders) * 118, StripHeight)
        : new(240, 57 + 53 * folders);

    /// <summary>The working area without the column of desktop icons.</summary>
    public static Box Quiet(Box area) => area with { X = area.X + IconColumn - 24, W = Math.Max(1, area.W - IconColumn + 24) };

    /// <summary>Free space near another terminal, or partly over it when the screen is full.</summary>
    public static Box NextTerminal(Box near, Box area, IReadOnlyList<Box> occupied, bool icons)
    {
        foreach (var region in icons ? new[] { Quiet(area), area } : [area])
            foreach (var size in new Extent[] { near.Size, new(320, 154), Piece.Terminal.Minimum() })
                if (DisplayLayout.Vacant(new(near.X, near.Bottom + Gap, size.W, size.H), region, occupied) is { } free) return free;
        // Leave a strip of the other terminal visible in both directions, so that a click can bring it forward.
        Box Beside(double x, double y) => DisplayLayout.Bounded(Piece.Terminal, near.Offset(x, y), area, new(1, 1), true);
        foreach (var (x, y) in new[] { (28, 28), (28, -28), (-28, 28), (-28, -28) })
            if (Beside(x, y) is var over && Math.Abs(over.X - near.X) >= 28 && Math.Abs(over.Y - near.Y) >= 28) return over;
        return Beside(28, 28);
    }

    /// <summary>
    /// Fill in every widget that has no saved position. Saved widgets are never moved, and a
    /// newly enabled widget looks for free space around them.
    /// </summary>
    public static Arrangement Fill(Arrangement saved, LayoutOptions o, Box area)
    {
        var result = new Arrangement(saved);
        var occupied = saved.Where(p => o.Visible.Contains(p.Key)).Select(p => p.Value).ToList();
        var quiet = Quiet(area);
        var shelfSize = ShelfSize(o.Shelf, o.Folders);
        var horizontal = Horizontal(o.Shelf);

        void Put(Piece key, params Box[] choices)
        {
            if (result.ContainsKey(key)) return;
            Box? found = null;
            foreach (var region in new[] { quiet, area })
                foreach (var c in choices)
                    if (found is null) found = DisplayLayout.Vacant(c, region, occupied);
            var box = found ?? DisplayLayout.Bounded(key, choices[^1], area, shelfSize, horizontal);
            result[key] = box;
            if (o.Visible.Contains(key)) occupied.Add(box);
        }

        bool Shown(Piece key) => o.Visible.Contains(key);
        var cards = Shown(Piece.Weather) || Shown(Piece.Calendar) || Shown(Piece.Reminders);
        var row = Math.Max(o.Weather.H, o.Calendar.H);
        var bottomShelf = Shown(Piece.Shelf) && o.Shelf is ShelfPlace.BottomRight or ShelfPlace.BottomCenter
            ? StripHeight + 45 : 24;
        Box clock;
        double below;
        if (o.Corner)
        {
            var side = cards ? o.Reminders.W + Gap : 0;
            var scale = Math.Max(0.37, Math.Min(o.ClockPercent / 100, Math.Min(
                (area.W - Margin - side - IconColumn) / 418,
                (area.H - 24 - (cards ? row + Gap : 0) - bottomShelf) / 216)));
            var size = new Extent(Math.Ceiling(418 * scale), Math.Ceiling(216 * scale));
            var y = area.Y + 24;
            var column = area.Right - Margin - (cards ? o.Reminders.W : 0);
            clock = new(column - (cards ? Gap : 0) - size.W, y, size.W, size.H);
            var x = Math.Min(clock.X, column - Gap - o.Calendar.W);
            Put(Piece.Clock, clock);
            clock = result[Piece.Clock];
            Put(Piece.Reminders, new Box(column, y, o.Reminders.W, o.Reminders.H));
            below = (Shown(Piece.Clock) ? clock.Bottom : y - Gap) + Gap;
            // A small clock must not push the week underneath the to-do card.
            if (x + o.Calendar.W + Gap + o.Weather.W > column - Gap)
                below = Math.Max(below, y + (Shown(Piece.Reminders) ? o.Reminders.H + Gap : 0));
            Put(Piece.Calendar, new Box(x, below + Math.Floor((row - o.Calendar.H) / 2), o.Calendar.W, o.Calendar.H));
            Put(Piece.Weather, new Box(
                x + o.Calendar.W + Gap, below + Math.Floor((row - o.Weather.H) / 2), o.Weather.W, o.Weather.H));
        }
        else
        {
            var tall = o.Reminders.H;
            var scale = Math.Max(0.37, Math.Min(o.ClockPercent / 100, Math.Min(
                (area.W - 2 * IconColumn) / 418, (area.H - 40 - (cards ? tall + Gap : 0) - bottomShelf) / 216)));
            var size = new Extent(Math.Ceiling(418 * scale), Math.Ceiling(216 * scale));
            var total = 2 * o.Weather.W + o.Reminders.W + 2 * Gap;
            var x = Math.Floor(area.MidX - total / 2);
            var y = area.Y + 40;
            Put(Piece.Weather, new Box(x, y, o.Weather.W, o.Weather.H));
            Put(Piece.Calendar, new Box(x + o.Weather.W + Gap, y, o.Weather.W, o.Weather.H));
            Put(Piece.Reminders, new Box(x + 2 * (o.Weather.W + Gap), y, o.Reminders.W, tall));
            Put(Piece.Clock, new Box(
                Math.Floor(area.MidX - size.W / 2), cards ? y + tall + Gap : y + 60, size.W, size.H));
            clock = result[Piece.Clock];
            below = clock.Bottom + Gap;
        }

        var shelf = o.Shelf switch
        {
            ShelfPlace.BottomRight => new Box(area.Right - Margin - shelfSize.W, area.Bottom - 29 - shelfSize.H, shelfSize.W, shelfSize.H),
            ShelfPlace.BottomCenter => new Box(Math.Floor(area.MidX - shelfSize.W / 2), area.Bottom - 29 - shelfSize.H, shelfSize.W, shelfSize.H),
            ShelfPlace.BelowClock => new Box(clock.X, (o.Corner && cards ? below + row + Gap : below), shelfSize.W, shelfSize.H),
            ShelfPlace.RightColumn => new Box(area.Right - Margin - shelfSize.W, area.Y + 24, shelfSize.W, shelfSize.H),
            _ => new Box(area.X + IconColumn, area.Y + 24, shelfSize.W, shelfSize.H),
        };
        if (!result.ContainsKey(Piece.Shelf))
        {
            var fitted = DisplayLayout.Bounded(Piece.Shelf, shelf, area, shelfSize, horizontal);
            // Bounded keeps the top left corner. Restore the right margin after shrinking.
            if (fitted.W < shelf.W && o.Shelf != ShelfPlace.LeftColumn)
                fitted = fitted with { X = Math.Max(area.X + 8, area.Right - Margin - fitted.W) };
            Put(Piece.Shelf, fitted);
        }

        var sky = result[Piece.Weather];
        var week = result[Piece.Calendar];
        var top = (Shown(Piece.Weather) || Shown(Piece.Calendar) ? Math.Max(sky.Bottom, week.Bottom) : clock.Bottom) + Gap;
        Put(Piece.Garden, new Box(week.X, top, Math.Clamp(week.W, 250, 360), 138), new Box(week.X, top, 218, 98));
        Put(Piece.Monitor, new Box(sky.X, top, Math.Clamp(sky.W, 170, 240), 138), new Box(sky.X, top, 146, 98));
        Put(Piece.Terminal, new Box(week.X, top, 380, 178), new Box(week.X, top, 320, 154), new Box(week.X, top, 285, 148));
        Put(Piece.Focus, new Box(week.X, top, 264, 84), new Box(week.X, top, 200, 64));
        Put(Piece.Today, new Box(week.X, top, 240, 240), new Box(week.X, top, 216, 178), new Box(week.X, top, 184, 124));
        var last = result[Piece.Terminal];
        foreach (var key in Pieces.Terminals)
        {
            if (!Shown(key)) continue;
            if (!result.ContainsKey(key)) occupied.Add(result[key] = NextTerminal(last, area, occupied, true));
            last = result[key];
        }
        return result;
    }

    /// <summary>
    /// Bring widgets back on screen after a resolution change. Intentional overlaps are left alone
    /// and the saved arrangement is not modified.
    /// </summary>
    public static Arrangement Recover(
        Arrangement wanted, HashSet<Piece> visible, Func<Piece, Box, Box> regionFor, Extent shelf, bool horizontal)
    {
        var result = new Arrangement();
        var displaced = new List<Piece>();
        foreach (var (key, r) in wanted)
        {
            var region = regionFor(key, r);
            if (visible.Contains(key) && !region.Contains(r)) displaced.Add(key);
            else result[key] = DisplayLayout.Bounded(key, r, region, shelf, horizontal);
        }
        var occupied = result.Where(p => visible.Contains(p.Key)).Select(p => p.Value).ToList();
        foreach (var key in displaced)
        {
            var region = regionFor(key, wanted[key]);
            var clamped = DisplayLayout.Bounded(key, wanted[key], region, shelf, horizontal);
            var min = key.Minimum();
            var small = DisplayLayout.Bounded(key, new(clamped.X, clamped.Y, min.W, min.H), region, shelf, horizontal);
            var target = DisplayLayout.Vacant(clamped, region, occupied)
                ?? DisplayLayout.Vacant(small, region, occupied) ?? clamped;
            result[key] = target;
            occupied.Add(target);
        }
        return result;
    }
}
