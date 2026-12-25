using System;
using System.Collections.Generic;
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
    private const double Wide = 420, Tall = 520;
    private readonly TodoList list;
    /// <summary>Today's to-do list has categories. The schedule has dates.</summary>
    private readonly bool daily;
    private readonly Action changed;
    private readonly Action<TodoItem> transfer;
    private readonly Func<bool> canTransfer;
    private readonly StackPanel rows = new();
    private readonly TextBlock count = new() { FontSize = 13, Foreground = Paint.Brush(Paint.White, 0.7), VerticalAlignment = VerticalAlignment.Center, Margin = new(9, 2, 0, 0) };
    private readonly TextBox input = new() { FontSize = 14, MaxLength = 300 };
    private readonly Button due = new() { FontSize = 12, Padding = new(10, 0, 10, 0), Margin = new(6, 0, 0, 0) };
    private readonly Button where = new() { FontSize = 12, MaxWidth = 120, Padding = new(10, 0, 10, 0), Margin = new(0, 0, 6, 0), FontWeight = FontWeights.SemiBold };
    private Dates? nextDue;
    private TodoGroup? target;
    private bool showDone;
    /// <summary>An earlier day of the to-do list that is shown in place of today.</summary>
    private DateTime? shown;
    /// <summary>New items belong to today, so the list goes back to it.</summary>
    public Action Returned { get; init; } = () => { };

    public TodoWindow(TodoList list, bool daily, Action changed, Action<TodoItem> transfer, Func<bool> canTransfer)
        : base(daily ? "To do list" : "일정", null, Level.Normal, true)
    {
        (this.list, this.daily, this.transfer, this.canTransfer) = (list, daily, transfer, canTransfer);
        this.changed = changed;
        var header = new DockPanel { Margin = new(0, 0, 0, 12), Background = Brushes.Transparent };
        var close = new Button { Content = "닫기", FontSize = 12, MinHeight = 28, Padding = new(12, 0, 12, 0) };
        close.Click += (_, _) => Hide();
        DockPanel.SetDock(close, Dock.Right);
        header.Children.Add(close);
        var create = new Button { Content = "＋ 분류 추가", FontSize = 12, MinHeight = 28, Padding = new(12, 0, 12, 0), Margin = new(0, 0, 6, 0) };
        create.Click += (_, _) => NewGroup();
        DockPanel.SetDock(create, Dock.Right);
        if (daily) header.Children.Add(create);
        header.Children.Add(new TextBlock { Text = Title, FontSize = 18, FontWeight = FontWeights.Bold, Foreground = Brushes.White, VerticalAlignment = VerticalAlignment.Center });
        header.Children.Add(count);
        header.MouseLeftButtonDown += (_, _) => DragMove();

        var entry = new DockPanel { Margin = new(0, 0, 0, 10) };
        var add = new Button { Content = "추가", Margin = new(6, 0, 0, 0), Background = Paint.Brush(0x78d5ff, 0.32) };
        add.Click += (_, _) => Add();
        due.Click += (_, _) => PickDue(nextDue, d => { nextDue = d; ShowDue(); Resume(); });
        where.Click += (_, _) => Menus.Open(
            [.. Choices(target, g => Aim(g)), Menus.Line(), Menus.Item("분류 추가…", NewGroup)]);
        DockPanel.SetDock(add, Dock.Right);
        DockPanel.SetDock(due, Dock.Right);
        DockPanel.SetDock(where, Dock.Left);
        entry.Children.Add(where);
        entry.Children.Add(add);
        if (!daily) entry.Children.Add(due);
        entry.Children.Add(input);
        AutomationProperties.SetName(input, "새 " + Title);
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

    public void ShowDay(DateTime? day)
    {
        if (shown == day) return;
        shown = day;
        Reload();
    }

    public void Open(Box beside)
    {
        var area = Displays.For(beside).Work.Inset(12);
        var h = Math.Min(Tall, area.H);
        var x = beside.X - Wide - 14 >= area.X ? beside.X - Wide - 14 : beside.Right + 14;
        Place(new(Math.Clamp(x, area.X, Math.Max(area.X, area.Right - Wide)), Math.Clamp(beside.Y, area.Y, area.Bottom - h), Wide, h));
        nextDue = null;
        if (target is null && list.Grouped) target = list.Groups[0];
        ShowDue();
        Fill();
        SetVisible(true);
        Raise();
        Native.SetForegroundWindow(Handle);
        Activate();
        input.Focus();
    }

    private void ShowDue()
    {
        due.Content = nextDue?.Text(DateTime.Today) ?? "날짜";
        AutomationProperties.SetName(due, "새 일정 날짜" + (nextDue is null ? "" : " " + due.Content));
    }

    /// <summary>Return to typing after a menu or a dialog.</summary>
    private void Resume()
    {
        Native.SetForegroundWindow(Handle);
        Activate();
        input.Focus();
    }

    public void Add(string? text = null)
    {
        if (list.Add(text ?? input.Text, null, target) is not { } item) return;
        item.When = nextDue;
        input.Clear();
        nextDue = null;
        ShowDue();
        if (shown is not null) Returned();
        Commit();
    }

    private void Commit()
    {
        changed();
        Fill();
    }

    /// <summary>The widget changed the list.</summary>
    public void Reload()
    {
        if (IsVisible) Fill();
    }

    // Categories

    private IEnumerable<MenuItem> Choices(TodoGroup? current, Action<TodoGroup?> pick) =>
        [.. list.Groups.Select(g => Menus.Item(g.Name, () => pick(g), g == current)), Menus.Item("분류 없음", () => pick(null), current is null)];

    /// <summary>Choose the category of the next item and return to typing.</summary>
    private void Aim(TodoGroup? group)
    {
        target = group;
        ShowTarget();
        Resume();
    }

    private void ShowTarget()
    {
        if (target is not null && !list.Groups.Contains(target)) target = null;
        where.Visibility = list.Grouped ? Visibility.Visible : Visibility.Collapsed;
        where.Content = new TextBlock { Text = target?.Name ?? "분류 없음", TextTrimming = TextTrimming.CharacterEllipsis };
        where.Foreground = Paint.Brush(target?.Color ?? Paint.White);
        AutomationProperties.SetName(where, "추가할 분류 " + (target?.Name ?? "없음"));
    }

    public void NewGroup()
    {
        if (GroupSheet.Ask(this, null, list) is not { } made || list.AddGroup(made.Name, made.Color) is not { } group) return;
        Commit();
        Aim(group);
    }

    private void OpenGroupMenu(TodoGroup group)
    {
        var at = list.Groups.IndexOf(group);
        void Move(int step) { list.MoveGroup(group, step); Commit(); }
        Menus.Open(
            Menus.Title(group.Name),
            Menus.Item("이름과 색 바꾸기…", () =>
            {
                if (GroupSheet.Ask(this, group, list) is not { } made) return;
                (group.Name, group.Color) = made;
                Commit();
            }),
            Menus.Group("색", TodoList.Palette.Select(p => (object)Menus.Item(p.Name, () => { group.Color = p.Color; Commit(); }, group.Color == p.Color))),
            Menus.Item("위로", () => Move(-1), enabled: at > 0),
            Menus.Item("아래로", () => Move(1), enabled: at < list.Groups.Count - 1),
            Menus.Line(),
            Menus.Item("분류 삭제 (할 일은 남김)", () => { list.RemoveGroup(group); Commit(); }));
    }

    private DockPanel Heading(TodoGroup? group)
    {
        var row = new DockPanel { Margin = new(0, 8, 0, 2) };
        var line = new StackPanel { Orientation = Orientation.Horizontal };
        line.Children.Add(new TextBlock
        {
            Text = group?.Name ?? "분류 없음", FontSize = 13, FontWeight = FontWeights.Bold, Foreground = Paint.Brush(group?.Color ?? 0xd5d9e4),
            VerticalAlignment = VerticalAlignment.Center, Margin = new(12, 5, group is null ? 12 : 4, 5), MaxWidth = 250, TextTrimming = TextTrimming.CharacterEllipsis,
        });
        if (group is not null)
        {
            line.Children.Add(new IconButton(DeskKitty.Icon.Plus, $"{group.Name}에 추가", () => Aim(group), 13));
            var more = new IconButton(DeskKitty.Icon.More, $"{group.Name} 분류 설정", () => OpenGroupMenu(group), 17);
            DockPanel.SetDock(more, Dock.Right);
            row.Children.Add(more);
        }
        row.Children.Add(new Border { CornerRadius = new(14), Background = Paint.Brush(Paint.White, 0.1), HorizontalAlignment = HorizontalAlignment.Left, Child = line });
        return row;
    }

    private MenuItem[] DueItems(Dates? current, Action<Dates?> pick)
    {
        var today = DateTime.Today;
        MenuItem Choice(string name, int? days) => Menus.Item(name, () => pick(Day(days)), current == Day(days));
        Dates? Day(int? days) => days is { } n ? new(today.AddDays(n)) : null;
        return
        [
            Choice("날짜 없음", null), Choice("오늘", 0), Choice("내일", 1), Choice("모레", 2),
            Menus.Item("달력에서 고르기…", () => { if (DaySheet.Ask(this, current) is { } dates) pick(dates); },
                current is not null && (current.Count > 1 || current.First < today || current.First > today.AddDays(2))),
        ];
    }

    private void PickDue(Dates? current, Action<Dates?> pick, params object[] more) => Menus.Open([.. DueItems(current, pick), .. more]);

    private void Fill()
    {
        rows.Children.Clear();
        ShowTarget();
        var open = list.Open;
        var today = !daily ? [] : shown is { } day ? list.On(day, DateTime.Today) : list.Today(DateTime.Today);
        var done = shown is not null ? [] : daily ? list.FinishedBefore(DateTime.Today) : list.Finished;
        var left = daily ? today.Sum(s => s.Items.Count(i => i.Done is null)) : open.Count;
        count.Text = left == 0 ? "" : $"{left}개 남음";
        if (daily) count.Text = shown is { } past ? TodayTile.DayText(past) + "에 적은 일" : TodayTile.DayText(DateTime.Today) + (left == 0 ? "" : " · " + count.Text);
        if (today.Count > 0)
            foreach (var (group, items) in today)
            {
                if (list.Grouped) rows.Children.Add(Heading(group));
                foreach (var item in items) rows.Children.Add(Row(item, group?.Color ?? (list.Grouped ? 0xd5d9e4 : TodoList.Palette[0].Color)));
            }
        else if (daily || open.Count == 0)
            rows.Children.Add(new TextBlock
            {
                Text = shown is not null ? "이날 적은 일이 없습니다."
                    : daily ? "오늘 할 일을 입력하고 Enter를 누르세요.\n‘＋ 분류 추가’를 누르면 공부, 운동처럼 나눌 수 있습니다."
                    : done.Count == 0 ? "위에 일정을 입력하고 Enter를 누르세요." : "모두 완료했습니다.",
                FontSize = 13, Foreground = Paint.Brush(Paint.White, 0.7), Margin = new(4, 14, 0, 14),
            });
        for (var i = 0; !daily && i < open.Count; i++) rows.Children.Add(Row(open[i], TodoTile.Colors[i % TodoTile.Colors.Length]));
        if (done.Count == 0) return;
        var bar = new DockPanel { Margin = new(0, 10, 0, 2) };
        var clear = new Button { Content = "모두 지우기", FontSize = 11.5, MinHeight = 26, Background = Brushes.Transparent, Padding = new(8, 0, 8, 0) };
        clear.Click += (_, _) =>
        {
            list.Items.RemoveAll(done.Contains);
            Commit();
        };
        DockPanel.SetDock(clear, Dock.Right);
        var fold = new Button
        {
            Content = $"{(daily ? "지난날 완료한 일" : "완료한 일")} {done.Count}개 {(showDone ? "접기" : "보기")}", FontSize = 11.5, MinHeight = 26, Background = Brushes.Transparent,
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
            Width = 30, MinHeight = 30, Padding = new(0), Background = Brushes.Transparent, ToolTip = finished ? "완료 취소" : "완료",
            Content = daily ? new TodoMark(finished, tint) : new Ellipse { Width = 15, Height = 15, Stroke = Paint.Brush(tint), StrokeThickness = 1.8, Fill = finished ? Paint.Brush(tint) : Brushes.Transparent },
        };
        AutomationProperties.SetName(mark, $"{item.Title} {(finished ? "완료 취소" : "완료")}");
        mark.Click += (_, _) => { item.Done = finished ? null : DateTime.Now; Commit(); };
        row.Children.Add(mark);
        var remove = new IconButton(DeskKitty.Icon.Trash, "삭제", () => { list.Items.Remove(item); Commit(); }, 14);
        DockPanel.SetDock(remove, Dock.Right);
        row.Children.Add(remove);
        var late = !daily && item.When?.Late(DateTime.Today) == true;
        // Built for each opening, because an item belongs to only one menu.
        List<object> Moves()
        {
            List<object> moves = [];
            if (daily)
            {
                if (item.Created.Date != DateTime.Today) moves.Add(Menus.Item("오늘로 옮기기", () => MoveTo(DateTime.Today)));
                moves.Add(Menus.Item("날짜 옮기기…", () => { if (DaySheet.AskDay(this, item.Created.Date, list.Days) is { } chosen) MoveTo(chosen); }));
                if (finished) return moves;
                moves.Add(Menus.Line());
            }
            if (daily && list.Grouped) moves.Add(Menus.Group("분류 옮기기", Choices(list.GroupOf(item), g => { item.Group = g?.Id; Commit(); })));
            if (canTransfer()) moves.Add(Menus.Item(daily ? "‘일정’으로 옮기기" : "‘To do list’로 옮기기", () => { transfer(item); Fill(); }));
            if (moves.Count > 0 && moves[^1] is Separator) moves.RemoveAt(moves.Count - 1);
            return moves;
        }
        void MoveTo(DateTime day)
        {
            TodoList.Move(item, day, DateTime.Now);
            Commit();
        }
        var options = new Button
        {
            Content = daily ? "⋯" : item.When?.Text(DateTime.Today) ?? "날짜", FontSize = daily ? 15 : 11.5,
            MinHeight = 26, Padding = new(7, 0, 7, 0), Background = Brushes.Transparent, ToolTip = daily ? "날짜와 분류" : "날짜와 옮기기",
            Foreground = late ? Paint.Brush(0xffa7a0) : Paint.Brush(Paint.White, item.Due is null && !daily ? 0.4 : 0.8),
        };
        AutomationProperties.SetName(options, $"{item.Title} {options.ToolTip}");
        options.Click += (_, _) =>
        {
            var moves = Moves();
            if (daily) Menus.Open(moves);
            else PickDue(item.When, next => { item.When = next; Commit(); }, moves.Count == 0 ? [] : [Menus.Line(), .. moves]);
        };
        DockPanel.SetDock(options, Dock.Right);
        if (daily || !finished) row.Children.Add(options);
        if (finished)
        {
            row.Children.Add(new TextBlock { Text = item.Title, FontSize = 13.5, Foreground = Paint.Brush(Paint.White, 0.55), TextDecorations = TextDecorations.Strikethrough, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center, Margin = new(daily ? 10 : 6, 0, 0, 0) });
            return row;
        }
        var title = new TextBox { Text = item.Title, FontSize = 13.5, Background = Brushes.Transparent, Padding = new(4, 5, 4, 5), MaxLength = 300, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
        AutomationProperties.SetName(title, Title + " 제목");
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

internal sealed class TodoMark : FrameworkElement
{
    private readonly bool done;
    private readonly int tint;

    public TodoMark(bool done, int tint)
    {
        (this.done, this.tint) = (done, tint);
        Width = Height = 18;
    }

    protected override void OnRender(DrawingContext g) => g.Mark(done, tint, ActualWidth / 2, ActualHeight / 2, 18);
}
