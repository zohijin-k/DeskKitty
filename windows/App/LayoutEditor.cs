using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>Moves and resizes widgets. Only Save commits the preview to the current set of displays.</summary>
internal sealed class LayoutEditor
{
    private readonly Kitty app;
    private readonly Dictionary<Piece, (WidgetWindow Window, Handle Face)> covers = [];
    private readonly Dictionary<Piece, Level> levels = [];
    private readonly DispatcherTimer motion = new(DispatcherPriority.Render) { Interval = TimeSpan.FromMilliseconds(15) };
    private readonly Arrangement targets = [];
    private WidgetWindow? bar;
    private TextBlock? info;
    private Button? mode;
    private Arrangement staged = [];
    private PushHistory history = new(), draft = new(), dragHistory = new();
    private Arrangement? dragOrigin;
    private (Piece Key, Box Start, int? Corner, double Dx, double Dy, DisplayInfo Display)? last;
    private List<DisplayInfo> displays = [];
    private bool dirty;

    public bool Active { get; private set; }
    public Arrangement Saved { get; private set; } = [];
    public bool Custom => Saved.Count > 0;
    public static bool Smart => !Settings.Now.FreePlacement;

    public LayoutEditor(Kitty app)
    {
        this.app = app;
        motion.Tick += (_, _) => StepMotion();
        SelectDisplays();
    }

    /// <summary>Hot-plugging never replaces a saved arrangement. Only an explicit edit does.</summary>
    public void SelectDisplays()
    {
        if (displays.SequenceEqual(Displays.All)) return;
        displays = Displays.All;
        Saved = Settings.Now.Profiles.Resolve(displays);
        history = Settings.Now.Profiles.HistoryFor(displays);
    }

    private void Persist()
    {
        Settings.Now.Profiles.Save(Saved, displays, history);
        Settings.Save();
    }

    private Box Bounded(Piece key, Box box, Box area) =>
        DisplayLayout.Bounded(key, box, area, app.ShelfSize, DefaultLayout.Horizontal(Settings.Now.ShelfPlace));

    /// <summary>Where every widget belongs now, including those without a saved position.</summary>
    public Arrangement Resolve()
    {
        var options = app.Options;
        var wanted = DefaultLayout.Fill(Active ? staged : Saved, options, Displays.Primary.Work);
        var owners = Active ? [] : Settings.Now.Profiles.Owners(displays);
        return DefaultLayout.Recover(wanted, options.Visible, (key, box) =>
            // Keep a widget on its own screen even if its old coordinates now touch another one.
            (owners.TryGetValue(key, out var id) ? displays.FirstOrDefault(d => d.Id == id) : null)?.Work ?? Displays.For(box).Work,
            app.ShelfSize, DefaultLayout.Horizontal(Settings.Now.ShelfPlace));
    }

    public void SetSmart(bool smart)
    {
        Settings.Now.FreePlacement = !smart;
        Settings.Save();
        if (Active) Hint();
    }

    private Arrangement Solve(
        Piece key, Box start, Box proposal, Box region, Arrangement frames, PushHistory memory, bool smart, bool snap, int? corner, bool proportional)
    {
        var next = new Arrangement(frames);
        if (!smart)
        {
            memory.Forget(key);
            next[key] = proposal;
            return next;
        }
        var visible = app.Options.Visible;
        var local = new Arrangement(frames.Where(p => p.Key == key || (visible.Contains(p.Key) && region.Contains(p.Value.Center))));
        var origin = memory.Resting(key, local);
        if (!region.Contains(start) || !origin.Values.All(region.Contains)) origin = local;
        if (!region.Contains(start)) origin[key] = proposal;
        var requested = snap && proposal != start
            ? SmartLayout.Snap(proposal, origin.Where(p => p.Key != key).Select(p => p.Value), corner, proportional) : proposal;
        if (snap && corner is not null && origin.TryGetValue(key, out var home)
            && Math.Abs(home.X - proposal.X) <= 3 && Math.Abs(home.Y - proposal.Y) <= 3
            && Math.Abs(home.W - proposal.W) <= 3 && Math.Abs(home.H - proposal.H) <= 3) requested = home;
        var result = SmartLayout.Fit(key, start, Bounded(key, requested, region), origin, region, b => Bounded(key, b, region));
        if (result is null) return next;
        foreach (var (k, box) in result) next[k] = box;
        memory.Record(key, origin, result);
        return next;
    }

    public void ResetPlacement(Piece key)
    {
        history.Forget(key);
        if (Saved.Remove(key)) Persist();
    }

    /// <summary>Save a spot for a new terminal. <paramref name="open"/> makes it visible.</summary>
    public void AddTerminal(Piece key, Piece source, Action open)
    {
        var before = Shown();
        var display = Displays.For(before[source]);
        var spot = DefaultLayout.NextTerminal(before[source], display.Work, [.. before.Values], display == Displays.Primary);
        open();
        history.Forget(key);
        Saved[key] = spot;
        Hold(before);
    }

    public void CloseTerminal(Piece key, Action close)
    {
        var before = Shown();
        before.Remove(key);
        close();
        history.Forget(key);
        Saved.Remove(key);
        Hold(before);
    }

    private Arrangement Shown()
    {
        var visible = app.Options.Visible;
        return new(app.Frames.Where(p => visible.Contains(p.Key)));
    }

    /// <summary>Save the spots of automatically placed widgets that would move otherwise.</summary>
    private void Hold(Arrangement before)
    {
        while (true)
        {
            var now = Resolve();
            var moved = before.Where(p => !Saved.ContainsKey(p.Key) && now[p.Key] != p.Value).ToList();
            if (moved.Count == 0) break;
            foreach (var (key, box) in moved) Saved[key] = box;
        }
        Persist();
    }

    /// <summary>Apply a size chosen in the menu to a widget that was already moved by hand.</summary>
    public void Preset(Piece key, Extent size)
    {
        if (!Saved.TryGetValue(key, out var start)) return;
        var region = Displays.For(start).Work;
        var frames = app.Frames;
        Saved = Solve(key, start, Bounded(key, start with { W = size.W, H = size.H }, region), region, frames, history, Smart, false, 1, false);
        Persist();
    }

    public void ResetAll()
    {
        history = new();
        Saved = [];
        Persist();
    }

    public void Begin()
    {
        if (Active) return;
        foreach (var terminal in app.Terminals.Values) terminal.Collapse();
        app.Dock.Hide();
        staged = app.Frames;
        draft = history.Copy();
        dirty = false;
        Active = true;
        foreach (var key in Pieces.All.Where(app.Options.Visible.Contains))
        {
            var window = app.Window(key);
            levels[key] = window.Level;
            window.Level = Level.Top;
            var face = new Handle(this, key);
            var cover = new WidgetWindow(key.Label() + " 편집", face, Level.Top) { Transient = true };
            covers[key] = (cover, face);
            cover.Place(staged[key].Inset(-7));
            cover.SetVisible(true);
        }
        ShowBar();
    }

    private void ShowBar()
    {
        info = new() { FontSize = 12.5, Foreground = Brushes.White, VerticalAlignment = VerticalAlignment.Center, Margin = new(12, 0, 12, 0), TextTrimming = TextTrimming.CharacterEllipsis };
        mode = new() { Width = 116, Padding = new(6, 0, 6, 0), ToolTip = "스마트 배치에서는 주변 위젯이 자동으로 자리를 옮깁니다." };
        mode.Click += (_, _) => SetSmart(!Smart);
        Button Make(string text, Action action, Brush? fill = null)
        {
            var b = new Button { Content = text, Margin = new(6, 0, 0, 0) };
            if (fill is not null) b.Background = fill;
            b.Click += (_, _) => action();
            DockPanel.SetDock(b, Dock.Right);
            return b;
        }
        var row = new DockPanel { Margin = new(12, 10, 12, 10) };
        DockPanel.SetDock(mode, Dock.Left);
        row.Children.Add(mode);
        row.Children.Add(Make("완료", () => End(true), Paint.Brush(0x78d5ff, 0.36)));
        row.Children.Add(Make("취소", () => End(false)));
        row.Children.Add(Make("초기화", ResetPreview));
        row.Children.Add(info);
        bar = new("위젯 자유 편집", new Backdrop { Radius = 20, Strength = 0.95, Child = row }, Level.Top, true) { Transient = true };
        bar.PreviewKeyDown += BarKey;
        bar.PreviewKeyUp += (_, e) => { if (Modifier(e)) { UpdateModifiers(); e.Handled = true; } };
        row.Background = Brushes.Transparent;
        row.MouseLeftButtonDown += (_, _) => bar?.DragMove();
        var area = Displays.Primary.Work;
        bar.Place(new(Math.Round(area.MidX - 285), area.Bottom - 68, 570, 52));
        bar.SetVisible(true);
        Hint();
        bar.Raise();
        Native.SetForegroundWindow(bar.Handle);
        bar.Activate();
    }

    private static bool Modifier(KeyEventArgs e) =>
        (e.Key == Key.System ? e.SystemKey : e.Key) is Key.LeftAlt or Key.RightAlt or Key.LeftShift or Key.RightShift;

    private void BarKey(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape) End(false);
        else if (e.Key == Key.Enter) End(true);
        else if (Modifier(e)) UpdateModifiers();
        else return;
        e.Handled = true;
    }

    private static bool Down(int key) => (Native.GetAsyncKeyState(key) & 0x8000) != 0;

    private void UpdateModifiers()
    {
        if (last is { } l) Drag(l.Key, l.Start, l.Corner, l.Dx, l.Dy, l.Display, Down(0x10), Down(0x12));
    }

    public void StartDrag(Piece key)
    {
        FinishMotion();
        dragOrigin = new(staged);
        dragHistory = draft.Copy();
        last = null;
        BringForward(key);
        Describe(key);
    }

    public void StopDrag()
    {
        dragOrigin = null;
        last = null;
        Hint();
    }

    public Box Frame(Piece key) => staged[key];

    public void Drag(Piece key, Box start, int? corner, double dx, double dy, DisplayInfo display, bool proportional, bool free)
    {
        if (!Active) return;
        Box r;
        var region = display.Work;
        if (corner is { } c)
        {
            region = Displays.For(start).Work;
            var left = c % 2 == 0;
            var lower = c < 2;
            var gx = left ? -dx : dx;
            var gy = lower ? dy : -dy;
            var min = key.Minimum();
            var w = Math.Max(min.W, start.W + gx);
            var h = Math.Max(min.H, start.H + gy);
            if (key is Piece.Clock or Piece.Shelf || proportional)
            {
                var relative = (start.W * gx + start.H * gy) / (start.W * start.W + start.H * start.H);
                var scale = Math.Max(1 + relative, Math.Max(min.W / start.W, min.H / start.H));
                (w, h) = (start.W * scale, start.H * scale);
            }
            r = Bounded(key, new(left ? start.Right - w : start.X, lower ? start.Y : start.Bottom - h, w, h), region);
            if (left) r = r with { X = start.Right - r.W };
            if (!lower) r = r with { Y = start.Bottom - r.H };
            r = Bounded(key, r, region);
        }
        else r = Bounded(key, start.Offset(dx, dy), region);
        var memory = (dragOrigin is null ? draft : dragHistory).Copy();
        if (dragOrigin is not null) last = (key, start, corner, dx, dy, display);
        var next = Solve(key, start, r, region, dragOrigin ?? staged, memory, Smart && !free, true, corner,
            proportional || key is Piece.Clock or Piece.Shelf);
        draft = memory;
        dirty = true;
        Preview(next, key, SystemParameters.ClientAreaAnimation && !Kitty.Testing);
        Describe(key);
        if (Smart && free && info is not null) info.Text = "Alt · 자유 배치";
    }

    /// <summary>The dragged widget tracks the pointer. Neighbours glide to their latest destination.</summary>
    private void Preview(Arrangement next, Piece root, bool animate)
    {
        foreach (var (key, box) in next)
        {
            if (staged.TryGetValue(key, out var old) && old == box) continue;
            if (!animate || key == root || app.Window(key).Frame.Size != box.Size)
            {
                targets.Remove(key);
                Put(key, box);
            }
            else targets[key] = box;
        }
        staged = next;
        if (targets.Count > 0) motion.Start();
    }

    private void Put(Piece key, Box box)
    {
        app.Put(key, box);
        if (covers.TryGetValue(key, out var cover)) cover.Window.Place(box.Inset(-7));
    }

    private void StepMotion()
    {
        foreach (var (key, end) in targets.ToArray())
        {
            var now = app.Window(key).Frame;
            var dx = end.X - now.X;
            var dy = end.Y - now.Y;
            if (Math.Max(Math.Abs(dx), Math.Abs(dy)) <= 2)
            {
                Put(key, end);
                targets.Remove(key);
            }
            else Put(key, now.Offset(Math.Round(dx * 0.42), Math.Round(dy * 0.42)));
        }
        if (targets.Count == 0) motion.Stop();
    }

    private void FinishMotion()
    {
        motion.Stop();
        foreach (var (key, end) in targets) Put(key, end);
        targets.Clear();
    }

    public void BringForward(Piece key)
    {
        app.Window(key).Raise();
        if (covers.TryGetValue(key, out var cover)) cover.Window.Raise();
        bar?.Raise();
    }

    private void Describe(Piece key)
    {
        if (info is not null) info.Text = $"{key.Label()}    {staged[key].W:0} × {staged[key].H:0}";
    }

    private void Hint()
    {
        if (mode is not null) mode.Content = Smart ? "스마트 배치" : "자유 배치";
        if (info is not null) info.Text = Smart ? "Alt를 누르는 동안 자유 배치" : "모서리를 끌어 크기 조절";
    }

    public void ResetPreview()
    {
        if (!Active) return;
        FinishMotion();
        StopDrag();
        draft = new();
        staged = [];
        staged = Resolve();
        foreach (var (key, box) in staged) Put(key, box);
        dirty = true;
        reset = true;
    }

    private bool reset;

    public void End(bool commit)
    {
        if (!Active) return;
        FinishMotion();
        StopDrag();
        Active = false;
        if (commit && dirty && displays.SequenceEqual(Displays.All))
        {
            // A preview that still matches the default layout is stored as a reset.
            Saved = [];
            var standard = Resolve();
            Saved = reset && standard.All(p => staged.TryGetValue(p.Key, out var b) && b == p.Value) ? [] : staged;
            history = draft;
            Persist();
        }
        reset = false;
        bar?.Close();
        (bar, info, mode) = (null, null, null);
        foreach (var (key, cover) in covers)
        {
            cover.Window.Close();
            app.Window(key).Level = levels[key];
        }
        covers.Clear();
        levels.Clear();
        staged = [];
        app.Apply();
    }

#if DESKKITTY_TESTS
    public WidgetWindow? Bar => bar;
    public int CoverCount => covers.Count;
#endif

    /// <summary>Transparent layer with corner grips. Corners: bottom left, bottom right, top left, top right.</summary>
    internal sealed class Handle : FrameworkElement
    {
        private readonly LayoutEditor editor;
        private readonly Piece key;
        private Box original;
        private Vec origin;
        private int? corner;
        private bool tracking;

        public Handle(LayoutEditor editor, Piece key)
        {
            this.editor = editor;
            this.key = key;
            Cursor = Cursors.SizeAll;
        }

        private Point[] Dots => [new(7, ActualHeight - 7), new(ActualWidth - 7, ActualHeight - 7), new(7, 7), new(ActualWidth - 7, 7)];

        private int? Grip(Point p)
        {
            var dots = Dots;
            for (var i = 0; i < 4; i++) if (Math.Abs(dots[i].X - p.X) <= 13 && Math.Abs(dots[i].Y - p.Y) <= 13) return i;
            return null;
        }

        protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e)
        {
            editor.StartDrag(key);
            original = editor.Frame(key);
            origin = Displays.Cursor(out _);
            corner = Grip(e.GetPosition(this));
            tracking = CaptureMouse();
            InvalidateVisual();
            e.Handled = true;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            if (!tracking)
            {
                Cursor = Grip(e.GetPosition(this)) switch { 0 or 3 => Cursors.SizeNESW, 1 or 2 => Cursors.SizeNWSE, _ => Cursors.SizeAll };
                return;
            }
            var p = Displays.Cursor(out var display);
            editor.Drag(key, original, corner, p.X - origin.X, p.Y - origin.Y, display, Down(0x10), Down(0x12));
        }

        protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e) => ReleaseMouseCapture();

        protected override void OnLostMouseCapture(MouseEventArgs e)
        {
            if (!tracking) return;
            tracking = false;
            editor.StopDrag();
            InvalidateVisual();
        }

        protected override void OnRender(DrawingContext g)
        {
            var r = new Rect(7, 7, Math.Max(1, ActualWidth - 14), Math.Max(1, ActualHeight - 14));
            var tint = tracking ? 0x9deaff : Paint.White;
            // Nearly transparent pixels still receive the mouse. Fully transparent ones do not.
            g.DrawRectangle(Paint.Brush(Paint.White, 0.008), null, new(0, 0, ActualWidth, ActualHeight));
            g.Pill(r, 14, Paint.Brush(Paint.White, tracking ? 0.06 : 0.02), Paint.Line(0x242331, 0.4, 3));
            g.Pill(r, 14, null, Paint.Line(tint, 0.95, 1.4));
            foreach (var p in Dots) g.DrawEllipse(Paint.Brush(tint), Paint.Line(0x131620, 0.62, 1), p, 5.5, 5.5);
        }
    }
}
