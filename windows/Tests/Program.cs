using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using DeskKitty.Core;

namespace DeskKitty.Tests;

internal static class Program
{
    private static readonly JsonSerializerOptions Json = new() { IgnoreReadOnlyProperties = true };

    private static void Require(
        bool ok, [System.Runtime.CompilerServices.CallerArgumentExpression(nameof(ok))] string text = "",
        [System.Runtime.CompilerServices.CallerLineNumber] int line = 0)
    {
        if (ok) return;
        Console.Error.WriteLine($"FAIL line {line}: {text}");
        Environment.Exit(1);
    }

    private static T Copy<T>(T value) => JsonSerializer.Deserialize<T>(JsonSerializer.Serialize(value, Json), Json)!;

    private static int Main(string[] args)
    {
        if (args.Length == 1)
        {
            var live = Garden.Parse(File.ReadAllText(args[0]));
            Require(live is not null && live.Days.Values.All(d => d.Count is not null));
            Console.WriteLine($"Live graph: {live!.Days.Count} dates");
            return 0;
        }
        Bounds();
        Smart();
        Profiles();
        Defaults();
        Recovery();
        Focus();
        Graph();
        Forecast();
        Todos();
        TodoGroups();
        Journal();
        Output();
        Memory();
        return 0;
    }

    private static readonly Box[] Screens =
    [
        new(0, 0, 1280, 672), new(-1920, -180, 1920, 1032), new(1470, 0, 1080, 1840),
        new(0, 956, 2560, 1392), new(0, 0, 1024, 720), new(0, 0, 800, 500),
    ];

    private static void Bounds()
    {
        var stored = new Box(-1900, -120, 600, 320);
        Require(DisplayLayout.Region(stored, []) == -1);
        Require(DisplayLayout.Region(stored, [Screens[0]]) == 0);
        Require(DisplayLayout.Region(stored, Screens) == 1);
        Require(DisplayLayout.Region(new(1430, 700, 180, 90), Screens) == 2);
        foreach (var area in Screens)
        {
            foreach (var key in Pieces.All)
                foreach (var proposal in new[] { stored, new(1430, 200, 180, 90), new Box(6000, -3000, 4800, 3600) })
                    foreach (var horizontal in new[] { true, false })
                    {
                        var shelf = horizontal ? new Extent(606, 96) : new Extent(240, 460);
                        var r = DisplayLayout.Bounded(key, proposal, area, shelf, horizontal);
                        Require(area.Contains(r) && r.Valid);
                        if (key == Piece.Clock) Require(Math.Abs(r.H - r.W * 216 / 418) <= 1);
                    }
            var occupied = new Box(area.X + 12, area.Y + 12, 285, 148);
            var moved = DisplayLayout.Vacant(occupied, area, [occupied]);
            Require(moved is { } m && area.Contains(m) && !occupied.Intersects(m));
        }
        Console.WriteLine("PASS widget bounds on 6 screens, overlap and disconnected display");
    }

    private static void Smart()
    {
        var area = new Box(0, 0, 1920, 1032);
        var origin = new Arrangement
        {
            [Piece.Clock] = new(32, 24, 580, 300),
            [Piece.Calendar] = new(30, 340, 305, 60),
            [Piece.Weather] = new(357, 338, 141, 62),
            [Piece.Reminders] = new(31, 414, 288, 130),
        };
        var start = origin[Piece.Clock];
        var large = new Box(32, 24, 774, 400);
        var pushed = SmartLayout.Push(Piece.Clock, large, origin, area);
        Require(pushed is not null);
        foreach (var key in new[] { Piece.Calendar, Piece.Weather, Piece.Reminders })
            Require(pushed![key] == origin[key].Offset(0, 100));
        var memory = new PushHistory();
        memory.Record(Piece.Clock, origin, pushed!);
        memory = Copy(memory);
        Require(memory.Resting(Piece.Clock, pushed!).Same(origin));
        Require(SmartLayout.Push(Piece.Clock, start, memory.Resting(Piece.Clock, pushed!), area)!.Same(origin));

        // The same cascade must work upwards, because the axis differs from the macOS version.
        var above = new Arrangement { [Piece.Clock] = new(32, 700, 580, 300), [Piece.Focus] = new(40, 600, 264, 84) };
        var up = SmartLayout.Push(Piece.Clock, new(32, 640, 580, 300), above, area);
        Require(up![Piece.Focus] == new Box(40, 540, 264, 84));

        var huge = new Box(32, 24, 1753, 906);
        var limited = SmartLayout.Fit(Piece.Clock, start, huge, origin, area,
            r => DisplayLayout.Bounded(Piece.Clock, r, area, new(1, 1), false))!;
        Require(limited[Piece.Clock].H > large.H && limited[Piece.Clock].H < huge.H);
        Require(limited[Piece.Reminders].Bottom <= area.Bottom - 8);
        Box[] peer = [new(32, 340, 305, 60)];
        Require(SmartLayout.Snap(start.Offset(3, 0), peer, null, false) == start);
        // Dragging the bottom right corner to 18 units above a neighbour settles on the 16 unit gap.
        Require(SmartLayout.Snap(new(32, 24, 250, 298), peer, 1, false) == new Box(32, 24, 250, 300));
        Require(SmartLayout.Snap(new(60, 418, 200, 100), peer, 2, false).Y == 416);
        Console.WriteLine("PASS cascade in both directions, exact reversal, snapping and taskbar boundary");
    }

    private static DisplayInfo Screen(string id, double x, double y, double w, double h, bool inside = false, double scale = 1) =>
        new(id, new(x, y, w, h), new(x, y, w, h - 48), scale, inside);

    private static void Profiles()
    {
        var left = Screen("A", 0, 0, 1920, 1080);
        var right = Screen("B", 1920, -80, 1920, 1080);
        var laptop = Screen("internal", 0, 0, 1440, 900, true, 2);
        var small = Screen("B", -1280, 60, 1280, 800);
        var solo = new Arrangement { [Piece.Clock] = new(32, 24, 478, 247) };
        var both = new Arrangement { [Piece.Clock] = new(32, 54, 478, 247), [Piece.Terminal] = new(1952, 54, 371, 289) };
        var store = new ScreenProfiles();
        store.Save(solo, [laptop], new());
        store.Save(both, [left, right], new());
        store = Copy(store);
        Require(store.Resolve([laptop]).Same(solo));
        Require(store.Resolve([right, left]).Same(both));
        Require(store.Resolve([left, right, laptop]).Same(both));
        Require(store.Resolve([small, left])[Piece.Terminal] == new Box(-1248, 194, 371, 289));
        Require(store.Resolve([left]).Count == 0);
        store.Save([], [laptop], new());
        Require(store.Resolve([laptop]).Count == 0 && store.Resolve([left, right]).Same(both));

        var twins = DisplayInfo.Distinct([Screen("X", 1920, 0, 1920, 1080), Screen("X", 0, 0, 1920, 1080)]);
        Require(twins[0].Id == "X-1" && twins[1].Id == "X-0");
        // A 200% laptop panel left of a 100% monitor. Layout frames stay apart and pixels round trip.
        var hidpi = new DisplayInfo("H", new(-2880, 0, 1440, 900), new(-2880, 0, 1440, 852), 2, true);
        Require(hidpi.ToPixels(new(-2780, 50, 100, 80)) == (-2680, 100, 200, 160));
        Require(hidpi.ToLayout(-2680, 100) == new Vec(-2780, 50));
        Console.WriteLine("PASS display identity, reconnect, resolution change, reset and mixed scaling");
    }

    private static void Defaults()
    {
        // Galaxy Book3 at 150%, the 2880 x 1800 models at 200%, common laptops and monitors.
        (string, Box)[] areas =
        [
            ("1920x1080 150%", new(0, 0, 1280, 672)), ("2880x1800 200%", new(0, 0, 1440, 852)),
            ("2880x1800 175%", new(0, 0, 1645, 980)), ("1920x1080 125%", new(0, 0, 1536, 816)),
            ("1920x1080 100%", new(0, 0, 1920, 1032)), ("2560x1440 100%", new(-2560, 0, 2560, 1392)),
            ("1920x1200 150%", new(0, 0, 1280, 752)),
        ];
        var first = new HashSet<Piece>(Pieces.Kinds);
        first.Remove(Piece.Garden);
        first.Remove(Piece.Terminal);
        foreach (var (name, area) in areas)
            foreach (var corner in new[] { true, false })
                foreach (var place in Enum.GetValues<ShelfPlace>())
                    foreach (var visible in new[] { first, [.. Pieces.Kinds] })
                    {
                        var options = new LayoutOptions { Corner = corner, Shelf = place, Folders = 3, Visible = visible };
                        var all = DefaultLayout.Fill([], options, area);
                        Require(all.Count == Pieces.Kinds.Length);
                        foreach (var key in visible) Require(area.Contains(all[key]));
                        var overlaps =
                            from a in visible from b in visible where a < b && all[a].Intersects(all[b]) select $"{a}/{b}";
                        var list = string.Join(" ", overlaps);
                        // The first launch must always be clean. Everything at once may not fit a small screen.
                        if (visible == first && corner && place == ShelfPlace.BottomRight)
                        {
                            if (list.Length > 0) Console.Error.WriteLine($"{name}: {list}");
                            Require(list.Length == 0);
                            Require(visible.All(k => all[k].X >= area.X + 100));
                        }
                        else if (list.Length > 0 && area.W >= 1900) Require(false, $"{name} {corner} {place}: {list}");
                    }
        // Hiding one card leaves every other widget where it was.
        foreach (var (name, area) in areas)
            foreach (var hidden in new[] { Piece.Weather, Piece.Calendar, Piece.Reminders })
            {
                var all = DefaultLayout.Fill([], new() { Visible = first }, area);
                var rest = first.Where(k => k != hidden).ToHashSet();
                var less = DefaultLayout.Fill([], new() { Visible = rest }, area);
                foreach (var key in rest) Require(less[key] == all[key], $"{name}: hiding {hidden} moved {key} from {all[key]} to {less[key]}");
            }
        var screen = new Box(0, 0, 1920, 1032);
        var saved = new Arrangement { [Piece.Clock] = new(1200, 24, 481, 249), [Piece.Weather] = new(400, 500, 300, 200) };
        var next = DefaultLayout.Fill(saved, new(), screen);
        Require(next[Piece.Clock] == saved[Piece.Clock] && next[Piece.Weather] == saved[Piece.Weather]);
        Require(next.All(a => next.All(b => a.Key == b.Key || !a.Value.Intersects(b.Value))));
        // Additional terminals never move another widget and stay on the screen.
        foreach (var (name, area) in areas)
        {
            var one = DefaultLayout.Fill([], new(), area);
            var four = DefaultLayout.Fill([], new() { Visible = [.. Pieces.All] }, area);
            Require(one.Count == Pieces.Kinds.Length && four.Count == Pieces.All.Length && one.All(p => four[p.Key] == p.Value));
            var spots = Pieces.Terminals.Select(k => four[k]).ToList();
            Require(spots.All(area.Contains) && spots.Distinct().Count() == 4, $"{name}: {string.Join(" ", spots)}");
        }
        var corner1 = new Box(1920 - 8 - 380, 1032 - 8 - 178, 380, 178);
        Require(DefaultLayout.NextTerminal(corner1, screen, [screen], false) == corner1.Offset(-28, -28));
        var low = corner1 with { X = 300, Y = 1020 - 178 };
        Require(DefaultLayout.NextTerminal(low, screen, [screen], false) == low.Offset(28, -28));
        Require(new[] { "Terminal", "Terminal2", "Terminal3", "Terminal4" }.SequenceEqual(Pieces.Terminals.Select(k => k.ToString())));
        Require((int)Piece.Terminal == 7 && (int)Piece.Terminal2 == 10 && Piece.Terminal4.Label() == "터미널 4");
        Console.WriteLine("PASS default arrangement on 7 screens, saved widgets stay in place");
    }

    private static void Recovery()
    {
        var small = new Box(0, 0, 1280, 672);
        var visible = new HashSet<Piece>(Pieces.All);
        var wanted = DefaultLayout.Fill([], new() { Folders = 2 }, new(0, 0, 1920, 1032));
        var shown = DefaultLayout.Recover(wanted, visible, (_, _) => small, new(252, 96), true);
        Require(shown.Values.All(small.Contains) && shown.Count == wanted.Count);
        var overlap = new Arrangement { [Piece.Weather] = new(100, 100, 142, 72), [Piece.Focus] = new(120, 120, 264, 84) };
        Require(DefaultLayout.Recover(overlap, visible, (_, _) => small, new(252, 96), true).Same(overlap));
        Console.WriteLine("PASS smaller screen recovery and intentional overlaps");
    }

    private static void Focus()
    {
        var t = new DateTime(2026, 1, 1);
        DateTime At(double s) => t.AddSeconds(s);
        var s = new FocusSession();
        Require(s.Clock == "25:00" && s.Label == "Focus" && s.Action == "시작");
        s.Toggle(t);
        Require(!s.Advance(At(60.4)));
        Require(s.Clock == "24:00" && s.Action == "일시 정지");
        s.Toggle(At(61));
        s.Advance(At(900));
        Require(s.Clock == "23:59" && s.Action == "계속");
        s.Toggle(At(900));
        Require(s.Advance(At(900 + 1439)));
        Require(s.Label == "Break" && s.Running && s.Clock == "05:00" && s.Round == 1);
        s.Advance(At(900 + 1439 + 300));
        Require(s.Label == "Focus" && !s.Running && s.Round == 2 && s.Clock == "25:00");
        s.Toggle(t);
        s.Advance(At(1600));
        Require(s.Label == "Break" && s.Clock == "03:20");
        s.Restart();
        Require(s.Clock == "05:00" && !s.Running);
        s = new();
        s.Toggle(t);
        s.Advance(At(40000));
        Require(s.Label == "Focus" && s.Round == 2 && !s.Running);
        s = new();
        for (var i = 0; i < 7; i++) s.Skip(t);
        Require(s.Label == "Long Break" && s.Clock == "15:00" && s.Round == 4 && !s.Running);
        s.Skip(t);
        Require(s.Label == "Focus" && s.Round == 1);
        s.Toggle(t);
        s.Skip(At(5));
        Require(s.Label == "Break" && s.Running && s.Clock == "05:00");
        s.Skip(At(6));
        Require(s.Label == "Focus" && !s.Running);
        Console.WriteLine("PASS focus periods, pause, automatic break, wake, skip and long break");
    }

    private static void Graph()
    {
        var start = new DateTime(2024, 1, 1);
        var html = string.Concat(Enumerable.Range(0, 365).Select(i =>
            $"<td data-date=\"{Garden.Key(start.AddDays(i))}\" id=\"d{i}\" data-level=\"2\"></td>"
            + $"<tool-tip for=\"d{i}\">{(i == 0 ? "No" : "1,234")} contributions</tool-tip>"));
        var g = Garden.Parse(html);
        Require(g?.Days.Count == 365 && g.Days["2024-01-01"].Count == 0 && g.Days["2024-01-02"].Count == 1234);
        Require(Garden.Parse("Unavailable") is null);
        var reordered = html.Replace("<td data-date=\"", "<div data-level='3' data-date=\"")
            .Replace(" data-level=\"2\"></td>", "></div>")
            .Replace("1,234 contributions", "<b>1</b>&nbsp;contribution");
        var v = Garden.Parse(reordered);
        Require(v?.Days["2024-02-29"] == new GardenCell(3, 1));
        var direct = reordered.Replace("data-level='3'", "data-count=17 data-level='4'");
        Require(Garden.Parse(direct)?.Days["2024-01-01"].Count == 17);
        Require(Garden.Parse(html.Replace("tool-tip", "other"))?.Days["2024-01-02"].Count is null);
        Require(Garden.Parse(html.Replace("2024-02-29", "2024-02-30")) is null);
        Require(Garden.Parse(html + html) is null && Garden.Parse(html[..(html.Length / 2)]) is null);
        Require(Garden.Parse(new string(' ', 4_000_001)) is null);
        Require(Copy(g!).Days.Count == 365);
        Require(Garden.ValidLogin("octo-cat1") && !Garden.ValidLogin("-a") && !Garden.ValidLogin("a--b")
            && !Garden.ValidLogin("한글") && !Garden.ValidLogin("a/b") && !Garden.ValidLogin(new string('a', 40)));
        Console.WriteLine("PASS graph variants, counts, duplicate, invalid and truncated responses");
    }

    private static void Forecast()
    {
        const string ok = """{"current":{"temperature_2m":-3.4,"weather_code":71,"is_day":0},"daily":{"temperature_2m_max":[1.2],"temperature_2m_min":[-8.9]}}""";
        var c = Conditions.Parse(ok);
        Require(c == new Conditions(-3.4, 71, false, 1.2, -8.9) && c.Style.Name == "눈");
        foreach (var bad in new[] { "", "{}", "[]", ok.Replace("[1.2]", "[]"), ok.Replace("-3.4", "null"), ok.Replace("71", "\"x\"") })
            Require(Conditions.Parse(bad) is null);
        Require(City.Find("서울")!.Forecast.Contains("latitude=37.57&longitude=126.98") && City.Find("") is null);
        Console.WriteLine("PASS forecast parsing and malformed responses");
    }

    private static void Todos()
    {
        var today = new DateTime(2026, 12, 24);
        var list = new TodoList();
        Require(list.Add(" \r\n ") is null);
        var a = list.Add("장보기\r\n목록")!;
        var b = list.Add("치과 예약", today.AddDays(3).AddHours(5))!;
        var c = list.Add("보고서", today)!;
        a.Created = today.AddHours(1);
        Require(a.Title == "장보기 목록" && b.Due == today.AddDays(3));
        Require(list.Open.SequenceEqual([c, b, a]));
        c.Done = today;
        list = Copy(list);
        Require(list.Open.Count == 2 && list.Finished.Single().Title == "보고서" && list.Open[0].Due == today.AddDays(3));
        Require(TodoList.DueText(today, today) == "오늘" && TodoList.DueText(today.AddDays(-2), today) == "2일 지남");
        Require(TodoList.DueText(new(2027, 1, 3), today) == "2027. 1. 3.");
        // Several days: what lists show before, during and after them.
        var trip = new Dates(new(2027, 1, 15), new(2027, 1, 17));
        string At(int month, int day) => trip.Text(new(2027, month, day));
        Require(trip.Count == 3 && trip.Text(today) == "2027. 1. 15.~17." && At(1, 2) == "1월 15~17일");
        Require(At(1, 15) == "17일까지" && At(1, 16) == "내일까지" && At(1, 17) == "오늘까지" && At(1, 19) == "2일 지남");
        Require(!trip.Late(new(2027, 1, 17)) && trip.Late(new(2027, 1, 18)) && trip.Full() == "1월 15일 (금) ~ 1월 17일 (일)");
        var newYear = new Dates(new(2026, 12, 30), new(2027, 1, 2));
        Require(newYear.Text(today) == "12월 30일~1월 2일" && newYear.Text(new(2026, 12, 30)) == "1월 2일까지");
        Require(new Dates(new(2027, 1, 30), new(2027, 2, 2)).Text(today) == "2027. 1. 30.~2. 2.");
        Require(new Dates(today.AddHours(9), today.AddDays(-4)) == new Dates(today) && new Dates(today).Text(today) == "오늘");
        var item = list.Add("여행")!;
        item.When = trip;
        list = Copy(list);
        item = list.Items[^1];
        Require(item.When == trip && item.Due == trip.First && item.Until == trip.Last && list.Open[1] == item);
        item.When = new(today);
        Require(item.Due == today && item.Until is null);
        item.When = null;
        Require(item.When is null && item.Due is null && item.Until is null);
        // The calendar starts on a Sunday and holds every day of any month, also in leap years.
        for (var month = new DateTime(2024, 1, 1); month.Year < 2032; month = month.AddMonths(1))
        {
            var start = TodoList.MonthStart(month.AddDays(20));
            Require(start.DayOfWeek == DayOfWeek.Sunday && start <= month && start > month.AddDays(-7) && start.AddDays(TodoList.MonthDays) >= month.AddMonths(1));
        }
        Require(TodoList.MonthStart(today) == new DateTime(2026, 11, 29) && TodoList.MonthStart(new(2026, 2, 28)) == new DateTime(2026, 2, 1));
        Require(TodoList.Limit(0, 900) == 0 && TodoList.Limit(1, 900) == 0 && TodoList.Limit(3, 900) == 3);
        Require(TodoList.Limit(5, 100) == 3 && TodoList.Limit(6, 178) == 7);
        Console.WriteLine("PASS to-do order, due dates, saving and preview limits");
    }

    private static void TodoGroups()
    {
        var today = new DateTime(2026, 12, 24);
        // Lists saved before categories existed, and damaged ones.
        foreach (var json in new[] { "{\"Items\":[{\"Title\":\"장보기\"}]}", "{\"Items\":[{\"Title\":\"장보기\"}],\"Groups\":null}" })
        {
            var old = System.Text.Json.JsonSerializer.Deserialize<TodoList>(json)!;
            Require(!old.Grouped && old.Open.Single().Title == "장보기" && old.Today(today).Single().Group is null);
        }
        var list = new TodoList();
        Require(list.Today(today).Count == 0);
        var loose = list.Add("분류 없는 일")!;
        var study = list.AddGroup("  학교\n공부 ")!;
        var dive = list.AddGroup("다이빙")!;
        Require(list.GroupProblem("다이빙") is not null && list.GroupProblem("다이빙", dive) is null && list.GroupProblem(" ") is not null);
        Require(list.NextColor() == TodoList.Palette[2].Color);
        Require(study.Name == "학교 공부" && study.Color != dive.Color && list.AddGroup("다이빙") is null && list.AddGroup(" ") is null);
        Require(TodoList.GroupName(new string('가', 50)).Length == TodoList.GroupNameLength);
        var first = list.Add("과제 제출", null, study)!;
        var second = list.Add("일지 제출", null, study)!;
        var third = list.Add("발표", today, study)!;
        var sections = list.Today(today);
        Require(sections.Select(s => s.Group).SequenceEqual([study, dive, null]) && sections[1].Items.Count == 0 && sections[2].Items.Single() == loose);
        Require(sections[0].Items.SequenceEqual([first, second, third]));
        // Everything stays on the day it was written, and the next day starts empty.
        foreach (var each in list.Items) each.Created = today.AddHours(9);
        first.Done = today.AddHours(23.9);
        Require(list.Today(today)[0].Items.SequenceEqual([first, second, third]) && list.FinishedBefore(today).Count == 0);
        Require(list.Today(today.AddDays(1)).All(s => s.Items.Count == 0) && list.FinishedBefore(today.AddDays(1)).Single() == first);
        Require(list.On(today.AddDays(1), today.AddDays(1)).Count == 0 && list.On(today, today).Count == 2);
        Require(list.On(today, today.AddDays(1))[0].Items.SequenceEqual([first, second, third]) && list.Days.SequenceEqual([today]));
        // Items move to today or an earlier day, but not ahead.
        TodoList.Move(second, today.AddDays(2), today.AddDays(1.5));
        TodoList.Move(second, today.AddHours(20), today.AddDays(1.5));
        Require(second.Created == today.AddHours(9));
        TodoList.Move(second, today.AddDays(1), today.AddDays(1.5));
        TodoList.Move(first, today.AddDays(-2), today.AddDays(1.5));
        Require(list.On(today.AddDays(1), today.AddDays(1)).Single().Items.Single() == second && first.Done == today.AddHours(23.9));
        Require(list.On(today.AddDays(-2), today.AddDays(1)).Single().Items.Single() == first && list.Days.Count == 3);
        first.Created = second.Created = today.AddHours(9);
        Require(list.Open.Count == 3);
        list.MoveGroup(study, 1);
        list.MoveGroup(study, 1);
        Require(list.Groups.SequenceEqual([dive, study]));
        list = Copy(list);
        study = list.Groups[1];
        Require(study.Name == "학교 공부" && list.Today(today)[1].Items.Count == 3 && list.GroupOf(list.Items[1]) == study);
        list.RemoveGroup(study);
        Require(list.Items.Count == 4 && list.Today(today)[^1] is { Group: null, Items.Count: 4 });
        list.Items[0].Group = Guid.NewGuid();
        Require(list.Today(today)[^1].Items.Count == 4);
        for (var i = 0; i < 6; i++) list.AddGroup($"{i}");
        Require(list.Groups.Select(g => g.Color).Distinct().Count() == 7);
        Console.WriteLine("PASS to-do categories, the end of the day and older files");
    }

    private sealed class FakeFolders : IFolderAccess
    {
        public readonly Dictionary<string, (string Id, bool Hidden)> Map = [];
        public bool Refuse;
        public string? Identity(string path) => Map.TryGetValue(path, out var v) ? v.Id : null;
        public bool IsHidden(string path) => Map[path].Hidden;
        public bool SetHidden(string path, string identity, bool hidden)
        {
            if (Refuse || Identity(path) != identity) return false;
            Map[path] = (identity, hidden);
            return true;
        }
        public IEnumerable<string> Folders(string root) => Map.Keys;
    }

    private static void Journal()
    {
        var root = Path.Combine(Path.GetTempPath(), Path.GetRandomFileName());
        Directory.CreateDirectory(root);
        try
        {
            string At(string name) => Path.Combine(Path.GetFullPath(root), name);
            var file = At("journal/icons.json");
            var disk = new FakeFolders();
            disk.Map[At("work")] = ("1", false);
            disk.Map[At("private")] = ("2", true);
            new IconJournal(file, disk).Sync([At("work"), At("private"), At("missing")], root);
            Require(disk.Map[At("work")].Hidden);

            // Restart after a crash. The folder was renamed and another one took its name.
            disk.Map[At("renamed")] = disk.Map[At("work")];
            disk.Map[At("work")] = ("3", true);
            var next = new IconJournal(file, disk);
            Require(next.Saved.Count == 1);
            next.Sync([], root);
            Require(!disk.Map[At("renamed")].Hidden && disk.Map[At("work")].Hidden && disk.Map[At("private")].Hidden);
            Require(next.Saved.Count == 0);

            disk.Refuse = true;
            next.Sync([At("renamed")], root);
            Require(next.Saved.Count == 0 && !disk.Map[At("renamed")].Hidden);
            disk.Refuse = false;
            next.Sync([Path.Combine(root, "nested", "renamed")], root);
            Require(next.Saved.Count == 0);

            File.WriteAllText(file, "bad JSON");
            var broken = new IconJournal(file, disk);
            broken.Sync([At("renamed")], root);
            Require(broken.Failed && !disk.Map[At("renamed")].Hidden && File.ReadAllText(file) == "bad JSON");
        }
        finally { Directory.Delete(root, true); }
        Console.WriteLine("PASS unclean restart, rename, replacement, user-hidden folder and journal failure");
    }

    private static void Output()
    {
        const string marker = "__DK_test__";
        var source = "첫 줄\r\n\x1b[32m초록\x1b[0m 끝 __DK_almost\r\n" + marker + "C:\\작업 폴더\r\n";
        for (var size = 1; size < source.Length; size++)
        {
            var o = new ShellOutput(marker);
            var text = "";
            for (var i = 0; i < source.Length; i += size) text += o.Feed(source.Substring(i, Math.Min(size, source.Length - i)));
            text += o.Finish();
            Require(text == "첫 줄\n초록 끝 __DK_almost\n" && o.Directory == "C:\\작업 폴더");
        }
        var plain = new ShellOutput(marker);
        Require(plain.Feed("abc__DK_") + plain.Finish() == "abc__DK_" && plain.Directory is null);
        var big = new ShellOutput(marker, 100);
        var sum = big.Feed(new string('x', 90)) + big.Feed(new string('y', 90)) + big.Feed("more") + big.Feed(marker + "D:\\");
        Require(sum.Contains("생략") && !sum.Contains("more") && big.Directory == "D:\\");
        Console.WriteLine("PASS split output, escape codes, working directory and output limit");
    }

    private static void Memory()
    {
        const ulong gb = 1073741824;
        Require(new MemoryLoad(16 * gb, 8 * gb, 10 * gb, 20 * gb, false).Pressure == Pressure.Normal);
        Require(new MemoryLoad(16 * gb, gb, 10 * gb, 20 * gb, false).Pressure == Pressure.Warning);
        Require(new MemoryLoad(16 * gb, 8 * gb, 10 * gb, 20 * gb, true).Pressure == Pressure.Critical);
        Require(new MemoryLoad(0, 0, 0, 0, null).Pressure == Pressure.Unavailable);
        Require(new MemoryLoad(16 * gb, 8 * gb, 10 * gb, 20 * gb, null).Details.Contains("8.0 / 16.0 GB"));
        Console.WriteLine("PASS memory status");
    }
}
