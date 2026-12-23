using System;
using System.Collections.Generic;
using System.Linq;

namespace DeskKitty.Core;

/// <summary>
/// Remembers how far a widget pushed its neighbours. Deltas survive display changes. A manual
/// edit of a displaced card supersedes its automatic return position.
/// </summary>
public sealed class PushHistory
{
    public Dictionary<Piece, Arrangement> Offsets { get; set; } = [];

    public PushHistory Copy() =>
        new() { Offsets = Offsets.ToDictionary(p => p.Key, p => new Arrangement(p.Value)) };

    public Arrangement Resting(Piece root, Arrangement frames)
    {
        var result = new Arrangement(frames);
        if (!Offsets.TryGetValue(root, out var moved)) return result;
        foreach (var (key, d) in moved)
            if (frames.TryGetValue(key, out var r))
                result[key] = new(r.X + d.X, r.Y + d.Y, r.W + d.W, r.H + d.H);
        return result;
    }

    public void Forget(Piece key)
    {
        Offsets.Remove(key);
        foreach (var driver in Offsets.Keys.ToArray())
            if (Offsets[driver].ContainsKey(key)) Offsets.Remove(driver);
    }

    public void Record(Piece root, Arrangement origin, Arrangement result)
    {
        Forget(root);
        var changes = new Arrangement();
        foreach (var (key, r) in result)
        {
            if (!origin.TryGetValue(key, out var old) || old == r) continue;
            Forget(key);
            changes[key] = new(old.X - r.X, old.Y - r.Y, old.W - r.W, old.H - r.H);
        }
        if (changes.Keys.Any(k => k != root)) Offsets[root] = changes;
    }
}

/// <summary>Corners are numbered bottom left, bottom right, top left, top right.</summary>
public static class SmartLayout
{
    public const double Gap = 16;
    public const double Magnet = 6;

    public static Box Snap(Box r, IEnumerable<Box> others, int? corner, bool proportional)
    {
        List<double> xs = [], ys = [];
        var left = (corner ?? 1) % 2 == 0;
        var lower = (corner ?? 0) < 2;
        foreach (var n in others)
        {
            if (n.Bottom >= r.Y - 48 && n.Y <= r.Bottom + 48)
            {
                if (corner is null || left) xs.AddRange([n.X - r.X, n.Right + Gap - r.X]);
                if (corner is null || !left) xs.AddRange([n.Right - r.Right, n.X - Gap - r.Right]);
            }
            if (n.Right >= r.X - 48 && n.X <= r.Right + 48)
            {
                if (corner is null || lower) ys.AddRange([n.Bottom - r.Bottom, n.Y - Gap - r.Bottom]);
                if (corner is null || !lower) ys.AddRange([n.Y - r.Y, n.Bottom + Gap - r.Y]);
            }
        }
        static double Nearest(List<double> v) =>
            v.Where(d => Math.Abs(d) <= Magnet).OrderBy(Math.Abs).FirstOrDefault();
        var dx = Nearest(xs);
        var dy = Nearest(ys);
        if (corner is null) return r.Offset(dx, dy);
        var w = r.W + (left ? -dx : dx);
        var h = r.H + (lower ? dy : -dy);
        if (proportional)
        {
            if (dx != 0 && (dy == 0 || Math.Abs(dx) <= Math.Abs(dy))) h = Box.Round(w * r.H / r.W);
            else w = Box.Round(h * r.W / r.H);
        }
        return new(left ? r.Right - w : r.X, lower ? r.Y : r.Bottom - h, w, h);
    }

    /// <summary>
    /// Every preview starts from the same resting positions, so a reverse drag undoes the whole
    /// cascade without accumulating rounding errors.
    /// </summary>
    public static Arrangement? Push(Piece root, Box target, Arrangement origin, Box area)
    {
        var result = new Arrangement(origin) { [root] = target };
        List<Piece> queue = [root];
        var keys = Pieces.All.Where(k => k != root && origin.ContainsKey(k)).ToArray();
        var limit = area.Inset(DisplayLayout.Edge);
        for (var index = 0; index < queue.Count; index++)
        {
            if (index > (origin.Count + 1) * (origin.Count + 1)) return null;
            var key = queue[index];
            var r = result[key];
            var old = origin.TryGetValue(key, out var o) ? o : target;
            foreach (var other in keys)
            {
                if (other == key) continue;
                var b = result[other];
                var start = origin[other];
                var xGap = Math.Max(start.X - old.Right, old.X - start.Right);
                var yGap = Math.Max(start.Y - old.Bottom, old.Y - start.Bottom);
                var gx = xGap >= 0 ? Math.Min(Gap, xGap) : Gap;
                var gy = yGap >= 0 ? Math.Min(Gap, yGap) : Gap;
                var right = r.Right + gx - b.X;
                var left = r.X - gx - b.Right;
                var below = r.Bottom + gy - b.Y;
                var above = r.Y - gy - b.Bottom;
                if (right <= 0 || left >= 0 || below <= 0 || above >= 0) continue;
                // Do not disturb unrelated overlaps left by explicit free placement.
                if (key != root && old.Intersects(start) && !r.Intersects(b)) continue;
                var dx = start.MidX >= old.MidX ? right : left;
                var dy = start.MidY > old.MidY ? below : above;
                var vertical = (yGap >= 0) != (xGap >= 0) ? yGap >= 0 : Math.Abs(dy) <= Math.Abs(dx);
                var moved = b.Offset(vertical ? 0 : dx, vertical ? dy : 0);
                if (!limit.Contains(moved)) return null;
                result[other] = moved;
                queue.Add(other);
            }
        }
        return keys.Any(k => target.Intersects(result[k])) ? null : result;
    }

    /// <summary>Stop only the active gesture at the last fitting point before an edge.</summary>
    public static Arrangement? Fit(
        Piece root, Box start, Box target, Arrangement origin, Box area, Func<Box, Box> bound)
    {
        if (Push(root, target, origin, area) is { } full) return full;
        if (!area.Contains(start)) return null;
        var best = Push(root, start, origin, area);
        double low = 0, high = 1;
        for (var i = 0; i < 13; i++)
        {
            var t = (low + high) / 2;
            double Mix(double a, double b) => a + (b - a) * t;
            var trial = bound(new(
                Mix(start.X, target.X), Mix(start.Y, target.Y), Mix(start.W, target.W), Mix(start.H, target.H)));
            if (Push(root, trial, origin, area) is { } next) (low, best) = (t, next);
            else high = t;
        }
        return best;
    }
}
