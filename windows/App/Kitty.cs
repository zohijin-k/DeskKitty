using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;
using DeskKitty.Core;
using Microsoft.Win32;

namespace DeskKitty;

/// <summary>Owns the widgets. One timer refreshes them and the side Dock watches the screen edge.</summary>
internal sealed partial class Kitty
{
#if DESKKITTY_TESTS
    public static bool Testing => true;
#else
    public static bool Testing => false;
#endif

    private readonly Dictionary<Piece, WidgetWindow> windows = [];
    private readonly Dictionary<Piece, TerminalView> terminals = [];
    private readonly DispatcherTimer tick = new() { Interval = TimeSpan.FromSeconds(1) };
    private readonly DispatcherTimer settle = new() { Interval = TimeSpan.FromMilliseconds(400) };
    private readonly SystemLoad load = new();
    private readonly TodoList todos = Store.Load<TodoList>("todo.json");
    private readonly TodoList daily = Store.Load<TodoList>("today.json");
    private readonly IconJournal journal = new(Store.At("icons.json"), FolderAccess.Shared);
    private readonly LayoutEditor editor;
    private TodoWindow? todoWindow, dailyWindow;
    private Tray? tray;
    private DateTime scanDue;
    private bool stopped;

    public ClockView Clock { get; } = new();
    public WeatherTile Weather { get; } = new();
    public CalendarTile Calendar { get; } = new();
    public TodoTile Todo { get; } = new();
    public TodoTile Today { get; } = new(true);
    public GardenTile Garden { get; } = new();
    public MonitorTile Monitor { get; } = new();
    public FocusView Focus { get; } = new();
    public ShelfView Shelf { get; } = new();
    /// <summary>The first terminal always exists. The others exist while they are open.</summary>
    public TerminalView Terminal => terminals[Piece.Terminal];
    public IReadOnlyDictionary<Piece, TerminalView> Terminals => terminals;
    public SideDock Dock { get; private set; }
    public Online Online { get; } = new();
    public LayoutEditor Editor => editor;
    public TodoList Todos => todos;
    public TodoList Daily => daily;
    public IconJournal Journal => journal;

    private static Settings S => Settings.Now;

    public Kitty()
    {
        foreach (var (key, view) in new (Piece, UIElement)[]
        {
            (Piece.Clock, Clock), (Piece.Weather, Weather), (Piece.Calendar, Calendar), (Piece.Reminders, Todo),
            (Piece.Shelf, Shelf), (Piece.Garden, Garden), (Piece.Monitor, Monitor), (Piece.Focus, Focus),
            (Piece.Today, Today),
        }) windows[key] = new(key.Label(), view);
        CreateTerminal(Piece.Terminal);
        editor = new(this);
        Dock = new();

        foreach (var tile in new Tile[] { Clock, Weather, Calendar, Todo, Today, Garden, Monitor, Focus }) tile.Menu = OpenMenu;
        Weather.Clicked = OpenWeather;
        Calendar.Clicked = OpenCalendar;
        Todo.Clicked = OpenTodos;
        Today.Clicked = () => OpenToday();
        Today.Adding = g => OpenToday(g);
        Today.Checked = item =>
        {
            item.Done = item.Done is null ? DateTime.Now : null;
            SaveToday();
            dailyWindow?.Reload();
        };
        Garden.Clicked = () => Shell.Open("https://github.com/" + S.GitHubUser);
        Monitor.Clicked = () => Shell.Open(Path.Combine(Environment.SystemDirectory, "taskmgr.exe"));
        Focus.Finished = resting => { if (S.Focus && S.FocusSound) Chime.Play(resting); };
        WireFolders();
        Online.Changed += ShowOnline;
        tick.Tick += (_, _) => Refresh();
        settle.Tick += (_, _) =>
        {
            settle.Stop();
            CheckDisplays();
        };
    }

    public WidgetWindow Window(Piece key) => windows[key];
    public Extent ShelfSize => DefaultLayout.ShelfSize(S.ShelfPlace, Shelf.Entries.Count);
    public Arrangement Frames => new(windows.Select(p => new KeyValuePair<Piece, Box>(p.Key, terminals.TryGetValue(p.Key, out var t) ? t.Compact : p.Value.Frame)));

    public LayoutOptions Options => new()
    {
        Corner = S.Corner, ClockPercent = S.ClockPercent, Weather = S.Card(0), Calendar = S.Card(1), Reminders = S.Card(2),
        Shelf = S.ShelfPlace, Folders = Shelf.Entries.Count, Visible = [.. Pieces.All.Where(S.Shows)],
    };

    public void Start()
    {
        tray = new(OpenMenu);
        Desk.Start();
        load.Sample();
        journal.Sync([], Shell.Desktop); // Undo hiding left by an unclean exit before applying settings.
        Apply();
        tick.Start();
        SystemEvents.DisplaySettingsChanged += DisplaysMoved;
        SystemEvents.UserPreferenceChanged += PreferenceChanged;
        SystemEvents.PowerModeChanged += PowerChanged;
        AutoStart.Repair();
        if (S.Welcomed) return;
        S.Welcomed = true;
        Settings.Save();
        tray.Welcome();
    }

    public void Stop()
    {
        if (stopped) return;
        stopped = true;
        tick.Stop();
        foreach (var terminal in terminals.Values) terminal.Stop();
        journal.Sync([], Shell.Desktop);
        SystemEvents.DisplaySettingsChanged -= DisplaysMoved;
        SystemEvents.UserPreferenceChanged -= PreferenceChanged;
        SystemEvents.PowerModeChanged -= PowerChanged;
        Desk.Stop();
        tray?.Dispose();
    }

    // SystemEvents may arrive on another thread.
    private void DisplaysMoved(object? sender, EventArgs e) => Later(settle.Start);
    private void PowerChanged(object? sender, PowerModeChangedEventArgs e) => Later(settle.Start);
    private void PreferenceChanged(object? sender, UserPreferenceChangedEventArgs e) => Later(() =>
    {
        tray?.Recolor();
        settle.Start();
    });

    private static void Later(Action action) => Application.Current?.Dispatcher.BeginInvoke(action);

    public void CheckDisplays()
    {
        if (!Displays.Refresh()) return;
        Dock.Hide();
        if (editor.Active) editor.End(false);
        editor.SelectDisplays();
        Apply();
    }

    private void Refresh()
    {
        CheckDisplays();
        var now = DateTime.Now;
        Clock.Show(now, true);
        if (Calendar.Day != now.Date)
        {
            Calendar.Day = now.Date;
            Garden.Today = now.Date;
            foreach (var tile in new Tile[] { Calendar, Garden, Todo, Today }) tile.InvalidateVisual();
            todoWindow?.Reload();
            dailyWindow?.Reload();
        }
        ShowLoad();
        if (now >= scanDue && !editor.Active)
        {
            scanDue = now.AddSeconds(8);
            RefreshFolders(false);
        }
        Online.Refresh();
        Desk.Sync();
    }

    private void ShowLoad()
    {
        if (!S.Monitor) return;
        load.Sample();
        Monitor.Load = load;
        Monitor.ToolTip = load.Memory is { } m ? m.Details + "\n\n클릭하면 작업 관리자를 엽니다." : null;
        Monitor.InvalidateVisual();
    }

    private void ShowOnline()
    {
        Weather.Weather = Online.Weather;
        Weather.ToolTip = Online.Weather is null ? null : Online.WeatherTip;
        Weather.InvalidateVisual();
        Garden.Garden = Online.Garden;
        Garden.Stale = Online.GardenStale;
        Garden.Account = S.GitHubUser;
        Garden.ToolTip = S.GitHubUser.Length == 0 ? null
            : $"@{S.GitHubUser} · " + (Online.Garden is { } g ? $"{g.Fetched:M월 d일 HH:mm} 업데이트" : "연결 중");
        Garden.InvalidateVisual();
    }

    /// <summary>Move one widget. Layout code only knows about boxes.</summary>
    public void Put(Piece key, Box box)
    {
        if (terminals.TryGetValue(key, out var terminal)) terminal.Place(box);
        else if (windows.TryGetValue(key, out var window)) window.Place(box); // A closed terminal has no window.
    }

    public void Apply()
    {
        if (editor.Active) return;
        LoadFolders();
        Clock.Glass = S.Glass / 100.0;
        Clock.Show(DateTime.Now, false);
        Todo.List = todos;
        Todo.Mode = S.TodoMode;
        Todo.InvalidateVisual();
        Today.List = daily;
        Today.InvalidateVisual();
        Shelf.Horizontal = DefaultLayout.Horizontal(S.ShelfPlace);
        Shelf.InvalidateVisual();
        SyncIcons();
        foreach (var key in Pieces.Terminals) if (S.Shows(key) && !terminals.ContainsKey(key)) CreateTerminal(key);
        foreach (var (key, box) in editor.Resolve()) Put(key, box);
        foreach (var (key, terminal) in terminals)
        {
            if (!S.Shows(key)) terminal.Collapse();
            terminal.SetPeers(S.TerminalWindows.Count > 1, TerminalsFull);
        }
        foreach (var (key, window) in windows) window.SetVisible(S.Shows(key));
        Dock.Enable(S.Dock);
        ShowLoad();
        ShowOnline();
        Online.Refresh();
        Desk.Sync();
    }

    private void Change(Action edit)
    {
        edit();
        Settings.Save();
        Apply();
    }

    // Terminals

    private static bool TerminalsFull => S.TerminalWindows.Count == Pieces.Terminals.Length;

    private void CreateTerminal(Piece key)
    {
        var view = new TerminalView(key.Label(), OpenMenu) { Adding = () => AddTerminal(key), Closing = () => CloseTerminal(key) };
        terminals[key] = view;
        windows[key] = view.Window;
    }

    /// <summary>Every window has its own folder, output and command. Switching the widget off keeps them all.</summary>
    public void AddTerminal(Piece? beside = null)
    {
        if (editor.Active) return;
        if (!S.Terminal)
        {
            Change(() => S.Terminal = true);
            return;
        }
        if (TerminalsFull) return;
        var key = Pieces.Terminals.First(k => !S.TerminalWindows.Contains(k));
        var source = beside ?? S.TerminalWindows[0];
        terminals[source].Collapse();
        editor.AddTerminal(key, source, () => S.TerminalWindows = [.. S.TerminalWindows, key]);
        Apply();
        terminals[key].Focus(true);
    }

    public void CloseTerminal(Piece key)
    {
        bool Can() => !editor.Active && S.TerminalWindows.Count > 1 && S.Shows(key);
        if (!Can()) return;
        var view = terminals[key];
        if (view.Busy && !Sheet.Confirm("실행 중인 명령이 있습니다", "이 터미널을 닫으면 명령을 중지합니다.", "중지하고 닫기", view.Window.Frame)) return;
        if (!Can()) return;
        view.Stop();
        editor.CloseTerminal(key, () => S.TerminalWindows = [.. S.TerminalWindows.Where(k => k != key)]);
        terminals.Remove(key);
        windows.Remove(key);
        view.Window.Discard();
        if (key == Piece.Terminal) CreateTerminal(key);
        Apply();
    }

    // Cards

    private void OpenWeather()
    {
        if (City.Find(S.City) is null) Menus.Open([Menus.Title("날씨 지역"), .. Cities()]);
        else if (!(Shell.HasProtocol("bingweather") && Shell.Open("bingweather:"))) Shell.Open("https://open-meteo.com/");
    }

    private static void OpenCalendar()
    {
        if (Shell.HasProtocol("outlookcal") && Shell.Open("outlookcal:")) return;
        Shell.Open("ms-actioncenter:"); // The notification center includes the Windows calendar.
    }

    private void SaveTodos()
    {
        Store.Save("todo.json", todos);
        Todo.InvalidateVisual();
    }

    private void SaveToday()
    {
        Store.Save("today.json", daily);
        Today.InvalidateVisual();
    }

    public void OpenTodos()
    {
        todoWindow ??= new(todos, false, SaveTodos, item =>
        {
            Transfer(item, todos, daily);
            SaveToday(); // The destination first, so that nothing is lost if saving is interrupted.
            SaveTodos();
            dailyWindow?.Reload();
        }, () => S.Today);
        todoWindow.Open(windows[Piece.Reminders].Frame);
    }

    public void OpenToday(TodoGroup? into = null)
    {
        dailyWindow ??= new(daily, true, SaveToday, item =>
        {
            Transfer(item, daily, todos);
            SaveTodos();
            SaveToday();
            todoWindow?.Reload();
        }, () => S.Todo);
        dailyWindow.Open(windows[Piece.Today].Frame, into);
    }

    private static void Transfer(TodoItem item, TodoList from, TodoList to)
    {
        from.Items.Remove(item);
        item.Group = null;
        to.Items.Add(item);
    }

#if DESKKITTY_TESTS
    public TodoWindow? TodoWindow => todoWindow;
    public TodoWindow? DailyWindow => dailyWindow;
#endif

    // Menu

    public void OpenMenu() => Menus.Open(MenuItems());

    public IEnumerable<object?> MenuItems()
    {
        var visible = Pieces.All.Where(S.Shows).ToList();
        yield return Menus.Title("DeskKitty  ·  " + (editor.Active ? "배치 편집 중" : visible.Count == 0 ? "위젯 꺼짐" : $"위젯 {visible.Count}개"));
        yield return Menus.Line();
        if (editor.Active)
        {
            yield return Menus.Item("편집 완료", () => editor.End(true));
            yield return Menus.Item("편집 취소", () => editor.End(false));
            yield return Menus.Item("기본 배치 미리보기", editor.ResetPreview);
            yield return Menus.Group("앞으로 가져오기", visible.Select(k => (object)Menus.Item(k.Label(), () => editor.BringForward(k))));
            yield break;
        }
        yield return Menus.Item("위젯 자유 편집…", editor.Begin, enabled: visible.Count > 0);
        yield return Menus.Group("위젯 켜고 끄기", Toggles());
        yield return Menus.Group("위젯 설정", OptionItems());
        yield return Menus.Group("크기와 배치", LayoutItems());
        yield return Menus.Group("보관함 관리", FolderItems());
        yield return Menus.Line();
        yield return Menus.Item("Windows 시작 시 실행", () => AutoStart.On = !AutoStart.On, AutoStart.On);
        yield return Menus.Group("더 보기", MoreItems());
        yield return Menus.Item("DeskKitty 종료", () => Application.Current.Shutdown());
    }

    private IEnumerable<object> Toggles()
    {
        MenuItem Toggle(string name, bool on, Action<bool> set) => Menus.Item(name, () => Change(() => set(!on)), on);
        yield return Toggle("플립 시계", S.Clock, v => S.Clock = v);
        yield return Toggle("날씨", S.Weather, v => S.Weather = v);
        yield return Toggle("달력", S.Calendar, v => S.Calendar = v);
        yield return Toggle("일정", S.Todo, v => S.Todo = v);
        yield return Toggle("To do list", S.Today, v => S.Today = v);
        yield return Menus.Item("GitHub 잔디", () =>
        {
            if (!S.Garden && S.GitHubUser.Length == 0) ChooseGitHub();
            else Change(() => S.Garden = !S.Garden);
        }, S.Garden);
        yield return Toggle("시스템 모니터", S.Monitor, v => S.Monitor = v);
        yield return Toggle("터미널", S.Terminal, v => S.Terminal = v);
        yield return Toggle("포모도로", S.Focus, v => S.Focus = v);
        yield return Toggle("폴더 보관함", S.Shelf, v => S.Shelf = v);
        yield return Toggle("왼쪽 보조 Dock", S.Dock, v => S.Dock = v);
    }

    private IEnumerable<object> Cities()
    {
        void Pick(string name) => Change(() =>
        {
            S.City = name;
            Online.ResetWeather();
        });
        yield return Menus.Item("연결 안 함", () => Pick(""), S.City.Length == 0);
        foreach (var c in City.All) yield return Menus.Item(c.Name, () => Pick(c.Name), S.City == c.Name);
    }

    private IEnumerable<object> OptionItems()
    {
        yield return Menus.Group("날씨 지역", Cities());
        yield return Menus.Item(S.GitHubUser.Length == 0 ? "GitHub 사용자 이름…" : $"GitHub · @{S.GitHubUser}…", ChooseGitHub);
        yield return Menus.Group("일정 미리보기", TodoList.Modes.Select((name, i) => (object)Menus.Item(name, () => Change(() => S.TodoMode = i), S.TodoMode == i)));
        if (S.Today) yield return Menus.Item("To do list 분류 추가…", () =>
        {
            OpenToday();
            dailyWindow!.NewGroup();
        });
        yield return Menus.Item("포모도로 알림음", () =>
        {
            Change(() => S.FocusSound = !S.FocusSound);
            if (S.FocusSound) Chime.Play(true);
        }, S.FocusSound);
        yield return Menus.Line();
        yield return Menus.Item("새 터미널 창", () => AddTerminal(), enabled: !S.Terminal || !TerminalsFull);
        yield return Menus.Item("터미널 시작 폴더 선택…", () =>
        {
            var picker = new OpenFolderDialog { Title = "터미널 시작 폴더", InitialDirectory = TerminalView.StartFolder };
            if (picker.ShowDialog() != true) return;
            Change(() => S.TerminalHome = picker.FolderName);
            foreach (var terminal in terminals.Values) terminal.UseStartFolder();
        });
        yield return Menus.Item("터미널 시작 폴더를 홈으로", () =>
        {
            Change(() => S.TerminalHome = "");
            foreach (var terminal in terminals.Values) terminal.UseStartFolder();
        });
        yield return Menus.Line();
        yield return Menus.Item("보조 Dock 앱 선택…", ChooseApps);
        yield return Menus.Item("보조 Dock 기본값 복원", () => SetApps(null));
    }

    private IEnumerable<object> LayoutItems()
    {
        yield return Menus.Item("스마트 배치", () => editor.SetSmart(true), LayoutEditor.Smart);
        yield return Menus.Item("자유 배치", () => editor.SetSmart(false), !LayoutEditor.Smart);
        yield return Menus.Line();
        yield return Menus.Item("오른쪽 위에 모아 놓기", () => SetCorner(true), S.Corner);
        yield return Menus.Item("가운데에 놓기", () => SetCorner(false), !S.Corner);
        yield return Menus.Group("시계 크기", new[] { 60, 75, 88, 100, 115, 130, 150, 180 }.Select(n => (object)Menus.Item($"{n}%", () => Change(() =>
        {
            editor.Preset(Piece.Clock, new(Math.Ceiling(4.18 * n), Math.Ceiling(2.16 * n)));
            S.ClockPercent = n;
        }), S.ClockPercent == n)));
        string[] names = ["날씨", "달력", "일정"], sizes = ["작게", "중간", "크게"];
        yield return Menus.Group("위젯별 크기", names.Select((name, i) => (object)Menus.Group(name, CardSizes.Options[i].Select((size, n) =>
            (object)Menus.Item($"{sizes[n]}   {size.W} × {size.H}", () => Change(() =>
            {
                editor.Preset((Piece)(i + 1), size);
                S.CardSize[i] = n;
            }), S.CardSize[i] == n)))));
        yield return Menus.Group("시계 배경 불투명도", new[] { 10, 25, 40, 50, 65, 80, 100 }.Select(n => (object)Menus.Item($"{n}%", () => Change(() => S.Glass = n), S.Glass == n)));
        yield return Menus.Line();
        yield return Menus.Item("기본 위치로 되돌리기", () =>
        {
            editor.ResetAll();
            Apply();
        });
    }

    private void SetCorner(bool corner) => Change(() =>
    {
        S.Corner = corner;
        editor.ResetAll();
    });

    private IEnumerable<object> MoreItems()
    {
        if (S.Garden) yield return Menus.Item("GitHub 잔디 새로고침", () => Online.Refresh(true));
        yield return Menus.Item("날씨 제공 · Open-Meteo", () => Shell.Open("https://open-meteo.com/"));
        yield return Menus.Item("새 버전 확인…", () => Shell.Open("https://github.com/zohijin-k/DeskKitty/releases"));
        yield return Menus.Line();
        yield return Menus.Item("버그 기록…", () =>
        {
            try { Shell.Open(BugNotes.Create()); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Sheet.Notice("기록을 만들지 못했습니다", e.Message); }
        });
        yield return Menus.Item("저장 폴더 열기", () => Shell.Open(Store.Folder));
        yield return Menus.Title("버전 " + Program.Version);
    }

    private void ChooseGitHub()
    {
        var name = Sheet.Ask("GitHub 잔디", "공개 기여 기록을 불러올 사용자 이름만 입력하세요. 비워 두면 연결을 해제합니다.", S.GitHubUser,
            v => v.Length == 0 || Core.Garden.ValidLogin(v) ? null : "영문, 숫자, 하이픈만 사용해 주세요. 사용자 이름은 최대 39자입니다.");
        if (name is null) return;
        Change(() =>
        {
            if (name != S.GitHubUser) Online.SelectAccount(name);
            S.Garden = name.Length > 0;
        });
    }

    private void ChooseApps()
    {
        var picker = new OpenFileDialog
        {
            Title = "보조 Dock 앱 선택 (최대 6개)", Filter = "앱과 바로 가기|*.exe;*.lnk;*.url", Multiselect = true, DereferenceLinks = false,
            InitialDirectory = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu), "Programs"),
        };
        if (picker.ShowDialog() != true) return;
        if (picker.FileNames.Length > 6) Sheet.Notice("앱을 6개 이하로 선택해 주세요", "파일 탐색기와 다운로드는 항상 표시됩니다.");
        else SetApps([.. picker.FileNames]);
    }

    private void SetApps(List<string>? apps) => Change(() =>
    {
        S.DockApps = apps;
        Dock.Close();
        Dock = new();
    });
}
