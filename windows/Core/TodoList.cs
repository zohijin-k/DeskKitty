using System;
using System.Collections.Generic;
using System.Linq;

namespace DeskKitty.Core;

public sealed class TodoItem
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Title { get; set; } = "";
    public DateTime Created { get; set; } = DateTime.Now;
    /// <summary>A calendar day without a time.</summary>
    public DateTime? Due { get; set; }
    public DateTime? Done { get; set; }
}

public sealed class TodoList
{
    public List<TodoItem> Items { get; set; } = [];

    /// <summary>Dated items first, then the newest.</summary>
    public List<TodoItem> Open =>
        [.. Items.Where(i => i.Done is null).OrderBy(i => i.Due ?? DateTime.MaxValue).ThenByDescending(i => i.Created)];

    public List<TodoItem> Finished => [.. Items.Where(i => i.Done is not null).OrderByDescending(i => i.Done)];

    public static string Clean(string title)
    {
        var text = string.Join(' ', title.Split(['\r', '\n', '\t'], StringSplitOptions.RemoveEmptyEntries)).Trim();
        return text.Length > 300 ? text[..300] : text;
    }

    public TodoItem? Add(string title, DateTime? due = null)
    {
        var text = Clean(title);
        if (text.Length == 0) return null;
        var item = new TodoItem { Title = text, Due = due?.Date };
        Items.Add(item);
        return item;
    }

    public static string DueText(DateTime due, DateTime today)
    {
        var days = (due.Date - today.Date).Days;
        return days switch
        {
            0 => "오늘",
            1 => "내일",
            2 => "모레",
            < 0 => $"{-days}일 지남",
            _ => due.Year == today.Year ? $"{due.Month}월 {due.Day}일" : $"{due.Year}. {due.Month}. {due.Day}.",
        };
    }

    /// <summary>Preview modes: shortcut only, count only, two to five titles, fit the height.</summary>
    public static readonly string[] Modes =
        ["바로가기만", "남은 개수만", "개수와 제목 2개", "개수와 제목 3개", "개수와 제목 4개", "개수와 제목 5개", "위젯 높이에 맞춤"];

    public const int Automatic = 6;
    public const double RowHeight = 18;

    public static int Capacity(double height) => Math.Max(0, (int)((height - 40) / RowHeight));

    public static int Limit(int mode, double height) => mode switch
    {
        Automatic => Capacity(height),
        >= 2 and <= 5 => Math.Min(mode, Capacity(height)),
        _ => 0,
    };
}
