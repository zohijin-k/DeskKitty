using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Input;
using System.Windows.Media;
using DeskKitty.Core;

namespace DeskKitty;

internal sealed record ShelfEntry(PinnedFolder Pin, string Path)
{
    public string Name => System.IO.Path.GetFileName(System.IO.Path.TrimEndingDirectorySeparator(Path)) is { Length: > 0 } n ? n : Path;
}

/// <summary>Folder shortcuts in a strip or a column. The folders themselves stay where they are.</summary>
internal sealed class ShelfView : Tile
{
    private int hover = -1;
    private bool dropping;

    public IReadOnlyList<ShelfEntry> Entries = [];
    public bool Horizontal = true;
    public Action<ShelfEntry>? Opened { get; set; }
    public Action<ShelfEntry>? Removing { get; set; }
    public Action<ShelfEntry?>? Context { get; set; }
    public Func<IEnumerable<string>, bool>? Dropped { get; set; }

    public ShelfView() : base("폴더 보관함") => AllowDrop = true;

    private Extent Design => DefaultLayout.ShelfSize(Horizontal ? ShelfPlace.BottomRight : ShelfPlace.RightColumn, Entries.Count);
    private double Unit => Math.Min(ActualWidth / Design.W, ActualHeight / Design.H);

    private Rect Cell(int i)
    {
        if (!Horizontal) return new(0, 47 + i * 53, Design.W, 53);
        var step = (Design.W - 16) / Math.Max(1, Entries.Count);
        return new(8 + i * step, 5, step, Design.H - 10);
    }

    private Rect Minus(int i)
    {
        var r = Cell(i);
        return Horizontal ? new(r.Right - 27, r.Y + 5, 22, 22) : new(r.Right - 39, r.Y + 15.5, 22, 22);
    }

    private Point Local(Point p) => new(p.X / Unit, p.Y / Unit);

    private int Hit(Point p)
    {
        for (var i = 0; i < Entries.Count; i++) if (Cell(i).Contains(p)) return i;
        return -1;
    }

    protected override void OnMouseMove(MouseEventArgs e) => Point(Hit(Local(e.GetPosition(this))));
    protected override void OnMouseLeave(MouseEventArgs e) => Point(-1);

    private void Point(int next)
    {
        if (next == hover) return;
        hover = next;
        ToolTip = next >= 0 ? Entries[next].Path : null;
        InvalidateVisual();
    }

    protected override void OnClick(Point p)
    {
        p = Local(p);
        var i = Hit(p);
        if (Entries.Count == 0) Clicked?.Invoke();
        else if (i < 0) Context?.Invoke(null);
        else if (i == hover && Minus(i).Contains(p)) Removing?.Invoke(Entries[i]);
        else Opened?.Invoke(Entries[i]);
    }

    protected override void OnMouseRightButtonUp(MouseButtonEventArgs e)
    {
        e.Handled = true;
        var i = Hit(Local(e.GetPosition(this)));
        Context?.Invoke(i < 0 ? null : Entries[i]);
    }

    private static string[] Folders(DragEventArgs e) =>
        e.Data.GetData(DataFormats.FileDrop) is string[] paths ? [.. paths.Where(Directory.Exists)] : [];

    protected override void OnDragEnter(DragEventArgs e) => OnDragOver(e);
    protected override void OnDragOver(DragEventArgs e)
    {
        var ok = Folders(e).Length > 0;
        // Never offer Move. Explorer would delete the original after a move.
        e.Effects = !ok ? DragDropEffects.None
            : e.AllowedEffects.HasFlag(DragDropEffects.Link) ? DragDropEffects.Link
            : e.AllowedEffects & DragDropEffects.Copy;
        e.Handled = true;
        if (dropping != ok) { dropping = ok; InvalidateVisual(); }
    }

    protected override void OnDragLeave(DragEventArgs e) { dropping = false; InvalidateVisual(); }
    protected override void OnDrop(DragEventArgs e)
    {
        var folders = Folders(e);
        e.Effects = e.AllowedEffects.HasFlag(DragDropEffects.Link) ? DragDropEffects.Link : e.AllowedEffects & DragDropEffects.Copy;
        e.Handled = true;
        dropping = false;
        InvalidateVisual();
        // Return to Explorer before showing any notice.
        if (folders.Length > 0) Dispatcher.BeginInvoke(() => Dropped?.Invoke(folders));
    }

    protected override void OnRender(DrawingContext g)
    {
        var k = Unit;
        g.Card(Bounds, (Horizontal ? 22 : 23) * k, 0.66);
        g.PushTransform(new ScaleTransform(k, k));
        var icon = Shell.FolderIcon(128);
        if (Horizontal)
        {
            if (Entries.Count == 0) g.Label("＋  폴더 추가", Design.W / 2, Design.H / 2, 14, FontWeights.SemiBold, align: TextAlignment.Center);
            for (var i = 0; i < Entries.Count; i++)
            {
                var r = Cell(i);
                var x = r.X + r.Width / 2;
                if (i == hover) g.Pill(new(r.X + 1, r.Y + 1, r.Width - 2, r.Height - 2), 16, Paint.Brush(Paint.White, 0.14));
                var side = Math.Min(r.Width - 10, i == hover ? 58 : 54);
                if (icon is not null) g.DrawImage(icon, new(x - side / 2, 38 - side / 2, side, side));
                g.Label(Entries[i].Name, x, 77, 12, FontWeights.SemiBold, align: TextAlignment.Center, max: r.Width - 8);
            }
        }
        else
        {
            g.Label(Entries.Count == 0 ? "폴더 추가…" : "내 폴더", 22, 27, 15, FontWeights.Bold);
            for (var i = 0; i < Entries.Count; i++)
            {
                var r = Cell(i);
                if (i == hover) g.Pill(new(10, r.Y + 1, 220, 51), 13, Paint.Brush(Paint.White, 0.12));
                if (icon is not null) g.DrawImage(icon, new(18, r.Y + 6, 41, 41));
                g.Label(Entries[i].Name, 69, r.Y + 26.5, 13, FontWeights.Medium, max: 130);
                if (i != hover)
                {
                    var arrow = Paint.Line(Paint.White, 0.58, 1.6, true);
                    g.DrawLine(arrow, new(211, r.Y + 22.5), new(215, r.Y + 26.5));
                    g.DrawLine(arrow, new(215, r.Y + 26.5), new(211, r.Y + 30.5));
                }
                if (i < Entries.Count - 1) g.Pill(new(69, r.Bottom, 151, 0.7), 0.3, Paint.Brush(Paint.White, 0.2));
            }
        }
        if (hover >= 0 && hover < Entries.Count && !dropping)
        {
            var r = Minus(hover);
            var c = new Point(r.X + r.Width / 2, r.Y + r.Height / 2);
            g.DrawEllipse(Paint.Brush(0x353539, 0.95), Paint.Line(Paint.White, 0.55, 0.8), c, 9, 9);
            g.Pill(new(c.X - 4.5, c.Y - 0.85, 9, 1.7), 0.85, Paint.Brush(Paint.White));
        }
        if (dropping) g.Pill(new(2, 2, Design.W - 4, Design.H - 4), 21, Paint.Brush(0x72cfff, 0.18), Paint.Line(0xa3deff, 1, 2));
        g.Pop();
    }
}
