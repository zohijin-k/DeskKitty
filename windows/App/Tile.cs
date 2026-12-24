using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Input;
using System.Windows.Media;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>A drawn card. A click opens it and a right click opens the DeskKitty menu.</summary>
internal abstract class Tile : FrameworkElement
{
    private bool pressed;
    public Action? Clicked { get; set; }
    public Action? Menu { get; set; }

    protected Tile(string name)
    {
        AutomationProperties.SetName(this, name);
        Cursor = Cursors.Hand;
    }

    protected Rect Bounds => new(0, 0, ActualWidth, ActualHeight);
    protected override Size MeasureOverride(Size available) => new(0, 0);
    protected override AutomationPeer OnCreateAutomationPeer() => new FrameworkElementAutomationPeer(this);

    protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e)
    {
        pressed = true;
        CaptureMouse();
        e.Handled = true;
    }

    protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
    {
        var click = pressed && Bounds.Contains(e.GetPosition(this));
        pressed = false;
        ReleaseMouseCapture();
        e.Handled = true;
        if (click) OnClick(e.GetPosition(this));
    }

    protected virtual void OnClick(Point p) => Clicked?.Invoke();

    protected override void OnMouseRightButtonUp(MouseButtonEventArgs e)
    {
        e.Handled = true;
        Menu?.Invoke();
    }

    protected static readonly string[] Days = ["일", "월", "화", "수", "목", "금", "토"];
}

internal sealed class WeatherTile() : Tile("날씨")
{
    public Conditions? Weather;

    protected override void OnRender(DrawingContext g)
    {
        g.Card(Bounds);
        var k = Math.Min(Math.Min(ActualWidth / 142, ActualHeight / 72),
            Math.Max(1, Math.Min(ActualWidth / (142 * 1.18), ActualHeight / (72 * 1.45))));
        g.PushTransform(new ScaleTransform(k, k));
        double w = ActualWidth / k, h = ActualHeight / k, mid = h / 2, x = w * 0.245, x2 = w * 0.72, pad = h * 0.23;
        var city = City.Find(Settings.Now.City)?.Name;
        if (Weather is { } now)
        {
            g.Label(city ?? "날씨", x, mid - pad, 12, FontWeights.SemiBold, align: TextAlignment.Center);
            var degrees = $"{Math.Round(now.Temperature, MidpointRounding.AwayFromZero):0}°";
            g.Label(degrees, x + 2, mid + 10, degrees.Length > 3 ? 23 : Math.Min(31, h * 0.39), FontWeights.SemiBold, align: TextAlignment.Center);
            g.Weather(now.Style.Sky, now.Day, x2, mid - pad, 21);
            g.Label(now.Style.Name, x2, mid + 3, 11, FontWeights.SemiBold, align: TextAlignment.Center);
            g.Label($"{Math.Round(now.High):0}° / {Math.Round(now.Low):0}°", x2, mid + pad + 3, 11, FontWeights.Medium, alpha: 0.83, align: TextAlignment.Center);
        }
        else
        {
            g.Weather(Sky.Partly, true, x, mid, 30);
            g.Label(city ?? "날씨", x2 - 4, mid - 9, 13, FontWeights.SemiBold, align: TextAlignment.Center);
            g.Label(city is null ? "지역 선택" : "연결 중…", x2 - 4, mid + 10, 11, FontWeights.Medium, alpha: 0.8, align: TextAlignment.Center);
        }
        g.Pop();
    }
}

internal sealed class CalendarTile() : Tile("달력")
{
    public DateTime Day = DateTime.Today;

    protected override void OnRender(DrawingContext g)
    {
        g.Card(Bounds);
        var wide = ActualWidth >= 248;
        double rw = wide ? 248 : 158, rh = wide ? 62 : 78;
        var k = Math.Min(Math.Min(ActualWidth / rw, ActualHeight / rh),
            Math.Max(1, Math.Min(ActualWidth / (rw * 1.18), ActualHeight / (rh * 1.45))));
        g.PushTransform(new ScaleTransform(k, k));
        double w = ActualWidth / k, h = ActualHeight / k, mid = h / 2;
        var title = $"{Day.Month}월 {Days[(int)Day.DayOfWeek]}요일";
        void Center(string s, double x, double y, double size, FontWeight weight, double alpha = 1) =>
            g.Label(s, x, y, size, weight, alpha: alpha, align: TextAlignment.Center);
        if (wide)
        {
            var tight = h < 75;
            double offset = tight ? 11 : 14, x0 = tight ? 40 : 44, rule = tight ? 80 : 86;
            Center($"{Day.Day}", x0, mid - 8, tight ? 26 : 30, FontWeights.Bold);
            Center(title, x0, mid + offset + 6, 11, FontWeights.Medium, 0.9);
            var tall = tight ? 38 : 48;
            g.Pill(new(rule, mid - tall / 2, 0.8, tall), 0.4, Paint.Brush(Paint.White, 0.25));
            var step = (w - rule - 16) / 7;
            for (var i = 0; i < 7; i++)
            {
                var d = Day.AddDays(i);
                var x = rule + 8 + (i + 0.5) * step;
                if (i == 0) g.DrawEllipse(Paint.Brush(Paint.White, 0.29), null, new(x, mid + offset), 11, 11);
                Center(Days[(int)d.DayOfWeek], x, mid - offset, 11, FontWeights.Medium, 0.86);
                Center($"{d.Day}", x, mid + offset, 13, i == 0 ? FontWeights.Bold : FontWeights.SemiBold);
            }
        }
        else
        {
            var left = (w - 158) / 2;
            Center($"{Day.Day}", left + 41, mid - 8, 30, FontWeights.Bold);
            Center(title, left + 41, mid + 20, 11, FontWeights.Medium, 0.86);
            g.Pill(new(left + 80, mid - 24, 0.8, 48), 0.4, Paint.Brush(Paint.White, 0.24));
            for (var i = 1; i <= 3; i++)
            {
                var d = Day.AddDays(i);
                var y = mid + (i - 2) * 18;
                Center(Days[(int)d.DayOfWeek], left + 103, y, 10, FontWeights.Medium, 0.78);
                Center($"{d.Day}", left + 131, y, 12, FontWeights.SemiBold);
            }
        }
        g.Pop();
    }
}

/// <summary>The schedule (upcoming items with dates), or today's to-do list with categories and check boxes.</summary>
internal sealed class TodoTile(bool daily = false) : Tile(daily ? "To do list" : "일정")
{
    public static readonly int[] Colors = [0xffbfab, 0x9be1ff, 0xb3edd6, 0xffdf92, 0xd9c2ff];
    public TodoList List = new();
    public int Mode = TodoList.Automatic;
    /// <summary>The check box of an item was clicked.</summary>
    public Action<TodoItem>? Checked { get; set; }
    /// <summary>The plus button of a category was clicked.</summary>
    public Action<TodoGroup>? Adding { get; set; }

    private const double Top = 36, Bottom = 9, HeadRow = 27, ItemRow = 21;
    private const int Loose = 0xd5d9e4;
    private readonly Dictionary<object, Rect> spots = [];
    private double scroll, overflow;

    /// <summary>Where an item's check box or a category's plus button is, if it can be clicked now.</summary>
    public Rect? Spot(object key) => spots.TryGetValue(key, out var r) ? r : null;
    public bool Scrolls => overflow > 0;

    protected override void OnClick(Point p)
    {
        foreach (var (key, area) in spots)
        {
            if (!area.Contains(p)) continue;
            if (key is TodoItem item) Checked?.Invoke(item);
            else Adding?.Invoke((TodoGroup)key);
            return;
        }
        base.OnClick(p);
    }

    protected override void OnMouseWheel(MouseWheelEventArgs e)
    {
        if (overflow <= 0) return;
        e.Handled = true;
        scroll = Math.Clamp(scroll - e.Delta / 120.0 * 2 * ItemRow, 0, overflow);
        InvalidateVisual();
    }

    private void Today(DrawingContext g, double w, double h)
    {
        spots.Clear();
        overflow = 0;
        var day = DateTime.Today;
        var items = List.Today(day).SelectMany(s => s.Items).ToList();
        var title = g.Label("To do list", 16, 18, 14, FontWeights.Bold);
        var used = items.Count == 0 ? 0
            : g.Label($"{items.Count(i => i.Done is not null)}/{items.Count}", w - 17, 18, 15, FontWeights.Bold, align: TextAlignment.Right);
        if (w - 33 - title - used > 82)
            g.Label($"{day.Month}월 {day.Day}일 {Days[(int)day.DayOfWeek]}", 16 + title + 8, 19, 11, FontWeights.Medium, alpha: 0.7);
        g.Pill(new(15, 33, w - 30, 0.8), 0.4, Paint.Brush(Paint.White, 0.25));
        if (items.Count > 0 || List.Grouped)
        {
            Sections(g, w, h);
            return;
        }
        var center = 33 + (h - 33) / 2;
        g.Mark(true, TodoList.Palette[0].Color, w / 2, center - 12, 28);
        g.Label("오늘 할 일 적기", w / 2, center + 17, 13, FontWeights.Medium, align: TextAlignment.Center);
    }

    private void Sections(DrawingContext g, double w, double h)
    {
        var sections = List.Today(DateTime.Today);
        var view = new Rect(0, Top, w, h - Top - Bottom);
        var head = List.Grouped ? HeadRow : 0;
        var total = sections.Sum(s => head + s.Items.Count * ItemRow) + 4 * (sections.Count - 1);
        overflow = Math.Max(0, total - view.Height);
        scroll = Math.Clamp(scroll, 0, overflow);
        g.PushClip(new RectangleGeometry(view));
        void Spot(object key, Rect r)
        {
            r.Intersect(view);
            if (!r.IsEmpty && r.Height > 4) spots[key] = r;
        }
        var y = Top - scroll;
        foreach (var (group, items) in sections)
        {
            var tint = group?.Color ?? (List.Grouped ? Loose : TodoList.Palette[0].Color);
            double mid;
            if (List.Grouped) Heading(group, tint);
            foreach (var item in items)
            {
                mid = y + ItemRow / 2;
                var done = item.Done is not null;
                g.Mark(done, tint, 23, mid, 17);
                Spot(item, new(10, y, 27, ItemRow));
                g.Label(item.Title, 37, mid, 12, FontWeights.Medium, alpha: done ? 0.55 : 1, max: Math.Max(20, w - 37 - 15));
                y += ItemRow;
            }
            y += 4;
        }
        void Heading(TodoGroup? group, int tint)
        {
            var name = Paint.Text(group?.Name ?? "분류 없음", 11.5, FontWeights.Bold, Paint.Brush(tint));
            name.MaxTextWidth = Math.Max(20, w - 24 - 42);
            name.MaxLineCount = 1;
            name.Trimming = TextTrimming.CharacterEllipsis;
            var mid = y + HeadRow / 2;
            var pill = new Rect(13, mid - 10.5, name.Width + (group is null ? 20 : 37), 21);
            g.Pill(pill, 10.5, Paint.Brush(Paint.White, 0.13));
            g.DrawText(name, new(pill.X + 10, mid - name.Height / 2));
            if (group is not null)
            {
                var x = pill.Right - 11.5;
                g.DrawEllipse(Paint.Brush(Paint.White, 0.2), null, new(x, mid), 8, 8);
                g.Draw(Icon.Plus, x, mid, 11, false, stroke: 2.6);
                Spot(group, new(x - 12, mid - 12, 25, 24));
            }
            y += HeadRow;
        }
        g.Pop();
        if (overflow <= 0) return;
        var thumb = Math.Max(16, view.Height * view.Height / total);
        g.Pill(new(w - 7, view.Y + (view.Height - thumb) * scroll / overflow, 3, thumb), 1.5, Paint.Brush(Paint.White, 0.35));
    }

    protected override void OnRender(DrawingContext g)
    {
        g.Card(Bounds);
        double w = ActualWidth, h = ActualHeight;
        var open = List.Open;
        if (daily)
        {
            Today(g, w, h);
            return;
        }
        if (h < 118)
        {
            var mid = h / 2;
            g.Draw(Icon.List, 32, mid, 24, false);
            g.Label("일정", 56, mid - (Mode == 0 ? 0 : 9), 14, FontWeights.SemiBold);
            if (Mode > 0) g.Label(open.Count == 0 ? "모두 완료" : $"{open.Count}개 남음", 56, mid + 11, 11, FontWeights.Medium, alpha: 0.84);
            return;
        }
        g.Label("일정", 16, 18, 14, FontWeights.Bold);
        g.Pill(new(15, 33, w - 30, 0.8), 0.4, Paint.Brush(Paint.White, 0.25));
        var center = 33 + (h - 33) / 2;
        if (Mode == 0 || (open.Count == 0 && List.Items.Count == 0))
        {
            g.Draw(Icon.List, w - 25, 18, 17, false);
            g.Draw(Icon.List, w / 2, center - 12, 27, false);
            g.Label(Mode == 0 ? "목록 열기" : "일정 추가", w / 2, center + 17, 13, FontWeights.Medium, align: TextAlignment.Center);
            return;
        }
        g.Label(open.Count > 999 ? "999+" : $"{open.Count}", w - 17, 18, open.Count > 99 ? 15 : 21, FontWeights.Bold, align: TextAlignment.Right);
        var limit = TodoList.Limit(Mode, h);
        if (open.Count == 0 || limit == 0)
        {
            var done = open.Count == 0;
            g.Draw(done ? Icon.Check : Icon.List, w / 2, center - 12, 27, false, done ? 0xb3edd6 : Paint.White);
            g.Label(done ? "모두 완료" : "남은 일정", w / 2, center + 17, 13, FontWeights.Medium, align: TextAlignment.Center);
            return;
        }
        // Show as many different items as possible before wrapping longer titles.
        var slots = TodoList.Capacity(h);
        var count = Math.Min(open.Count, limit);
        var spare = slots - count;
        var y = 38.0;
        for (var i = 0; i < count; i++)
        {
            var item = open[i];
            var late = item.When?.Late(DateTime.Today) == true;
            var suffix = item.When?.Text(DateTime.Today) ?? "";
            // A narrow widget keeps room for the title and shows only the first day.
            if (item.When is { Count: > 1 } dates && Paint.Text(suffix, 10.5, FontWeights.Medium, Paint.Brush(Paint.White)).Width > w - 124)
                suffix = dates.Contains(DateTime.Today) || late ? suffix : TodoList.DueText(dates.First, DateTime.Today) + "~";
            var used = suffix.Length == 0 ? 0 : 6 + g.Label(
                suffix, w - 15, y + 9, 10.5, FontWeights.Medium, late ? 0xffa7a0 : Paint.White, late ? 1 : 0.7, TextAlignment.Right);
            var text = Paint.Text(item.Title, 12, FontWeights.Medium, Paint.Brush(Paint.White));
            var width = Math.Max(20, w - 34 - 14 - used);
            var wraps = spare > 0 && text.Width > width;
            if (wraps) spare--;
            text.MaxTextWidth = width;
            text.MaxLineCount = wraps ? 2 : 1;
            text.Trimming = TextTrimming.CharacterEllipsis;
            text.LineHeight = 17;
            g.DrawText(text, new(34, y + 0.5));
            g.DrawEllipse(null, Paint.Line(Colors[i % Colors.Length], 1, 1.5), new(21, y + 9), 4.2, 4.2);
            y += wraps ? 36 : 18;
        }
    }
}

internal sealed class MonitorTile() : Tile("시스템 모니터")
{
    public SystemLoad Load = new();

    private static int Tint(Pressure p) => p switch
    {
        Pressure.Normal => 0x64e5a1, Pressure.Warning => 0xffd45e, Pressure.Critical => 0xff686e, _ => 0xbabec7,
    };

    protected override void OnRender(DrawingContext g)
    {
        g.Card(Bounds);
        var k = Math.Min(Math.Min(ActualWidth / 168, ActualHeight / 104),
            Math.Max(1, Math.Min(ActualWidth / 210, ActualHeight / 138)));
        g.PushTransform(new ScaleTransform(k, k));
        double w = ActualWidth / k, h = ActualHeight / k, band = (h - 18) / 3;
        (string, double?, int)[] rows =
            [("CPU", Load.Cpu, 0x9de7ff), ("메모리", Load.Memory?.Percent, 0xd2baff), ("저장 공간", Load.Disk, 0xffd8a4)];
        for (var i = 0; i < 3; i++)
        {
            var (name, value, tint) = rows[i];
            var top = 9 + band * i;
            var y = top + band * 0.35;
            g.Label(name, 16, y, 12, FontWeights.SemiBold);
            var width = g.Label(value is { } v ? $"{v:0}%" : "–", w - 16, y, 14, FontWeights.Bold, tint, align: TextAlignment.Right);
            if (i == 1)
                g.DrawEllipse(Paint.Brush(Tint(Load.Memory?.Pressure ?? Pressure.Unavailable)), null, new(w - 16 - width - 9.5, y), 3.5, 3.5);
            var bar = new Rect(16, top + band * 0.85 - 4.5, w - 32, 4.5);
            g.Pill(bar, 2.25, Paint.Brush(Paint.White, 0.18));
            if (value is > 0) g.Pill(bar with { Width = Math.Max(4.5, bar.Width * value.Value / 100) }, 2.25, Paint.Brush(tint));
        }
        g.Pop();
    }
}

internal sealed class GardenTile() : Tile("GitHub 잔디")
{
    public Garden? Garden;
    public bool Stale;
    public DateTime Today = DateTime.Today;
    public string? Account;

    protected override void OnRender(DrawingContext g)
    {
        g.Card(Bounds);
        var k = Math.Min(Math.Min(ActualWidth / 244, ActualHeight / 104),
            Math.Max(1, Math.Min(ActualWidth / 305, ActualHeight / 138)));
        g.PushTransform(new ScaleTransform(k, k));
        double w = ActualWidth / k, h = ActualHeight / k;
        const double head = 20;
        const int mint = 0xa7ffdb;
        g.PushTransform(new TranslateTransform(12, head - 12));
        g.DrawGeometry(null, Paint.Line(mint, 1, 1.7, true), Icon.Branch);
        g.Pop();
        foreach (var (x, y) in new[] { (18.0, head - 6.5), (18.0, head + 6.5), (29.5, head - 5) })
            g.DrawEllipse(Paint.Brush(mint), null, new(x, y), 2.4, 2.4);
        var title = g.Label("GitHub", 39, head, 14, FontWeights.Bold);
        if (Garden is null)
        {
            g.Label(Stale ? "다시 연결하는 중…" : "기여 기록을 불러오는 중…", 16, h * 0.6, 12, FontWeights.Medium);
            g.Pop();
            return;
        }
        var caption = Stale ? "저장된 기록"
            : Garden.Days.TryGetValue(Garden.Key(Today), out var today) && today.Count is { } n ? $"오늘 {n:N0}회 기여" : "@" + (Account ?? "");
        g.Label(caption, w - 16, head, 12, FontWeights.SemiBold, 0xdbffef, align: TextAlignment.Right, max: Math.Max(30, w - 16 - 39 - title - 12));
        var step = Math.Min(18, (h - 47) / 7);
        var cols = Math.Min(53, (int)((w - 30) / step));
        var pitch = (w - 30) / cols;
        var size = Math.Min(step, pitch) * 0.79;
        int[] palette = [Paint.White, 0x3c937c, 0x4fc498, 0x79eab6, 0xbfffd6];
        for (var col = 0; col < cols; col++)
            for (var row = 0; row < 7; row++)
            {
                var offset = (col + 1 - cols) * 7 + row - (int)Today.DayOfWeek;
                if (offset > 0 || !Garden.Days.TryGetValue(Garden.Key(Today.AddDays(offset)), out var cell)) continue;
                var x = 15 + (col + 0.5) * pitch;
                var y = (h + 21) / 2 + (row - 3) * step;
                g.Pill(new(x - size / 2, y - size / 2, size, size), size * 0.24,
                    Paint.Brush(palette[Math.Clamp(cell.Level, 0, 4)], cell.Level == 0 ? 0.16 : 1),
                    offset == 0 ? Paint.Line(Paint.White, 1, 1.2) : null);
            }
        g.Pop();
    }
}
