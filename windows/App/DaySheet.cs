using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>
/// A month calendar on top of the to-do window. One click chooses a day, and a second one on a later day makes it a period.
/// For the to-do list one click on today or an earlier day is enough.
/// </summary>
internal sealed class DaySheet : WidgetWindow
{
    private const double Wide = 340, Tall = 432;
    private const string Names = "일월화수목금토";
    private readonly TextBlock month = new() { FontSize = 17, FontWeight = FontWeights.Bold, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
    private readonly TextBlock summary = new() { FontSize = 12.5, FontWeight = FontWeights.Medium, Height = 32, Padding = new(0, 8, 0, 0), HorizontalAlignment = HorizontalAlignment.Center, Foreground = Paint.Brush(Paint.White, 0.85) };
    private Dates? chosen;
    /// <summary>The first day was just chosen, so a later day ends the period.</summary>
    private bool open;
    private bool accepted;
    /// <summary>The day with the keyboard focus. Its month is the one on screen.</summary>
    private DateTime cursor;

    /// <summary>The days with items of the to-do list, which get a dot. Null chooses a period for the schedule.</summary>
    private readonly HashSet<DateTime>? written;
    private readonly IconButton next;

    public Button[] Days { get; }
    public Button Cancel { get; }
    public Button Accept { get; }
    public string Month => month.Text;
    public string Summary => summary.Text;

    private DaySheet(Dates? current, HashSet<DateTime>? written = null) : base("날짜 고르기", null, Level.Top, true)
    {
        Transient = true;
        this.written = written;
        chosen = current;
        cursor = current?.First ?? DateTime.Today;

        AutomationProperties.SetLiveSetting(month, AutomationLiveSetting.Polite);
        var back = new IconButton(DeskKitty.Icon.Left, "이전 달", () => Move(cursor.AddMonths(-1))) { Width = 40, Height = 32, HorizontalAlignment = HorizontalAlignment.Left };
        next = new(DeskKitty.Icon.Right, "다음 달", () => Move(cursor.AddMonths(1))) { Width = 40, Height = 32, HorizontalAlignment = HorizontalAlignment.Right };
        var heading = new Grid { Height = 32, Margin = new(0, 0, 0, 8), Background = Brushes.Transparent, Children = { month, back, next } };
        heading.MouseLeftButtonDown += (_, _) => DragMove();

        var week = new UniformGrid { Columns = 7, Rows = 1, Height = 24 };
        for (var i = 0; i < 7; i++)
            week.Children.Add(new TextBlock { Text = $"{Names[i]}", FontSize = 12, FontWeight = FontWeights.Medium, Foreground = Paint.Brush(Tint(i), 0.75), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center });

        var grid = new UniformGrid { Columns = 7, Rows = 6, Height = 240 };
        Days = [.. Enumerable.Range(0, TodoList.MonthDays).Select(_ => new Button { Padding = new(0), Margin = new(1), FontSize = 14 })];
        foreach (var day in Days)
        {
            day.Click += (_, _) => Choose((DateTime)day.Tag);
            grid.Children.Add(day);
        }

        Cancel = GroupSheet.Large("취소");
        Cancel.Background = Paint.Brush(Paint.White, 0.12);
        Cancel.Click += (_, _) => Close();
        Accept = GroupSheet.Large(written is null ? "완료" : "오늘");
        Accept.Background = Paint.Brush(0x78d5ff, 0.92);
        Accept.Foreground = Paint.Brush(0x1d2133);
        Accept.Click += (_, _) =>
        {
            if (written is not null) chosen = new(DateTime.Today);
            Confirm();
        };
        if (written is not null) summary.Visibility = Visibility.Collapsed;
        var row = new Grid { Margin = new(0, 16, 0, 0), ColumnDefinitions = { new(), new() { Width = new(8) }, new() }, Children = { Cancel, Accept } };
        Grid.SetColumn(Accept, 2);
        AutomationProperties.SetLiveSetting(summary, AutomationLiveSetting.Polite);

        Content = new Backdrop { Radius = 16, Strength = 0.97, Child = new StackPanel { Margin = new(16), Children = { heading, week, grid, summary, row } } };
        Fill();
        PreviewKeyDown += (_, e) =>
        {
            var inside = Days.Contains(e.OriginalSource);
            switch (e.Key)
            {
                case Key.Escape: Close(); break;
                case Key.PageUp: Move(cursor.AddMonths(-1)); break;
                case Key.PageDown: Move(cursor.AddMonths(1)); break;
                case Key.Left when inside: Move(cursor.AddDays(-1)); break;
                case Key.Right when inside: Move(cursor.AddDays(1)); break;
                case Key.Up when inside: Move(cursor.AddDays(-7)); break;
                case Key.Down when inside: Move(cursor.AddDays(7)); break;
                default: return;
            }
            e.Handled = true;
        };
        Loaded += (_, _) =>
        {
            Place(Frame);
            Native.SetForegroundWindow(Handle);
            Activate();
            Move(cursor);
        };
    }

    public Button Day(DateTime date) => Days.First(b => (DateTime)b.Tag == date);

    private void Choose(DateTime day)
    {
        if (written is not null)
        {
            chosen = new(day);
            Confirm();
            return;
        }
        // The same day again finishes, so a double click or Enter twice is enough for one day.
        if (open && day == chosen!.First) { Confirm(); return; }
        open = !open || day < chosen!.First;
        chosen = open ? new(day) : new(chosen!.First, day);
        Move(day);
        if (!open) Accept.Focus(); // Enter finishes the period.
    }

    private void Confirm()
    {
        if (chosen is null) return;
        accepted = true;
        Close();
    }

    private void Move(DateTime to)
    {
        cursor = written is not null && to > DateTime.Today ? DateTime.Today : to;
        Fill();
        Day(cursor).Focus();
    }

    private static int Tint(int weekday) => weekday switch { 0 => 0xffb6a2, 6 => 0x9bcbff, _ => Paint.White };

    private void Fill()
    {
        month.Text = $"{cursor.Year}년 {cursor.Month}월";
        Accept.IsEnabled = chosen is not null;
        next.IsEnabled = written is null || new DateTime(cursor.Year, cursor.Month, 1).AddMonths(1) <= DateTime.Today;
        summary.Text = chosen is null ? "날을 누르세요. 기간이면 첫날부터 누르세요."
            : open ? $"{chosen.Full()} · 기간이면 마지막 날도 누르세요"
            : chosen.Full() + (chosen.Count > 1 ? $" · {chosen.Count}일간" : "");
        var first = TodoList.MonthStart(cursor);
        for (var i = 0; i < Days.Length; i++)
        {
            var (button, date) = (Days[i], first.AddDays(i));
            bool within = chosen?.Contains(date) == true, end = within && (date == chosen!.First || date == chosen.Last), today = date == DateTime.Today;
            button.Tag = date;
            var dot = written?.Contains(date) == true;
            button.Content = dot ? Dotted($"{date.Day}") : $"{date.Day}";
            button.IsEnabled = written is null || date <= DateTime.Today;
            button.IsTabStop = date == cursor; // Tab reaches the calendar once. The arrow keys move inside it.
            button.FontWeight = end || today ? FontWeights.Bold : FontWeights.Normal;
            button.Foreground = end ? Paint.Brush(0x1d2133) : Paint.Brush(Tint(i % 7), date.Month == cursor.Month ? 1 : 0.38);
            button.Background = within ? Paint.Brush(0x78d5ff, end ? 0.92 : 0.3) : today ? Paint.Brush(Paint.White, 0.18) : Brushes.Transparent;
            AutomationProperties.SetName(button, $"{date.Year}년 {date.Month}월 {date.Day}일 {Names[i % 7]}요일" + (today ? ", 오늘" : "") + (within ? ", 선택됨" : "") + (dot ? ", 적은 일 있음" : ""));
        }
    }

    private static Grid Dotted(string number) => new()
    {
        Children =
        {
            new TextBlock { Text = number, HorizontalAlignment = HorizontalAlignment.Center },
            new Ellipse { Width = 4, Height = 4, Fill = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new(0, 0, 0, -5) },
        },
    };

    /// <summary>Returns today or an earlier day, or null when it was cancelled.</summary>
    public static DateTime? AskDay(WidgetWindow over, DateTime current, HashSet<DateTime> written) =>
        Show(new(new(current), written), over, Tall - 32)?.First;

    /// <summary>Returns the chosen days, or null when it was cancelled.</summary>
    public static Dates? Ask(WidgetWindow over, Dates? current) => Show(new(current), over, Tall);

    private static Dates? Show(DaySheet sheet, WidgetWindow over, double tall)
    {
#if DESKKITTY_TESTS
        Checks.Suite.OnDay?.Invoke(sheet);
#endif
        sheet.ShowOver(over, Wide, tall);
        return sheet.accepted ? sheet.chosen : null;
    }
}
