using System;
using System.Collections.Generic;
using System.Linq;

namespace DeskKitty.Core;

/// <summary>
/// One monitor. <c>Frame</c> keeps the physical origin and divides only the size by the scale.
/// Physical monitors never overlap and scales are at least 100%, so neither do these frames.
/// </summary>
public sealed record DisplayInfo(string Id, Box Frame, Box Work, double Scale, bool BuiltIn)
{
    /// <summary>Identical panels may report the same identity. Number them from left to right.</summary>
    public static List<DisplayInfo> Distinct(IReadOnlyList<DisplayInfo> displays) =>
        displays.Select(d =>
        {
            var same = displays.Where(o => o.Id == d.Id).ToList();
            if (same.Count < 2) return d;
            var rank = same.Count(o => o.Frame.X < d.Frame.X || (o.Frame.X == d.Frame.X && o.Frame.Y < d.Frame.Y));
            return d with { Id = $"{d.Id}-{rank}" };
        }).ToList();

    public Vec ToLayout(double px, double py) =>
        new(Frame.X + (px - Frame.X) / Scale, Frame.Y + (py - Frame.Y) / Scale);

    public (int X, int Y, int W, int H) ToPixels(Box b) => (
        (int)Box.Round(Frame.X + (b.X - Frame.X) * Scale), (int)Box.Round(Frame.Y + (b.Y - Frame.Y) * Scale),
        Math.Max(1, (int)Box.Round(b.W * Scale)), Math.Max(1, (int)Box.Round(b.H * Scale)));
}

public sealed record Placement(string Display, Box Local);

/// <summary>A placement belongs to a display and is measured from its top left corner.</summary>
public sealed class ScreenProfiles
{
    public Dictionary<string, Dictionary<Piece, Placement>> Layouts { get; set; } = [];
    public Dictionary<string, PushHistory> History { get; set; } = [];

    public static string Key(IEnumerable<DisplayInfo> screens) =>
        string.Join("|", screens.Select(s => s.Id).Order(StringComparer.Ordinal));

    /// <summary>
    /// When the lid opens, keep the external pair in place until a separate three-screen
    /// arrangement is saved. An empty saved layout is an explicit reset.
    /// </summary>
    private string? Source(IReadOnlyList<DisplayInfo> screens)
    {
        var key = Key(screens);
        if (Layouts.ContainsKey(key)) return key;
        var external = screens.Where(s => !s.BuiltIn).ToList();
        if (external.Count != 2) return null;
        key = Key(external);
        return Layouts.ContainsKey(key) ? key : null;
    }

    public PushHistory HistoryFor(IReadOnlyList<DisplayInfo> screens) =>
        Source(screens) is { } key && History.TryGetValue(key, out var h) ? h.Copy() : new();

    public Dictionary<Piece, string> Owners(IReadOnlyList<DisplayInfo> screens) =>
        Source(screens) is { } key ? Layouts[key].ToDictionary(p => p.Key, p => p.Value.Display) : [];

    public Arrangement Resolve(IReadOnlyList<DisplayInfo> screens)
    {
        var result = new Arrangement();
        if (Source(screens) is not { } key) return result;
        foreach (var (piece, place) in Layouts[key])
            if (place.Local.Valid && screens.FirstOrDefault(s => s.Id == place.Display) is { } d)
                result[piece] = place.Local.Offset(d.Frame.X, d.Frame.Y);
        return result;
    }

    public void Save(Arrangement frames, IReadOnlyList<DisplayInfo> screens, PushHistory history)
    {
        if (screens.Count == 0) return;
        var areas = screens.Select(s => s.Frame).ToList();
        var saved = new Dictionary<Piece, Placement>();
        foreach (var (piece, box) in frames)
        {
            var d = screens[DisplayLayout.Region(box, areas)];
            saved[piece] = new(d.Id, box.Offset(-d.Frame.X, -d.Frame.Y));
        }
        Layouts[Key(screens)] = saved;
        History[Key(screens)] = history.Copy();
    }
}
