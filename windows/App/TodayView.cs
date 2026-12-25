using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>The parts of the to-do card that can be clicked besides the check boxes.</summary>
internal enum Part { Previous, Date, Next, Write }

/// <summary>The to-do list of one day: categories, check boxes and one plus button.</summary>
internal sealed class TodayTile() : Tile("To do list")
{
    public TodoList List = new();
    /// <summary>An earlier day that is shown in place of today.</summary>
    public DateTime? Shown
    {
        get => shown;
        set
        {
            if (shown == value) return;
            shown = value;
            scroll = 0; // Another day starts at the top.
            InvalidateVisual();
        }
    }
    /// <summary>The height of the text box at the bottom, or 0 while nothing is written.</summary>
    public double Writing;
    /// <summary>The check box of an item was clicked.</summary>
    public Action<TodoItem>? Checked { get; set; }
    public Action<Part>? Pressed { get; set; }

    private const double Top = 36, Bottom = 9, HeadRow = 27, ItemRow = 21, Gap = 4, Arrow = 24;
    private const int Loose = 0xd5d9e4;
    private readonly Dictionary<object, Rect> spots = [];
    private DateTime? shown;
    private double scroll, overflow;
    private TodoItem? reveal;

    /// <summary>Where the check box of an item or another part is, if it can be clicked now.</summary>
    public Rect? Spot(object key) => spots.TryGetValue(key, out var r) ? r : null;
    public bool Scrolls => overflow > 0;
    public bool Scrolled => scroll > 0;

    /// <summary>Scrolls just enough to show an item.</summary>
    public void Reveal(TodoItem item)
    {
        reveal = item;
        InvalidateVisual();
    }

    public static string DayText(DateTime day, bool weekday = false) => $"{day.Month}월 {day.Day}일" + (weekday ? " " + Days[(int)day.DayOfWeek] : "");

    protected override void OnClick(Point p)
    {
        foreach (var (key, area) in spots)
        {
            if (!area.Contains(p)) continue;
            if (key is TodoItem item) Checked?.Invoke(item);
            else Pressed?.Invoke((Part)key);
            return;
        }
        if (Writing > 0 && p.Y > ActualHeight - Writing) return; // Beside the text box.
        base.OnClick(p);
    }

    protected override void OnMouseWheel(MouseWheelEventArgs e)
    {
        if (overflow <= 0) return;
        e.Handled = true;
        scroll = Math.Clamp(scroll - e.Delta / 120.0 * 2 * ItemRow, 0, overflow);
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext g)
    {
        g.Card(Bounds);
        double w = ActualWidth, h = ActualHeight;
        spots.Clear();
        overflow = 0;
        Header(g, w);
        var plus = new Rect(w - 40, h - 38, 28, 28);
        if (Shown is null) spots[Part.Write] = Rect.Inflate(plus, 4, 4);
        var sections = List.On(Shown ?? DateTime.Today, DateTime.Today);
        if (sections.Count > 0) Sections(g, sections, w, h, plus);
        else if (Shown is not null)
            g.Label("이날 적은 일이 없습니다", w / 2, 33 + (h - 33) / 2, 12, FontWeights.Medium, alpha: 0.7, align: TextAlignment.Center);
        if (Writing > 0) g.Pill(new(15, h - Writing, w - 30, 0.8), 0.4, Paint.Brush(Paint.White, 0.25));
        if (Shown is not null) return;
        g.Pill(plus, 14, Paint.Brush(Paint.White, Writing > 0 ? 0.3 : 0.18));
        g.Draw(Icon.Plus, plus.X + 14, plus.Y + 14, 17, false, stroke: 2.5);
    }

    /// <summary>
    /// The arrows and the date. The date has a fixed width, so the arrows stay under the pointer.
    /// A narrow card drops the weekday first and then the title.
    /// </summary>
    private void Header(DrawingContext g, double w)
    {
        static double Width(string text, double size, FontWeight weight) => Math.Ceiling(Paint.Text(text, size, weight, Paint.Brush(Paint.White)).Width);
        double left = 16 + Width("To do list", 14, FontWeights.Bold) + 4, end = w - 8;
        double wide = Width("12월 30일 수", 12.5, FontWeights.SemiBold) + 2, narrow = Width("12월 30일", 12.5, FontWeights.SemiBold) + 2;
        bool Fits(double slot) => end - slot - 2 * Arrow >= left;
        var titled = Fits(narrow);
        var weekday = Fits(wide) || !titled;
        var slot = weekday ? Math.Min(wide, w - 2 * Arrow - 8) : narrow;
        var x = titled ? end - slot - 2 * Arrow : w / 2 - slot / 2 - Arrow;
        if (titled) g.Label("To do list", 16, 18, 14, FontWeights.Bold);
        g.Label(DayText(Shown ?? DateTime.Today, weekday), x + Arrow + slot / 2, 18, 12.5, FontWeights.SemiBold, align: TextAlignment.Center);
        g.Draw(Icon.Left, x + Arrow / 2, 18, 14, false, alpha: 0.9, stroke: 3);
        g.Draw(Icon.Right, x + Arrow * 1.5 + slot, 18, 14, false, alpha: Shown is null ? 0.28 : 0.9, stroke: 3);
        spots[Part.Previous] = new(x, 4, Arrow, 28);
        spots[Part.Date] = new(x + Arrow, 4, slot, 28);
        spots[Part.Next] = new(x + Arrow + slot, 4, Arrow, 28);
        g.Pill(new(15, 33, w - 30, 0.8), 0.4, Paint.Brush(Paint.White, 0.25));
    }

    private void Sections(DrawingContext g, List<TodoSection> sections, double w, double h, Rect plus)
    {
        var view = new Rect(0, Top, w, Math.Max(0, h - Top - (Writing > 0 ? Writing : Bottom)));
        var head = List.Grouped ? HeadRow : 0;
        var total = sections.Sum(s => head + s.Items.Count * ItemRow) + Gap * (sections.Count - 1);
        overflow = Math.Max(0, total - view.Height);
        if (reveal is not null)
        {
            var at = 0.0;
            foreach (var (_, items) in sections)
            {
                at += head;
                if (items.IndexOf(reveal) is >= 0 and var i) scroll = Math.Min(Math.Max(scroll, at + (i + 1) * ItemRow - view.Height), at + i * ItemRow);
                at += items.Count * ItemRow + Gap;
            }
            reveal = null;
        }
        scroll = Math.Clamp(scroll, 0, overflow);
        g.PushClip(new RectangleGeometry(view));
        var y = Top - scroll;
        foreach (var (group, items) in sections)
        {
            var tint = group?.Color ?? (List.Grouped ? Loose : TodoList.Palette[0].Color);
            if (List.Grouped)
            {
                var name = Paint.Text(group?.Name ?? "분류 없음", 11.5, FontWeights.Bold, Paint.Brush(tint));
                name.MaxTextWidth = Math.Max(20, w - 24 - 42);
                name.MaxLineCount = 1;
                name.Trimming = TextTrimming.CharacterEllipsis;
                var mid = y + HeadRow / 2;
                g.Pill(new(13, mid - 10.5, name.Width + 20, 21), 10.5, Paint.Brush(Paint.White, 0.13));
                g.DrawText(name, new(23, mid - name.Height / 2));
                y += HeadRow;
            }
            foreach (var item in items)
            {
                var mid = y + ItemRow / 2;
                var done = item.Done is not null;
                g.Mark(done, tint, 23, mid, 17);
                var box = new Rect(10, y, 27, ItemRow);
                box.Intersect(view);
                if (!box.IsEmpty && box.Height > 4) spots[item] = box;
                // Titles end before the plus button.
                var beside = Shown is null && Writing == 0 && y + ItemRow > plus.Top;
                g.Label(item.Title, 37, mid, 12, FontWeights.Medium, alpha: done ? 0.55 : 1, max: Math.Max(20, w - 37 - (beside ? 45 : 15)));
                y += ItemRow;
            }
            y += Gap;
        }
        g.Pop();
        if (overflow <= 0 || view.Height <= 0) return;
        var thumb = Math.Min(view.Height, Math.Max(16, view.Height * view.Height / total));
        g.Pill(new(w - 7, view.Y + (view.Height - thumb) * scroll / overflow, 3, thumb), 1.5, Paint.Brush(Paint.White, 0.35));
    }
}

/// <summary>Writes items in the widget: the categories in a row and a text box below them.</summary>
internal sealed class TodoComposer : StackPanel
{
    private readonly StackPanel chips = new() { Orientation = Orientation.Horizontal };
    private readonly ScrollViewer strip;
    private readonly Border box;
    private readonly TextBlock hint = new() { Text = "할 일 적기", FontSize = 12.5, FontWeight = FontWeights.Medium, Foreground = Paint.Brush(Paint.White, 0.5), IsHitTestVisible = false, VerticalAlignment = VerticalAlignment.Center, Margin = new(11, 0, 0, 0) };
    private List<TodoGroup> groups = [];

    public TextBox Input { get; } = new() { FontSize = 12.5, FontWeight = FontWeights.Medium, Background = Brushes.Transparent, Padding = new(8, 0, 8, 0), MaxLength = 300, VerticalAlignment = VerticalAlignment.Center };
    public TodoGroup? Chosen { get; private set; }
    public Action<string, TodoGroup?> Submit { get; set; } = (_, _) => { };
    public Action Stop { get; set; } = () => { };
    public bool Blank => TodoList.Clean(Input.Text).Length == 0;
    /// <summary>The room above the bottom edge of the card.</summary>
    public double Room => groups.Count > 0 ? 76 : 46;

    public TodoComposer()
    {
        VerticalAlignment = VerticalAlignment.Bottom;
        Visibility = Visibility.Collapsed;
        strip = new() { Content = chips, Height = 24, Margin = new(12, 8, 12, 0), HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false };
        strip.PreviewMouseWheel += (_, e) =>
        {
            strip.ScrollToHorizontalOffset(strip.HorizontalOffset - e.Delta / 3.0);
            e.Handled = true;
        };
        box = new() { Height = 28, CornerRadius = new(14), Background = Paint.Brush(0x131424, 0.34), Cursor = Cursors.IBeam, Child = new Grid { Children = { hint, Input } } };
        box.MouseLeftButtonDown += (_, e) => { e.Handled = true; Input.Focus(); };
        Children.Add(strip);
        Children.Add(box);
        AutomationProperties.SetName(Input, "새 할 일");
        Input.TextChanged += (_, _) => hint.Visibility = Input.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
        Input.PreviewKeyDown += InputKey;
    }

    /// <summary>The input method handles these keys first while a Korean syllable is being composed.</summary>
    private void InputKey(object sender, KeyEventArgs e)
    {
        switch (e.Key)
        {
            case Key.Enter: if (!e.IsRepeat) Finish(); break;
            case Key.Escape: Stop(); break;
            case Key.Tab: Step(Keyboard.Modifiers == ModifierKeys.Shift ? -1 : 1); break;
            default: return;
        }
        e.Handled = true;
    }

    private void Step(int by)
    {
        if (groups.Count == 0) return;
        var at = Chosen is null ? (by > 0 ? -1 : 0) : groups.IndexOf(Chosen);
        Choose(groups[(at + by + groups.Count) % groups.Count]);
    }

    /// <summary>Enters what is written. The text box stays open for the next item.</summary>
    public void Finish()
    {
        // Without the focus the input method completes the last syllable.
        Keyboard.ClearFocus();
        if (!Blank) Submit(Input.Text, Chosen);
        Input.Clear();
        Input.Focus();
    }

    public void Update(TodoList list)
    {
        groups = [.. list.Groups];
        Choose(Chosen);
    }

    /// <summary>Null writes without a category.</summary>
    public void Choose(TodoGroup? group)
    {
        Chosen = group is not null && groups.Contains(group) ? group : null;
        strip.Visibility = groups.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
        box.Margin = new(12, groups.Count > 0 ? 6 : 8, 48, 10);
        chips.Children.Clear();
        foreach (var each in groups)
        {
            var on = each == Chosen;
            var chip = new Button
            {
                Content = new TextBlock { Text = each.Name, TextTrimming = TextTrimming.CharacterEllipsis }, Focusable = false, FontSize = 11.5, FontWeight = FontWeights.Bold,
                Height = 24, MinHeight = 24, MaxWidth = 150, Padding = new(10, 0, 10, 0), Margin = new(0, 0, 6, 0),
                Foreground = Paint.Brush(on ? 0x1d2133 : each.Color), Background = on ? Paint.Brush(each.Color, 0.9) : Paint.Brush(Paint.White, 0.12),
            };
            AutomationProperties.SetName(chip, each.Name);
            AutomationProperties.SetItemStatus(chip, on ? "선택됨" : "");
            chip.Click += (_, _) => Choose(on ? null : each);
            chips.Children.Add(chip);
            if (on) Dispatcher.BeginInvoke(() => chip.BringIntoView());
        }
    }
}

/// <summary>The to-do card with the text box on top of it.</summary>
internal sealed class TodayView : Grid
{
    public TodayTile Tile { get; } = new();
    public TodoComposer Composer { get; } = new();

    public TodayView()
    {
        Children.Add(Tile);
        Children.Add(Composer);
    }

    public bool Writing
    {
        get => Composer.Visibility == Visibility.Visible;
        set
        {
            Composer.Visibility = value ? Visibility.Visible : Visibility.Collapsed;
            Update();
        }
    }

    /// <summary>The list or its categories changed.</summary>
    public void Update()
    {
        Composer.Update(Tile.List);
        Tile.Writing = Writing ? Composer.Room : 0;
        Tile.InvalidateVisual();
    }
}

/// <summary>What the to-do widget does.</summary>
internal sealed partial class Kitty
{
    private readonly TodayView board = new();
    private nint typedBefore;

    public TodayTile Today => board.Tile;
    public TodoComposer Composer => board.Composer;
    public bool Writing => board.Writing;

    private void WireToday()
    {
        Today.Clicked = () => { if (board.Writing) StopWriting(); else OpenToday(); };
        Today.Checked = item =>
        {
            item.Done = item.Done is null ? DateTime.Now : null;
            SaveToday();
            dailyWindow?.Reload();
        };
        Today.Pressed = part =>
        {
            var day = Today.Shown ?? DateTime.Today;
            switch (part)
            {
                case Part.Previous: ShowDay(day.AddDays(-1)); break;
                case Part.Next: ShowDay(day.AddDays(1)); break;
                case Part.Date:
                    StopWriting();
                    if (DaySheet.AskDay(windows[Piece.Today], day, daily.Days) is { } chosen) ShowDay(chosen);
                    break;
                default:
                    if (!board.Writing) StartWriting();
                    else if (Composer.Blank) StopWriting();
                    else Composer.Finish();
                    break;
            }
        };
        Composer.Stop = () => StopWriting();
        Composer.Submit = (text, group) =>
        {
            if (daily.Add(text, null, group) is not { } item) return;
            SaveToday();
            dailyWindow?.Reload();
            Today.Reveal(item);
        };
        // A click anywhere else puts the text box away. An unfinished text is kept.
        windows[Piece.Today].Deactivated += (_, _) => StopWriting(false);
    }

    /// <summary>Shows an earlier day, or today for any other date.</summary>
    public void ShowDay(DateTime day)
    {
        Today.Shown = day.Date < DateTime.Today ? day.Date : null;
        if (Today.Shown is not null) StopWriting();
        dailyWindow?.ShowDay(Today.Shown);
    }

    /// <summary>Starts with the category of the last item.</summary>
    private void StartWriting()
    {
        var window = windows[Piece.Today];
        typedBefore = Native.GetForegroundWindow();
        board.Writing = true;
        if (Composer.Blank || Composer.Chosen is null)
            Composer.Choose((daily.Items.Count > 0 ? daily.GroupOf(daily.Items[^1]) : null) ?? daily.Groups.FirstOrDefault());
        window.TakesKeyboard = true;
        Native.SetForegroundWindow(window.Handle);
        window.Activate();
        Composer.Input.Focus();
        Composer.Input.CaretIndex = Composer.Input.Text.Length;
    }

    private void StopWriting(bool giveBack = true)
    {
        if (!board.Writing) return;
        board.Writing = false;
        var window = windows[Piece.Today];
        window.TakesKeyboard = false;
        // The keyboard goes back to the window that had it.
        if (giveBack && typedBefore != 0 && typedBefore != window.Handle) Native.SetForegroundWindow(typedBefore);
    }
}
