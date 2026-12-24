using System;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>A month calendar on top of the to-do window. Choosing a day closes it.</summary>
internal sealed class DaySheet : WidgetWindow
{
    private const double Wide = 340, Tall = 400;
    private const string Names = "일월화수목금토";
    private readonly DateTime? current;
    private readonly TextBlock month = new() { FontSize = 17, FontWeight = FontWeights.Bold, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
    /// <summary>The day with the keyboard focus. Its month is the one on screen.</summary>
    private DateTime cursor;

    public Button[] Days { get; }
    public Button Cancel { get; }
    public DateTime? Picked { get; private set; }
    public string Month => month.Text;

    private DaySheet(DateTime? current) : base("날짜 고르기", null, Level.Top, true)
    {
        Transient = true;
        this.current = current?.Date;
        cursor = this.current ?? DateTime.Today;

        AutomationProperties.SetLiveSetting(month, AutomationLiveSetting.Polite);
        var back = new IconButton(DeskKitty.Icon.Left, "이전 달", () => Move(cursor.AddMonths(-1))) { Width = 40, Height = 32, HorizontalAlignment = HorizontalAlignment.Left };
        var next = new IconButton(DeskKitty.Icon.Right, "다음 달", () => Move(cursor.AddMonths(1))) { Width = 40, Height = 32, HorizontalAlignment = HorizontalAlignment.Right };
        var heading = new Grid { Height = 32, Margin = new(0, 0, 0, 8), Background = Brushes.Transparent, Children = { month, back, next } };
        heading.MouseLeftButtonDown += (_, _) => DragMove();

        var week = new UniformGrid { Columns = 7, Rows = 1, Height = 24 };
        for (var i = 0; i < 7; i++)
            week.Children.Add(new TextBlock { Text = $"{Names[i]}", FontSize = 12, FontWeight = FontWeights.Medium, Foreground = Paint.Brush(Tint(i), 0.75), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center });

        var grid = new UniformGrid { Columns = 7, Rows = 6, Height = 240 };
        Days = [.. Enumerable.Range(0, TodoList.MonthDays).Select(_ => new Button { Padding = new(0), Margin = new(1), FontSize = 14 })];
        foreach (var day in Days)
        {
            day.Click += (_, _) => { Picked = (DateTime)day.Tag; Close(); };
            grid.Children.Add(day);
        }

        Cancel = GroupSheet.Large("취소");
        Cancel.Background = Paint.Brush(Paint.White, 0.12);
        Cancel.Margin = new(0, 16, 0, 0);
        Cancel.Click += (_, _) => Close();

        Content = new Backdrop { Radius = 16, Strength = 0.97, Child = new StackPanel { Margin = new(16), Children = { heading, week, grid, Cancel } } };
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

    private void Move(DateTime to)
    {
        cursor = to;
        Fill();
        Day(cursor).Focus();
    }

    private static int Tint(int weekday) => weekday switch { 0 => 0xffb6a2, 6 => 0x9bcbff, _ => Paint.White };

    private void Fill()
    {
        month.Text = $"{cursor.Year}년 {cursor.Month}월";
        var first = TodoList.MonthStart(cursor);
        for (var i = 0; i < Days.Length; i++)
        {
            var (button, date) = (Days[i], first.AddDays(i));
            bool chosen = date == current, today = date == DateTime.Today;
            button.Tag = date;
            button.Content = $"{date.Day}";
            button.IsTabStop = date == cursor; // Tab reaches the calendar once. The arrow keys move inside it.
            button.FontWeight = chosen || today ? FontWeights.Bold : FontWeights.Normal;
            button.Foreground = chosen ? Paint.Brush(0x1d2133) : Paint.Brush(Tint(i % 7), date.Month == cursor.Month ? 1 : 0.38);
            button.Background = chosen ? Paint.Brush(0x78d5ff, 0.92) : today ? Paint.Brush(Paint.White, 0.18) : Brushes.Transparent;
            AutomationProperties.SetName(button, $"{date.Year}년 {date.Month}월 {date.Day}일 {Names[i % 7]}요일" + (today ? ", 오늘" : "") + (chosen ? ", 선택됨" : ""));
        }
    }

    /// <summary>Returns the chosen day, or null when it was cancelled.</summary>
    public static DateTime? Ask(WidgetWindow over, DateTime? current)
    {
        var sheet = new DaySheet(current);
#if DESKKITTY_TESTS
        Checks.Suite.OnDay?.Invoke(sheet);
#endif
        sheet.ShowOver(over, Wide, Tall);
        return sheet.Picked;
    }
}
