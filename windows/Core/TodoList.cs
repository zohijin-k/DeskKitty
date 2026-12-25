using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Serialization;

namespace DeskKitty.Core;

public sealed class TodoItem
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Title { get; set; } = "";
    public DateTime Created { get; set; } = DateTime.Now;
    /// <summary>A calendar day without a time.</summary>
    public DateTime? Due { get; set; }
    /// <summary>The last day when it takes several days.</summary>
    public DateTime? Until { get; set; }

    [JsonIgnore]
    public Dates? When
    {
        get => Due is { } first ? new(first, Until ?? first) : null;
        set => (Due, Until) = (value?.First, value is { Count: > 1 } ? value.Last : null);
    }

    public DateTime? Done { get; set; }
    /// <summary>The category. Null, or the ID of a deleted category, means none.</summary>
    public Guid? Group { get; set; }
}

/// <summary>One day, or several days in a row.</summary>
public sealed record Dates
{
    public DateTime First { get; }
    public DateTime Last { get; }

    public Dates(DateTime first, DateTime? last = null)
    {
        First = first.Date;
        Last = last?.Date is { } end && end > First ? end : First;
    }

    public int Count => (Last - First).Days + 1;
    public bool Contains(DateTime day) => day.Date >= First && day.Date <= Last;
    public bool Late(DateTime today) => Last < today.Date;

    /// <summary>Short text for lists. Several days show what is left of them once they have started.</summary>
    public string Text(DateTime today)
    {
        if (Count == 1 || Late(today)) return TodoList.DueText(Last, today);
        if (Contains(today))
            return (Last - today.Date).Days switch
            {
                0 => "오늘까지",
                1 => "내일까지",
                _ => Last.Month == today.Month && Last.Year == today.Year ? $"{Last.Day}일까지" : $"{Last.Month}월 {Last.Day}일까지",
            };
        var month = First.Month == Last.Month && First.Year == Last.Year;
        if (First.Year == today.Year)
            return $"{First.Month}월 {First.Day}" + (month ? $"~{Last.Day}일" : $"일~{Last.Month}월 {Last.Day}일");
        return $"{First.Year}. {First.Month}. {First.Day}.~" + (month ? "" : First.Year == Last.Year ? $"{Last.Month}. " : $"{Last.Year}. {Last.Month}. ") + $"{Last.Day}.";
    }

    /// <summary>Text with the days of the week, such as "1월 15일 (금) ~ 1월 17일 (일)".</summary>
    public string Full()
    {
        static string Day(DateTime d) => $"{d.Month}월 {d.Day}일 ({"일월화수목금토"[(int)d.DayOfWeek]})";
        return Count == 1 ? Day(First) : $"{Day(First)} ~ {Day(Last)}";
    }
}

public sealed class TodoGroup
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Name { get; set; } = "";
    public int Color { get; set; } = TodoList.Palette[0].Color;
}

/// <summary>One category and what it shows today. Items without a category have no group.</summary>
public sealed record TodoSection(TodoGroup? Group, List<TodoItem> Items);

public sealed class TodoList
{
    public static readonly (string Name, int Color)[] Palette =
        [("분홍", 0xffb3c7), ("초록", 0xb5dba0), ("파랑", 0x9bcbff), ("보라", 0xc9b3ff), ("노랑", 0xffdf92), ("주황", 0xffbf9b), ("민트", 0xa9ecdd)];

    public const int GroupNameLength = 20;

    private List<TodoGroup> groups = [];
    public List<TodoItem> Items { get; set; } = [];

    /// <summary>Categories of today's list. The general to-do list has none.</summary>
    public List<TodoGroup> Groups { get => groups; set => groups = value ?? []; }

    public bool Grouped => groups.Count > 0;
    public TodoGroup? GroupOf(TodoItem item) => groups.Find(g => g.Id == item.Group);

    /// <summary>Dated items first, then the newest.</summary>
    public List<TodoItem> Open =>
        [.. Items.Where(i => i.Done is null).OrderBy(i => i.Due ?? DateTime.MaxValue).ThenByDescending(i => i.Created)];

    public List<TodoItem> Finished => [.. Items.Where(i => i.Done is not null).OrderByDescending(i => i.Done)];

    /// <summary>What was written today by category, in the order of adding. Every category is included.</summary>
    public List<TodoSection> Today(DateTime today) => Sections(i => i.Created >= today.Date);

    /// <summary>Today's list, or for an earlier day what was written on that day. Only categories with items.</summary>
    public List<TodoSection> On(DateTime day, DateTime today) =>
        [.. (day.Date >= today.Date ? Today(today) : Sections(i => i.Created.Date == day.Date)).Where(s => s.Items.Count > 0)];

    private List<TodoSection> Sections(Func<TodoItem, bool> shown)
    {
        List<TodoItem> In(TodoGroup? group) => [.. Items.Where(i => GroupOf(i) == group && shown(i))];
        List<TodoSection> sections = [.. groups.Select(g => new TodoSection(g, In(g)))];
        var loose = In(null);
        if (loose.Count > 0) sections.Add(new(null, loose));
        return sections;
    }

    /// <summary>The days on which something was written.</summary>
    public HashSet<DateTime> Days => [.. Items.Select(i => i.Created.Date)];

    /// <summary>Puts an item on today or an earlier day. The day it was finished does not change.</summary>
    public static void Move(TodoItem item, DateTime day, DateTime now)
    {
        if (day.Date > now.Date || item.Created.Date == day.Date) return;
        item.Created = day.Date == now.Date ? now : day.Date;
    }

    public List<TodoItem> FinishedBefore(DateTime today) => [.. Finished.Where(i => i.Done < today.Date)];

    /// <summary>The first of the least used colors.</summary>
    public int NextColor() => Palette.Select(p => p.Color).OrderBy(c => groups.Count(g => g.Color == c)).First();

    /// <summary>Null when the name can be used. Pass the category that is being renamed.</summary>
    public string? GroupProblem(string name, TodoGroup? self = null)
    {
        var text = GroupName(name);
        if (text.Length == 0) return "분류 이름을 입력해 주세요.";
        return groups.Exists(g => g != self && g.Name == text) ? "같은 이름의 분류가 있습니다." : null;
    }

    /// <summary>Returns null for an empty name or one that is already used.</summary>
    public TodoGroup? AddGroup(string name, int? color = null)
    {
        if (GroupProblem(name) is not null) return null;
        var group = new TodoGroup { Name = GroupName(name), Color = color ?? NextColor() };
        groups.Add(group);
        return group;
    }

    public static string GroupName(string name)
    {
        var text = Clean(name);
        return text.Length > GroupNameLength ? text[..GroupNameLength].TrimEnd() : text;
    }

    /// <summary>The items stay in the list without a category.</summary>
    public void RemoveGroup(TodoGroup group)
    {
        foreach (var item in Items) if (item.Group == group.Id) item.Group = null;
        groups.Remove(group);
    }

    public void MoveGroup(TodoGroup group, int step)
    {
        var from = groups.IndexOf(group);
        var to = Math.Clamp(from + step, 0, groups.Count - 1);
        if (from < 0 || from == to) return;
        groups.RemoveAt(from);
        groups.Insert(to, group);
    }

    public static string Clean(string title)
    {
        var text = string.Join(' ', title.Split(['\r', '\n', '\t'], StringSplitOptions.RemoveEmptyEntries)).Trim();
        return text.Length > 300 ? text[..300] : text;
    }

    public TodoItem? Add(string title, DateTime? due = null, TodoGroup? group = null)
    {
        var text = Clean(title);
        if (text.Length == 0) return null;
        var item = new TodoItem { Title = text, Due = due?.Date, Group = group?.Id };
        Items.Add(item);
        return item;
    }

    /// <summary>A month on a calendar with six weeks, so that its height never changes.</summary>
    public const int MonthDays = 42;

    /// <summary>The Sunday that starts the first week of the month.</summary>
    public static DateTime MonthStart(DateTime day)
    {
        var first = new DateTime(day.Year, day.Month, 1);
        return first.AddDays(-(int)first.DayOfWeek);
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
