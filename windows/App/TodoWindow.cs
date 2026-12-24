using System;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>Edits the local to-do list. Every change is saved immediately on this PC.</summary>
internal sealed class TodoWindow : WidgetWindow
{
    private const double Wide = 380, Tall = 480;
    private readonly TodoList list;
    private readonly Action changed;
    private readonly StackPanel rows = new();
    private readonly TextBlock count = new() { FontSize = 13, Foreground = Paint.Brush(Paint.White, 0.7), VerticalAlignment = VerticalAlignment.Center, Margin = new(9, 2, 0, 0) };
    private readonly TextBox input = new() { FontSize = 14, MaxLength = 300 };
    private readonly Button due = new() { FontSize = 12, Padding = new(10, 0, 10, 0), Margin = new(6, 0, 0, 0) };
    private DateTime? nextDue;
    private bool showDone;

    public TodoWindow(TodoList list, Action changed) : base("할 일", null, Level.Normal, true)
    {
        this.list = list;
        this.changed = changed;
        var header = new DockPanel { Margin = new(0, 0, 0, 12), Background = Brushes.Transparent };
        var close = new Button { Content = "닫기", FontSize = 12, MinHeight = 28, Padding = new(12, 0, 12, 0) };
        close.Click += (_, _) => Hide();
        DockPanel.SetDock(close, Dock.Right);
        header.Children.Add(close);
        header.Children.Add(new TextBlock { Text = "할 일", FontSize = 18, FontWeight = FontWeights.Bold, Foreground = Brushes.White, VerticalAlignment = VerticalAlignment.Center });
        header.Children.Add(count);
        header.MouseLeftButtonDown += (_, _) => DragMove();

        var entry = new DockPanel { Margin = new(0, 0, 0, 10) };
        var add = new Button { Content = "추가", Margin = new(6, 0, 0, 0), Background = Paint.Brush(0x78d5ff, 0.32) };
        add.Click += (_, _) => Add();
        due.Click += (_, _) => PickDue(nextDue, d => { nextDue = d; ShowDue(); input.Focus(); });
        DockPanel.SetDock(add, Dock.Right);
        DockPanel.SetDock(due, Dock.Right);
        entry.Children.Add(add);
        entry.Children.Add(due);
        entry.Children.Add(input);
        AutomationProperties.SetName(input, "새 할 일");
        input.KeyDown += (_, e) => { if (e.Key == Key.Enter && !e.IsRepeat) { e.Handled = true; Add(); } };

        var panel = new DockPanel { Margin = new(18, 16, 14, 14) };
        DockPanel.SetDock(header, Dock.Top);
        DockPanel.SetDock(entry, Dock.Top);
        panel.Children.Add(header);
        panel.Children.Add(entry);
        panel.Children.Add(new ScrollViewer { Content = rows, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false });
        Content = new Backdrop { Radius = 18, Strength = 0.96, Child = panel };
        PreviewKeyDown += (_, e) => { if (e.Key == Key.Escape && e.OriginalSource == input) { e.Handled = true; Hide(); } };
        ShowDue();
        Fill();
    }

    public void Open(Box beside)
    {
        var area = Displays.For(beside).Work.Inset(12);
        var h = Math.Min(Tall, area.H);
        var x = beside.X - Wide - 14 >= area.X ? beside.X - Wide - 14 : beside.Right + 14;
        Place(new(Math.Clamp(x, area.X, Math.Max(area.X, area.Right - Wide)), Math.Clamp(beside.Y, area.Y, area.Bottom - h), Wide, h));
        nextDue = null;
        ShowDue();
        Fill();
        SetVisible(true);
        Raise();
        Native.SetForegroundWindow(Handle);
        Activate();
        input.Focus();
    }

    private void ShowDue() => due.Content = nextDue is { } d ? TodoList.DueText(d, DateTime.Today) : "날짜";

    public void Add(string? text = null)
    {
        if (list.Add(text ?? input.Text, nextDue) is null) return;
        input.Clear();
        nextDue = null;
        ShowDue();
        Commit();
    }

    private void Commit()
    {
        changed();
        Fill();
    }

    private static void PickDue(DateTime? current, Action<DateTime?> pick)
    {
        var today = DateTime.Today;
        MenuItem Choice(string name, DateTime? d) => Menus.Item(name, () => pick(d), current == d);
        var days = Enumerable.Range(3, 12).Select(i => today.AddDays(i));
        Menus.Open(
            Choice("날짜 없음", null), Choice("오늘", today), Choice("내일", today.AddDays(1)), Choice("모레", today.AddDays(2)), Menus.Line(),
            Menus.Group("다른 날", days.Select(d => (object)Choice($"{d.Month}월 {d.Day}일 {"일월화수목금토"[(int)d.DayOfWeek]}요일", d))),
            Choice("4주 뒤", today.AddDays(28)));
    }

    private void Fill()
    {
        rows.Children.Clear();
        var open = list.Open;
        var done = list.Finished;
        count.Text = open.Count == 0 ? "" : $"{open.Count}개 남음";
        if (open.Count == 0)
            rows.Children.Add(new TextBlock
            {
                Text = done.Count == 0 ? "위에 할 일을 입력하고 Enter를 누르세요." : "모두 완료했습니다.",
                FontSize = 13, Foreground = Paint.Brush(Paint.White, 0.7), Margin = new(4, 14, 0, 14),
            });
        for (var i = 0; i < open.Count; i++) rows.Children.Add(Row(open[i], TodoTile.Colors[i % TodoTile.Colors.Length]));
        if (done.Count == 0) return;
        var bar = new DockPanel { Margin = new(0, 10, 0, 2) };
        var clear = new Button { Content = "모두 지우기", FontSize = 11.5, MinHeight = 26, Background = Brushes.Transparent, Padding = new(8, 0, 8, 0) };
        clear.Click += (_, _) =>
        {
            list.Items.RemoveAll(i => i.Done is not null);
            Commit();
        };
        DockPanel.SetDock(clear, Dock.Right);
        var fold = new Button
        {
            Content = $"완료한 일 {done.Count}개 {(showDone ? "접기" : "보기")}", FontSize = 11.5, MinHeight = 26, Background = Brushes.Transparent,
            Padding = new(4, 0, 8, 0), HorizontalAlignment = HorizontalAlignment.Left,
        };
        fold.Click += (_, _) => { showDone = !showDone; Fill(); };
        if (showDone) bar.Children.Add(clear);
        bar.Children.Add(fold);
        rows.Children.Add(bar);
        if (showDone) foreach (var item in done.Take(100)) rows.Children.Add(Row(item, 0xbabec7));
    }

    private DockPanel Row(TodoItem item, int tint)
    {
        var finished = item.Done is not null;
        var row = new DockPanel { Margin = new(0, 1, 0, 1), MinHeight = 32 };
        var mark = new Button
        {
            Width = 30, MinHeight = 30, Padding = new(0), Background = Brushes.Transparent, ToolTip = finished ? "다시 할 일로" : "완료",
            Content = new Ellipse { Width = 15, Height = 15, Stroke = Paint.Brush(tint), StrokeThickness = 1.8, Fill = finished ? Paint.Brush(tint) : Brushes.Transparent },
        };
        AutomationProperties.SetName(mark, $"{item.Title} {(finished ? "다시 할 일로" : "완료")}");
        mark.Click += (_, _) => { item.Done = finished ? null : DateTime.Now; Commit(); };
        row.Children.Add(mark);
        var remove = new IconButton(DeskKitty.Icon.Trash, "삭제", () => { list.Items.Remove(item); Commit(); }, 14);
        DockPanel.SetDock(remove, Dock.Right);
        row.Children.Add(remove);
        if (finished)
        {
            row.Children.Add(new TextBlock { Text = item.Title, FontSize = 13.5, Foreground = Paint.Brush(Paint.White, 0.55), TextDecorations = TextDecorations.Strikethrough, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center, Margin = new(6, 0, 0, 0) });
            return row;
        }
        var late = item.Due < DateTime.Today;
        var date = new Button
        {
            Content = item.Due is { } d ? TodoList.DueText(d, DateTime.Today) : "날짜", FontSize = 11.5, MinHeight = 26, Padding = new(7, 0, 7, 0), Background = Brushes.Transparent,
            Foreground = late ? Paint.Brush(0xffa7a0) : Paint.Brush(Paint.White, item.Due is null ? 0.4 : 0.8),
        };
        date.Click += (_, _) => PickDue(item.Due, next => { item.Due = next; Commit(); });
        DockPanel.SetDock(date, Dock.Right);
        row.Children.Add(date);
        var title = new TextBox { Text = item.Title, FontSize = 13.5, Background = Brushes.Transparent, Padding = new(4, 5, 4, 5), MaxLength = 300, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
        AutomationProperties.SetName(title, "할 일 제목");
        title.LostKeyboardFocus += (_, _) =>
        {
            var text = TodoList.Clean(title.Text);
            if (text.Length == 0) title.Text = item.Title;
            else if (text != item.Title) { item.Title = text; changed(); }
        };
        title.PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape) title.Text = item.Title;
            else if (e.Key != Key.Enter) return;
            e.Handled = true;
            input.Focus();
        };
        row.Children.Add(title);
        return row;
    }
}
