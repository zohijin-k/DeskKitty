using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using DeskKitty.Core;

namespace DeskKitty.Checks;

/// <summary>
/// Runs in a separate test build with temporary settings and sample data. It needs a signed-in
/// Windows desktop and never contacts GitHub.
/// </summary>
internal static class Suite
{
    public static Action<Sheet>? OnSheet;
    public static Action<GroupSheet>? OnGroup;
    public static Action<DaySheet>? OnDay;
    public static ContextMenu? Menu;
    private static string output = "";
    private static int failures;

    private static void Check(bool ok, [CallerArgumentExpression(nameof(ok))] string text = "", [CallerLineNumber] int line = 0)
    {
        if (ok) return;
        failures++;
        Say($"FAIL line {line}: {text}");
    }

    private static readonly List<string> Lines = [];
    private static void Say(string text)
    {
        Lines.Add(text);
        File.WriteAllLines(Path.Combine(output, "checks.txt"), Lines);
    }

    private static void Wait(double seconds, Func<bool>? until = null)
    {
        var end = DateTime.UtcNow.AddSeconds(seconds);
        while (DateTime.UtcNow < end && until?.Invoke() != true)
        {
            var frame = new DispatcherFrame();
            var timer = new DispatcherTimer(TimeSpan.FromMilliseconds(25), DispatcherPriority.Background, (_, _) => frame.Continue = false, Dispatcher.CurrentDispatcher);
            Dispatcher.PushFrame(frame);
            timer.Stop();
        }
    }

    public static int Run(string[] args)
    {
        output = Path.GetFullPath(args.Length > 0 ? args[0] : "checks");
        Directory.CreateDirectory(output);
        var data = Path.Combine(Path.GetTempPath(), "DeskKitty-" + Guid.NewGuid().ToString("N"));
        Store.UseFolder(data);
        var app = Program.CreateApp();
        app.DispatcherUnhandledException += (_, e) =>
        {
            Check(false, e.Exception.ToString());
            e.Handled = true;
        };
        app.Startup += (_, _) => app.Dispatcher.BeginInvoke(() =>
        {
            Kitty? kitty = null;
            void Step(string name, Action action)
            {
                var before = failures;
                try { action(); }
                catch (Exception e) { Check(false, e.ToString()); }
                Say((failures == before ? "PASS " : "FAILED ") + name);
            }
            Step("settings and displays", Start);
            Step("Show desktop without widgets", () => WithApplication(ShowDesktopAlone));
            Step("first launch arrangement", () => { kitty = new(); FirstRun(kitty); });
            if (kitty is not null)
            {
                Step("weather, calendar and to-dos separately", () => Separately(kitty));
                Step("windows stay between the desktop and applications", () => WithApplication(w => Layers(kitty, w)));
                Step("mouse and keyboard", () => WithApplication(w => Hands(kitty, w)));
                Step("to-do categories", () => Categories(kitty));
                Step("categories with a real mouse", () => WithApplication(w => CategoryHands(kitty, w)));
                Step("any date from the calendar", () => WithApplication(_ => AnyDate(kitty)));
                Step("terminal", () => Terminal(kitty));
                Step("several terminals", () => Terminals(kitty));
                Step("folders", () => Folders(kitty));
                Step("choosing a folder", () => WithApplication(w => ChoosingFolders(kitty, w)));
                Step("layout editor", () => Editing(kitty));
                Step("pomodoro buttons", () => Pomodoro(kitty));
                Step("side Dock", () => SideDockOpens(kitty));
                Step("menus and dialogs", () => MenusAndDialogs(kitty));
                Step("150% scaling", () => Scaling(kitty));
                Step("sample pictures", Pictures);
                kitty.Stop();
            }
            Say(failures == 0 ? "ALL PASSED" : $"{failures} FAILURES");
            app.Shutdown(failures == 0 ? 0 : 1);
        }, DispatcherPriority.ApplicationIdle);
        var code = app.Run();
        try { Directory.Delete(data, true); } catch (IOException) { }
        return code;
    }

    private static void Start()
    {
        Settings.Load();
        Check(Displays.Refresh() && !Displays.Refresh());
        foreach (var d in Displays.All) Say($"  display {d.Frame} work {d.Work} scale {d.Scale} built-in {d.BuiltIn}");
        Say($"  Windows {Environment.OSVersion.Version}, shell {CommandJob.Name}, desktop host {Desk.Host}");
        Say($"  protocols: outlookcal {Shell.HasProtocol("outlookcal")}, bingweather {Shell.HasProtocol("bingweather")}, https {Shell.HasProtocol("https")}, none {Shell.HasProtocol("deskkitty-none")}");
        Check(!Shell.HasProtocol("deskkitty-none"));
        Settings.Now.TodoMode = 5;
        Settings.Now.CardSize[1] = 1;
        Settings.Save();
        Settings.Load();
        Check(Settings.Now.TodoMode == 5 && Settings.Now.CardSize.SequenceEqual([0, 1, 2]));
        // Files from the first preview had one switch for weather, calendar and to-dos.
        foreach (var old in new[] { true, false })
        {
            File.WriteAllText(Store.At("settings.json"), $"{{ \"Cards\": {(old ? "true" : "false")}, \"City\": \"부산\" }}");
            Settings.Load();
            Check(Settings.Now.Weather == old && Settings.Now.Calendar == old && Settings.Now.Todo == old && Settings.Now.City == "부산");
            Settings.Now.Calendar = !old;
            Settings.Save();
            Settings.Load();
            Check(Settings.Now.Weather == old && Settings.Now.Calendar == !old && !File.ReadAllText(Store.At("settings.json")).Contains("Cards"));
        }
        File.WriteAllText(Store.At("settings.json"), "{ broken");
        Settings.Load();
        Check(Settings.Now.TodoMode == TodoList.Automatic && File.ReadAllText(Store.At("settings.json.broken")) == "{ broken");
    }

    private static void Placed(Kitty kitty)
    {
        foreach (var key in Pieces.All.Where(Settings.Now.Shows))
        {
            var window = kitty.Window(key);
            Check(window.IsVisible, $"{key} visible");
            Native.GetWindowRect(window.Handle, out var r);
            var expected = Displays.For(window.Frame).ToPixels(window.Frame);
            Check((r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top) == expected, $"{key} at {r.Left},{r.Top},{r.Right - r.Left},{r.Bottom - r.Top} expected {expected}");
            var content = (FrameworkElement)window.Content;
            Check(Math.Abs(content.ActualWidth - window.Frame.W) <= 1.01 && Math.Abs(content.ActualHeight - window.Frame.H) <= 1.01, $"{key} content {content.ActualWidth}x{content.ActualHeight} frame {window.Frame}");
        }
    }

    private static void FirstRun(Kitty kitty)
    {
        kitty.Start();
        Wait(1.5);
        Placed(kitty);
        foreach (var key in Pieces.Kinds) Check(Displays.Primary.Work.Contains(kitty.Window(key).Frame) || !Settings.Now.Shows(key));
        Check(!kitty.Window(Piece.Terminal).IsVisible && !kitty.Window(Piece.Garden).IsVisible);
        Check(kitty.Monitor.Load is { Cpu: not null, Disk: not null, Memory.Pressure: not Pressure.Unavailable });
        Screen("01-first-run");
        kitty.Todos.Add("도서관에 책 반납하기", DateTime.Today);
        foreach (var t in Samples.Titles.Skip(1)) kitty.Todos.Add(t);
        Settings.Now.Terminal = Settings.Now.Garden = true;
        Settings.Now.City = "서울";
        kitty.Online.Show(Samples.Weather, Samples.Garden());
        kitty.Apply();
        Wait(0.6);
        Placed(kitty);
        Screen("02-everything");
    }

    private static void Separately(Kitty kitty)
    {
        void Flip(string name)
        {
            var menu = kitty.MenuItems().OfType<MenuItem>().First(i => (string)i.Header == "위젯 켜고 끄기");
            menu.Items.OfType<MenuItem>().First(i => (string)i.Header == name).RaiseEvent(new(MenuItem.ClickEvent));
            Wait(0.3);
        }
        (string Name, Piece Key)[] cards = [("날씨", Piece.Weather), ("달력", Piece.Calendar), ("일정", Piece.Reminders)];
        var before = kitty.Frames;
        foreach (var (name, key) in cards)
        {
            Flip(name);
            foreach (var k in Pieces.Kinds) Check(kitty.Window(k).IsVisible == (k != key && k != Piece.Today), $"{name} off: {k}");
            if (Displays.Primary.Work.W >= 1900)
                foreach (var k in Pieces.Kinds.Where(k => k != key)) Check(kitty.Frames[k] == before[k], $"{name} off: {k} moved from {before[k]} to {kitty.Frames[k]}");
            if (key == Piece.Weather) Screen("02-without-weather");
            Flip(name);
            Check(kitty.Window(key).IsVisible && Pieces.Kinds.All(k => kitty.Frames[k] == before[k]), $"{name} on again");
        }
        Placed(kitty);
    }

    // Order

    private static int Depth(nint h) => Desk.Order().IndexOf(h);

    private static void Under(Kitty kitty, nint above, string when)
    {
        var order = Desk.Order();
        var floor = order.IndexOf(Desk.Host);
        foreach (var key in Pieces.All.Where(Settings.Now.Shows))
        {
            var i = order.IndexOf(kitty.Window(key).Handle);
            Check(i < floor || floor < 0, $"{when}: {key} at {i} is below the desktop at {floor}");
            if (above != 0) Check(i > order.IndexOf(above), $"{when}: {key} at {i} covers the application at {order.IndexOf(above)}");
        }
    }

    private static void WithApplication(Action<nint> work)
    {
        var app = Process.Start(new ProcessStartInfo("cmd.exe", "/k title DeskKitty-Check") { UseShellExecute = true })!;
        try
        {
            nint window = 0;
            Wait(8, () => (window = Desk.Order().FirstOrDefault(h => Native.IsWindowVisible(h) && TitleOf(h).Contains("DeskKitty-Check"))) != 0);
            Check(window != 0, "test application window");
            Native.SetForegroundWindow(window);
            Native.SetWindowPos(window, 0, 500, 120, 900, 500, 0x40);
            Wait(1.2);
            work(window);
        }
        finally { app.Kill(true); }
        Wait(0.5);
    }

    private static void WinD()
    {
        foreach (var (key, up) in new[] { (0x5B, 0), (0x44, 0), (0x44, 2), (0x5B, 2) }) keybd_event((byte)key, 0, (uint)up, 0);
        Wait(1.8);
    }

    private static string State(nint window) =>
        $"application {(Native.IsIconic(window) ? "minimized" : "open")}, foreground {ClassOf(Native.GetForegroundWindow())}";

    /// <summary>How this machine behaves by itself, to tell our mistakes from the system's.</summary>
    private static void ShowDesktopAlone(nint window)
    {
        WinD();
        Say($"  Win+D: {State(window)}");
        WinD();
        Say($"  Win+D again: {State(window)}");
        restores = !Native.IsIconic(window);
    }

    private static bool restores;

    private static bool Pinned(WidgetWindow w) => ((long)Native.GetWindowLongPtr(w.Handle, Native.GWL_EXSTYLE) & Native.WS_EX_TOPMOST) != 0;

    private static void EditingOnTop(Kitty kitty)
    {
        foreach (var key in Pieces.All.Where(Settings.Now.Shows)) Check(Pinned(kitty.Window(key)), $"{key} stays above other windows while editing");
    }

    private static void Layers(Kitty kitty, nint window)
    {
        {
            Under(kitty, window, "application open");
            Screen("03-application");
            kitty.Terminal.Focus(true);
            Wait(0.5);
            Under(kitty, window, "terminal focused");

            for (var round = 0; round < 2; round++)
            {
                WinD();
                Under(kitty, 0, "show desktop");
                foreach (var key in Pieces.All.Where(Settings.Now.Shows))
                {
                    Check(!Native.IsIconic(kitty.Window(key).Handle), $"{key} minimized");
                    Native.DwmGetWindowAttribute(kitty.Window(key).Handle, 14, out var cloaked, 4);
                    Check(cloaked == 0, $"{key} cloaked");
                }
                Say($"  Win+D: {State(window)}");
                if (round == 0) Screen("04-show-desktop");
                WinD();
                Say($"  Win+D again: {State(window)}");
                Check(!restores || !Native.IsIconic(window), "Win+D restores the application");
                ShowWindow(window, 9);
                Native.SetForegroundWindow(window);
                Wait(1);
                Under(kitty, window, "desktop restored");
            }
            Screen("05-restored");
        }
    }

    // Real input

    [DllImport("user32.dll")] private static extern bool ShowWindow(nint h, int command);
    [DllImport("user32.dll")] private static extern void keybd_event(byte key, byte scan, uint flags, nuint extra);
    [DllImport("user32.dll")] private static extern void mouse_event(uint flags, int x, int y, uint data, nuint extra);
    [DllImport("user32.dll")] private static extern nint WindowFromPoint(Native.POINT p);
    [DllImport("user32.dll")] private static extern nint GetAncestor(nint h, uint flags);
    [DllImport("user32.dll")] private static extern uint SendInput(uint count, INPUT[] inputs, int size);

    [StructLayout(LayoutKind.Explicit, Size = 40)]
    private struct INPUT
    {
        [FieldOffset(0)] public int Type;
        [FieldOffset(8)] public ushort Key;
        [FieldOffset(10)] public ushort Scan;
        [FieldOffset(12)] public uint Flags;
    }

    private static Native.POINT Pixel(FrameworkElement view, double x, double y)
    {
        var p = view.PointToScreen(new(x, y));
        return new() { X = (int)p.X, Y = (int)p.Y };
    }

    private static nint At(Native.POINT p) => GetAncestor(WindowFromPoint(p), 2);

    private static void Click(Native.POINT p, bool right = false)
    {
        SetCursorPos(p.X, p.Y);
        Wait(0.15);
        mouse_event(right ? 8u : 2u, 0, 0, 0, 0);
        Wait(0.05);
        mouse_event(right ? 16u : 4u, 0, 0, 0, 0);
        Wait(0.6);
    }

    private static void Key(byte key)
    {
        keybd_event(key, 0, 0, 0);
        keybd_event(key, 0, 2, 0);
        Wait(0.4);
    }

    /// <summary>A key together with Ctrl.</summary>
    private static void Chord(byte key)
    {
        keybd_event(0x11, 0, 0, 0);
        Key(key);
        keybd_event(0x11, 0, 2, 0);
        Wait(0.5);
    }

    private static void Write(string text)
    {
        var inputs = text.SelectMany(c => new[] { 4u, 6u }.Select(f => new INPUT { Type = 1, Scan = c, Flags = f })).ToArray();
        SendInput((uint)inputs.Length, inputs, 40);
        Wait(0.5);
    }

    private static Native.POINT Middle(WidgetWindow w)
    {
        Native.GetWindowRect(w.Handle, out var r);
        return new() { X = (r.Left + r.Right) / 2, Y = (r.Top + r.Bottom) / 2 };
    }

    /// <summary>Uses widgets the way a person does, first over an open application and then after Win+D.</summary>
    private static void Hands(Kitty kitty, nint window)
    {
        // The gap between the two halves of the clock is transparent, so aim at one of them.
        var top = At(Pixel(kitty.Clock, kitty.Clock.ActualWidth / 4, 40));
        if (top != kitty.Window(Piece.Clock).Handle)
        {
            // New Windows accounts on build machines may show a full-screen setup page.
            Say($"  not checked: {ClassOf(top)} covers the widgets");
            Check(ClassOf(top) == "Windows.UI.Core.CoreWindow", "widgets can be clicked");
            return;
        }
        Native.SetWindowPos(window, 0, 60, 640, 700, 360, 0x40); // Keep the widgets clickable.
        Wait(0.5);
        var t = kitty.Terminal;
        foreach (var raised in new[] { false, true })
        {
            var when = raised ? "after Win+D" : "over an application";
            if (raised) WinD();
            Click(Pixel(t, t.ActualWidth / 2, 55));
            Write("echo '안녕 고양이'");
            Check(t.Draft == "echo '안녕 고양이'", $"{when}: typed into the terminal: {t.Draft}, {State(window)}");
            Key(0x0D);
            Wait(15, () => !t.Busy);
            Check(t.LogText.Contains("\r\n안녕 고양이") || t.LogText.Contains("\n안녕 고양이"), $"{when}: {t.LogText}");
            t.Toggle();
            Wait(0.6);
            Check(At(Middle(t.Window)) == t.Window.Handle, $"{when}: the large terminal is in front");
            foreach (var key in Pieces.All.Where(k => k != Piece.Terminal && Settings.Now.Shows(k)))
                Check(Depth(kitty.Window(key).Handle) > Depth(t.Window.Handle), $"{when}: {key} covers the large terminal");
            Check(!Pinned(t.Window), $"{when}: other applications can cover the large terminal");
            Screen(raised ? "06-terminal-raised" : "06-terminal-large");
            Key(0x1B);
            Check(!t.Expanded, $"{when}: Esc closes the large terminal");
            t.Clear();
            if (!raised)
            {
                var frames = kitty.Frames;
                Chord(0x4E);
                Check(kitty.Terminals.Count == 2 && kitty.Terminals.ContainsKey(Piece.Terminal2), "Ctrl+N opens another terminal");
                if (kitty.Terminals.TryGetValue(Piece.Terminal2, out var other))
                {
                    Write("echo second");
                    Check(other.Draft == "echo second" && t.Draft.Length == 0, $"typing goes to the new terminal: {other.Draft}/{t.Draft}");
                    Chord(0x57);
                }
                Check(kitty.Terminals.Count == 1 && frames.Same(kitty.Frames), "Ctrl+W closes it and nothing moved");
            }

            Click(Pixel(kitty.Clock, kitty.Clock.ActualWidth / 4, 40), true);
            Check(Menu is { IsOpen: true }, $"{when}: menu opens");
            if (Menu is { IsOpen: true } menu)
            {
                var group = menu.Items.OfType<MenuItem>().First(i => (string)i.Header == "위젯 설정");
                SetCursorPos(Pixel(group, 60, 12).X, Pixel(group, 60, 12).Y);
                Wait(0.9);
                Check(group.IsSubmenuOpen, $"{when}: submenu opens");
                Screen(raised ? "09-menu-raised" : "09-menu");
                Click(new() { X = 500, Y = 900 });
                Check(!menu.IsOpen, $"{when}: a click elsewhere closes the menu");
            }
            if (raised) Under(kitty, 0, when);

            Click(Pixel(kitty.Clock, kitty.Clock.ActualWidth / 4, 40), true);
            Click(Pixel(Menu!.Items.OfType<MenuItem>().First(i => ((string)i.Header).StartsWith("위젯 자유 편집")), 60, 12));
            Check(kitty.Editor.Active, $"{when}: choosing a menu item starts editing");
            EditingOnTop(kitty);
            var home = kitty.Window(Piece.Focus).Frame;
            var from = Middle(kitty.Window(Piece.Focus));
            SetCursorPos(from.X, from.Y);
            Wait(0.2);
            mouse_event(2, 0, 0, 0, 0);
            for (var i = 1; i <= 10; i++)
            {
                SetCursorPos(from.X - 9 * i, from.Y + 11 * i);
                Wait(0.03);
            }
            mouse_event(4, 0, 0, 0, 0);
            Wait(0.4);
            var dragged = kitty.Editor.Frame(Piece.Focus);
            Check(dragged.X < home.X - 40 && dragged.Y > home.Y + 40, $"{when}: dragging moves the pomodoro from {home} to {dragged}");
            Screen(raised ? "07-dragging-raised" : "07-dragging");
            Key(0x1B);
            Check(!kitty.Editor.Active && kitty.Window(Piece.Focus).Frame == home, $"{when}: Esc cancels editing");

            Click(Pixel(kitty.Todo, 60, 60));
            var todo = kitty.TodoWindow;
            Check(todo is { IsVisible: true } && At(Middle(todo)) == todo.Handle, $"{when}: the to-do window is in front");
            Write("우유 사기" + (raised ? " 2" : ""));
            Key(0x0D);
            Check(kitty.Todos.Open.Any(i => i.Title == "우유 사기" + (raised ? " 2" : "")), $"{when}: added a to-do");
            Screen(raised ? "10-todo-raised" : "10-todo");
            Key(0x1B);
            Check(todo is { IsVisible: false }, $"{when}: Esc closes the to-do window");

            var play = kitty.Focus.Button(1);
            var spot = Pixel(kitty.Focus, play.X + play.Width / 2, play.Y + play.Height / 2);
            // The build machine's own console opens at a different place each time and may cover this button.
            if (raised || At(spot) == kitty.Window(Piece.Focus).Handle)
            {
                Click(spot);
                Check(kitty.Focus.Session.Running, $"{when}: pomodoro starts");
                Click(spot);
                Check(!kitty.Focus.Session.Running, $"{when}: pomodoro pauses");
            }
            else Say($"  {when}: {ClassOf(At(spot))} covers the pomodoro");
            kitty.Focus.Press(0, DateTime.UtcNow);
            Under(kitty, 0, when);
        }
        kitty.Todos.Items.RemoveAll(i => i.Title.StartsWith("우유 사기"));
        ShowWindow(window, 9);
        Native.SetForegroundWindow(window);
        Wait(1);
        Under(kitty, window, "after using widgets");
        foreach (var key in Pieces.Kinds) Check(!Pinned(kitty.Window(key)), $"{key} is no longer above other windows");
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowTextW(nint h, System.Text.StringBuilder text, int max);
    private static string TitleOf(nint h) { var s = new System.Text.StringBuilder(256); GetWindowTextW(h, s, 256); return s.ToString(); }
    private static string ClassOf(nint h) { var s = new System.Text.StringBuilder(256); Native.GetClassNameW(h, s, 256); return s.ToString(); }

    // Terminal

    private static void Terminal(Kitty kitty)
    {
        var t = kitty.Terminal;
        var old = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        var folder = Directory.CreateDirectory(Path.Combine(Path.GetTempPath(), "데스크 키티")).FullName;
        void Run(string code, string? shell)
        {
            t.Draft = code;
            t.Execute(shell);
            Wait(25, () => !t.Busy);
            Check(!t.Busy, $"finished: {code}");
        }
        foreach (var shell in new[] { old, CommandJob.Executable }.Distinct())
        {
            t.Clear();
            Run($"cd '{folder}'\nWrite-Output \"한글 출력 확인\"", shell);
            Check(t.LogText.Contains("한글 출력 확인") && t.CurrentFolder == folder, $"{shell}: {t.LogText} in {t.CurrentFolder}");
            Check(t.Draft.Length == 0 && t.StatusText.StartsWith("PowerShell"));
            Run("(Get-Location).Path", shell);
            Check(t.LogText.TrimEnd().EndsWith("데스크 키티"));
            Run("cmd /c echo 네이티브", shell);
            Check(t.LogText.Contains("네이티브\r\n") || t.LogText.TrimEnd().EndsWith("네이티브"), t.LogText);
            Run("Get-ChildItem $env:windir -Filter *.exe | Select-Object -First 2 Name, Length; 'after table'", shell);
            Check(t.LogText.TrimEnd().EndsWith("after table"), t.LogText);
            Run("cmd /c exit 7", shell);
            Check(t.StatusText == "exit 7", t.StatusText);
            Run("exit 9", shell);
            Check(t.StatusText == "exit 9" && t.CurrentFolder == folder, t.StatusText);
            Run("Get-Item 'Z:\\none-such'", shell);
            Check(t.StatusText == "exit 1" && t.LogText.Contains("none-such") && !t.LogText.Contains("CLIXML") && !t.LogText.Contains("<Objs"), t.LogText);
            Run("if (", shell);
            Check(t.StatusText == "exit 1");
            Run("cmd /c \"echo problem 1>&2\"", shell);
            Check(t.LogText.TrimEnd().EndsWith("problem"), t.LogText);
            Run("'x' * 90000; 'tail'", shell);
            Check(t.LogText.Contains("생략") && !t.LogText.Contains("tail\r\n\r"), "limit");
            t.Draft = "Start-Sleep 30";
            t.Execute(shell);
            Wait(1.5);
            Check(t.Busy);
            t.Stop();
            Wait(5, () => !t.Busy);
            Check(!t.Busy && t.StatusText == "중지됨");
        }
        t.Clear();
        t.Draft = "keep this draft";
        var compact = t.Compact;
        t.Toggle();
        Wait(0.5);
        Check(t.Expanded && t.Window.Frame.W >= 700);
        Screen("06-terminal-expanded");
        t.Collapse();
        Wait(0.3);
        Check(t.Window.Frame == compact && t.Draft == "keep this draft");
        t.Draft = string.Concat(Enumerable.Repeat("긴 명령어를 입력해도 ", 40));
        Wait(0.2);
        Picture(t, "terminal-wrapped");
        t.Draft = "";
        t.UseStartFolder();
        Check(t.CurrentFolder == Shell.Home);
        Run("echo 'Hello, DeskKitty!'", null);
        Directory.Delete(folder);
    }

    private static void Terminals(Kitty kitty)
    {
        var s = Settings.Now;
        Arrangement Shown() => new(kitty.Frames.Where(p => s.Shows(p.Key)));
        void Same(Arrangement expected, string when)
        {
            var now = Shown();
            Check(now.Same(expected), $"{when}: " + string.Join(" ", Pieces.All.Where(k => now.GetValueOrDefault(k) != expected.GetValueOrDefault(k))
                .Select(k => $"{k} {expected.GetValueOrDefault(k)} -> {now.GetValueOrDefault(k)}")));
        }
        void Run(Piece key, string code)
        {
            kitty.Terminals[key].Draft = code;
            kitty.Terminals[key].Execute();
        }
        void Done(Piece key)
        {
            Wait(25, () => !kitty.Terminals[key].Busy);
            Check(!kitty.Terminals[key].Busy, $"{key} finished");
        }
        var before = Shown();
        Check(!kitty.Editor.Custom && s.TerminalWindows is [Piece.Terminal]);
        kitty.CloseTerminal(Piece.Terminal);
        Check(kitty.Terminal.Window.IsVisible, "the only terminal stays");
        for (var i = 1; i < 4; i++) Press(kitty.Terminals[Pieces.Terminals[i - 1]], "새 터미널 창  Ctrl+N");
        Wait(0.5);
        var all = Shown();
        Check(s.TerminalWindows.Count == 4 && all.Count == before.Count + 3 && before.All(p => all[p.Key] == p.Value), "four terminals, others unmoved");
        foreach (var a in Pieces.Terminals)
        {
            Say($"  {a.Label()} {all[a]}");
            Check(Displays.Primary.Work.Contains(all[a]));
            if (Displays.Primary.Work.W >= 1900) Check(all.All(p => p.Key == a || !p.Value.Intersects(all[a])), $"{a} has its own space");
        }
        Placed(kitty);
        Under(kitty, 0, "four terminals");
        kitty.AddTerminal();
        Check(kitty.Terminals.Count == 4, "limit");

        // Folders, output and commands are separate.
        var two = kitty.Terminals[Piece.Terminal2];
        Run(Piece.Terminal, "cd $env:windir; '첫 번째'");
        Run(Piece.Terminal2, "cd $env:TEMP; '두 번째'");
        Check(kitty.Terminal.Busy && two.Busy, "two commands at once");
        Run(Piece.Terminal4, "'네 번째'");
        foreach (var key in new[] { Piece.Terminal, Piece.Terminal2, Piece.Terminal4 }) Done(key);
        Check(kitty.Terminal.CurrentFolder != two.CurrentFolder && two.LogText.Contains("두 번째") && !two.LogText.Contains("첫 번째"), "separate sessions");
        Screen("06-terminals");

        // On a small screen they overlap. Using one brings it in front of the others.
        foreach (var key in new[] { Piece.Terminal, Piece.Terminal3, Piece.Terminal2, Piece.Terminal4 })
        {
            kitty.Terminals[key].Focus(true);
            Wait(0.4);
            var depth = Depth(kitty.Window(key).Handle);
            if (!kitty.Window(key).IsActive) Say($"  not checked: {key} could not be activated, foreground {ClassOf(Native.GetForegroundWindow())}");
            else Check(Pieces.All.Where(k => k != key && s.Shows(k)).All(k => Depth(kitty.Window(k).Handle) > depth), $"{key} is in front of the other widgets");
        }
        Under(kitty, 0, "after using each terminal");
        Same(all, "after using each terminal");

        // Switching the widget off keeps every session.
        var folder = two.CurrentFolder;
        s.Terminal = false;
        kitty.Apply();
        Check(kitty.Terminals.Values.All(t => !t.Window.IsVisible), "all are hidden");
        kitty.AddTerminal();
        Wait(0.3);
        Check(kitty.Terminals.Count == 4 && kitty.Terminals[Piece.Terminal2] == two && two.CurrentFolder == folder && two.Window.IsVisible, "all are back");
        Same(all, "off and on");

        // Closing one asks when a command is running and leaves the others alone.
        var three = kitty.Terminals[Piece.Terminal3];
        Run(Piece.Terminal3, "Start-Sleep 60");
        Wait(1);
        void Answer(bool accept) => OnSheet = sheet => sheet.Dispatcher.BeginInvoke(DispatcherPriority.Background, () =>
        {
            Wait(0.3);
            if (!accept) Screen("06-terminal-close");
            (accept ? sheet.Accept : sheet.Cancel!).RaiseEvent(new(System.Windows.Controls.Primitives.ButtonBase.ClickEvent));
        });
        Answer(false);
        Press(three, "이 터미널 닫기  Ctrl+W");
        Check(three.Busy && three.Window.IsVisible && s.TerminalWindows.Count == 4, "cancel keeps it running");
        Answer(true);
        Press(three, "이 터미널 닫기  Ctrl+W");
        OnSheet = null;
        Wait(8, () => !three.Busy);
        Check(!three.Busy && !kitty.Terminals.ContainsKey(Piece.Terminal3), "closed and stopped");
        Arrangement Without(params Piece[] keys) => new(all.Where(p => !keys.Contains(p.Key)));
        Same(Without(Piece.Terminal3), "third closed");
        kitty.CloseTerminal(Piece.Terminal);
        Check(s.TerminalWindows is [Piece.Terminal2, Piece.Terminal4] && !kitty.Terminal.Window.IsVisible, "the first can be closed too");
        Same(Without(Piece.Terminal3, Piece.Terminal), "first closed");
        Placed(kitty);

        // The open windows and their places survive a restart.
        Settings.Load();
        s = Settings.Now;
        Check(s.TerminalWindows is [Piece.Terminal2, Piece.Terminal4] && s.Profiles.Resolve(Displays.All)[Piece.Terminal4] == all[Piece.Terminal4], "saved");
        kitty.Editor.Begin();
        Check(kitty.Editor.CoverCount == Shown().Count);
        kitty.Editor.ResetPreview();
        kitty.Editor.End(false);
        Same(Without(Piece.Terminal3, Piece.Terminal), "editing cancelled");
        kitty.AddTerminal();
        Check(s.TerminalWindows.Contains(Piece.Terminal) && kitty.Terminal.Window.IsVisible, "the first number is used again");
        kitty.CloseTerminal(Piece.Terminal2);
        kitty.CloseTerminal(Piece.Terminal4);
        kitty.Editor.ResetAll();
        kitty.Apply();
        Same(before, "back to one");
        Check(kitty.Terminals.Count == 1 && !kitty.Editor.Custom);
        Run(Piece.Terminal, "echo 'Hello, DeskKitty!'");
        Done(Piece.Terminal);
    }

    // Folders

    private static void Folders(Kitty kitty)
    {
        var name = "DeskKitty 확인 " + Guid.NewGuid().ToString("N")[..6];
        var original = Path.Combine(Shell.Desktop, name);
        var renamed = original + " 새 이름";
        var access = FolderAccess.Shared;
        Directory.CreateDirectory(original);
        File.WriteAllText(Path.Combine(original, "marker.txt"), "check");
        try
        {
            Check(access.Identity(original) is not null && access.Identity(original + "x") is null);
            Check(kitty.Pin([original]) && !kitty.Pin([original + "\\"]) && kitty.Shelf.Entries.Count == 1);
            Settings.Now.HideOriginals = true;
            kitty.Apply();
            Check(access.IsHidden(original) && File.Exists(Store.At("icons.json")));

            // A new journal represents a restart after a crash. The folder was renamed meanwhile.
            Directory.Move(original, renamed);
            Directory.CreateDirectory(original);
            File.SetAttributes(original, FileAttributes.Directory | FileAttributes.Hidden);
            Check(access.Locate(Settings.Now.Folders[0]) == renamed, "renamed folder is found");
            new IconJournal(Store.At("icons.json"), access).Sync([], Shell.Desktop);
            Check(!access.IsHidden(renamed) && access.IsHidden(original), "only the recorded folder is restored");
            Settings.Now.HideOriginals = false;
            kitty.Apply();
            Check(kitty.Shelf.Entries[0].Path == renamed);

            var entry = kitty.Shelf.Entries[0];
            Check(kitty.TrashIfConfirmed(entry, () => false, _ => throw new InvalidOperationException()) is null && Directory.Exists(renamed));
            Check(kitty.TrashIfConfirmed(entry with { Path = original }, () => true, _ => throw new InvalidOperationException()) is not null);
            Check(kitty.TrashIfConfirmed(entry, () => true, _ => false) is not null && kitty.Shelf.Entries.Count == 1);
            var home = new PinnedFolder { Path = Shell.Home, Identity = access.Identity(Shell.Home) };
            Check(kitty.TrashIfConfirmed(new(home, Shell.Home), () => true, _ => throw new InvalidOperationException()) is not null);
            Check(Shell.CanRecycle(renamed) && !Shell.CanRecycle(@"\\server\share\x"));
            Check(kitty.TrashIfConfirmed(entry, () => true, p => Shell.Recycle(p, 0)) is null, "recycle");
            Check(!Directory.Exists(renamed) && kitty.Shelf.Entries.Count == 0 && Settings.Now.Folders.Count == 0);
            Check(InBin(Path.GetFileName(renamed)), "folder is in the Recycle Bin");
        }
        finally
        {
            foreach (var path in new[] { original, renamed }) if (Directory.Exists(path)) Directory.Delete(path, true);
        }
        Check(Shell.FolderIcon(128) is { Width: > 60 } && Shell.Icon(Path.Combine(Environment.SystemDirectory, "calc.exe"), 96) is not null, "icons");
    }

    [DllImport("user32.dll")] private static extern nint GetDlgItem(nint dialog, int id);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern nint SendMessageW(nint h, uint message, nint w, string text);
    [DllImport("user32.dll")] private static extern bool PostMessageW(nint h, uint message, nint w, nint l);

    /// <summary>The real dialog of Windows, opened from the shelf and from its menu behind another application.</summary>
    private static void ChoosingFolders(Kitty kitty, nint application)
    {
        var root = Directory.CreateDirectory(Path.Combine(Path.GetTempPath(), "DeskKitty 폴더 " + Guid.NewGuid().ToString("N")[..6])).FullName;
        void Choose(Action open, string name, string? picture = null)
        {
            var path = Directory.CreateDirectory(Path.Combine(root, name)).FullName;
            var seen = false;
            Native.SetForegroundWindow(application);
            Wait(0.3);
            // A timer runs on top of the dialog's own message loop.
            var driver = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(50) };
            driver.Tick += (_, _) =>
            {
                if (Picker.Dialog == 0) return;
                driver.Stop();
                seen = true;
                Wait(1);
                var dialog = Picker.Dialog;
                try
                {
                    Native.GetWindowRect(dialog, out var d);
                    var (x, y, w, h) = Displays.Primary.ToPixels(Displays.Primary.Work);
                    Check(Math.Abs(d.Left + d.Right - 2 * x - w) <= 2 && Math.Abs(d.Top + d.Bottom - 2 * y - h) <= 2, $"{name}: in the middle, {d.Left},{d.Top},{d.Right},{d.Bottom} of {w}x{h}");
                    Check(Depth(dialog) < Depth(application), $"{name}: in front of the application");
                    if (Native.GetForegroundWindow() != dialog) Say($"  {name}: foreground {ClassOf(Native.GetForegroundWindow())}");
                    open();
                    Wait(0.4);
                    Check(Picker.Dialog == dialog && Desk.Order().Count(o => Native.IsWindowVisible(o) && TitleOf(o) == "보관함에 폴더 추가") == 1, $"{name}: a second click opens no second dialog");
                    if (picture is not null) Screen(picture);
                    SendMessageW(GetDlgItem(dialog, 1152), 0xC, 0, path); // The folder name box, WM_SETTEXT
                    PostMessageW(GetDlgItem(dialog, 1), 0xF5, 0, 0); // The accept button, BM_CLICK
                    Wait(4, () => !Native.IsWindow(dialog));
                }
                finally { if (Native.IsWindow(dialog)) PostMessageW(dialog, 0x10, 0, 0); }
            };
            driver.Start();
            OnSheet = s => s.Dispatcher.BeginInvoke(DispatcherPriority.Background, () => s.Accept.RaiseEvent(new(System.Windows.Controls.Primitives.ButtonBase.ClickEvent)));
            open();
            driver.Stop();
            OnSheet = null;
            Wait(0.4);
            Check(seen && Picker.Dialog == 0, $"{name}: the dialog opened and closed");
            Check(kitty.Shelf.Entries.Any(e => e.Path == path), $"{name}: added, now {string.Join(", ", kitty.Shelf.Entries.Select(e => e.Name))}");
        }
        try
        {
            Check(kitty.Shelf.Entries.Count == 0, "the shelf starts empty");
            Choose(() => Tap(kitty.Shelf, new(0, 0, kitty.Shelf.ActualWidth, kitty.Shelf.ActualHeight)), "첫 폴더", "19-choose-folder");
            var add = kitty.MenuItems().OfType<MenuItem>().First(i => (string)i.Header == "보관함 관리").Items.OfType<MenuItem>().First(i => (string)i.Header == "폴더 추가…");
            Choose(() =>
            {
                add.RaiseEvent(new(MenuItem.ClickEvent));
                Wait(0.2, () => Picker.Dialog != 0);
            }, "둘째 폴더");
            Screen("19-folders-added");
        }
        finally
        {
            Settings.Now.Folders.Clear();
            kitty.Apply();
            Directory.Delete(root, true);
        }
    }

    private static bool InBin(string name)
    {
        dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application")!)!;
        foreach (dynamic item in shell.NameSpace(10).Items()) if ((string)item.Name == name) return true;
        return false;
    }

    // Editor

    private static void Editing(Kitty kitty)
    {
        var editor = kitty.Editor;
        var display = Displays.Primary;
        var before = kitty.Frames;
        var shown = Pieces.All.Where(Settings.Now.Shows).ToList();
        editor.Begin();
        Wait(0.6);
        Check(editor.Active && editor.CoverCount == shown.Count && editor.Bar!.IsVisible && editor.Bar.IsActive);
        EditingOnTop(kitty);
        Screen("07-editing");
        editor.StartDrag(Piece.Clock);
        var clock = editor.Frame(Piece.Clock);
        editor.Drag(Piece.Clock, clock, 0, -60, 40, display, false, false);
        var grown = editor.Frame(Piece.Clock);
        Check(grown.W > clock.W && Math.Abs(grown.Right - clock.Right) <= 1 && Math.Abs(grown.Y - clock.Y) <= 1, $"{clock} {grown}");
        foreach (var key in shown.Where(k => k != Piece.Clock && !clock.Intersects(before[k]) && grown.Intersects(before[k])))
            Check(editor.Frame(key) != before[key], $"{key} makes room: {before[key]} for {grown}");
        Check(shown.All(a => shown.All(b => a >= b || !editor.Frame(a).Intersects(editor.Frame(b)) || before[a].Intersects(before[b]))), "no new overlap");
        editor.Drag(Piece.Clock, clock, 0, -60, 40, display, false, true);
        Check(editor.Frame(Piece.Calendar) == before[Piece.Calendar], "Alt leaves neighbours alone");
        editor.Drag(Piece.Clock, clock, 0, 0, 0, display, false, false);
        Check(shown.All(k => editor.Frame(k) == before[k]), "exact reversal");
        editor.StopDrag();
        editor.End(false);
        Check(!editor.Custom && shown.All(k => kitty.Window(k).Frame == before[k]));

        editor.Begin();
        editor.StartDrag(Piece.Focus);
        editor.Drag(Piece.Focus, editor.Frame(Piece.Focus), null, -90, -70, display, false, true);
        editor.StopDrag();
        var moved = editor.Frame(Piece.Focus);
        editor.End(true);
        Wait(0.2);
        Settings.Load();
        Check(editor.Custom && kitty.Window(Piece.Focus).Frame == moved && Settings.Now.Profiles.Resolve(Displays.All)[Piece.Focus] == moved);
        Placed(kitty);
        Under(kitty, 0, "after editing");
        editor.Begin();
        editor.ResetPreview();
        editor.End(true);
        Check(!editor.Custom && shown.All(k => kitty.Window(k).Frame == before[k]), "reset");
    }

    private static void Pomodoro(Kitty kitty)
    {
        var view = kitty.Focus;
        List<bool> heard = [];
        var original = view.Finished;
        view.Finished = heard.Add;
        for (var i = 0; i < 3; i++) Check(new Rect(0, 0, view.ActualWidth, view.ActualHeight).Contains(view.Button(i)));
        var t = DateTime.UtcNow;
        view.Press(1, t);
        view.Update(t.AddSeconds(1505));
        Check(heard.SequenceEqual([true]) && view.Session is { Label: "Break", Running: true });
        view.Update(t.AddSeconds(1810));
        Check(heard.SequenceEqual([true, false]) && !view.Session.Running);
        for (var i = 0; i < 6; i++) view.Press(2, t);
        view.Press(0, t);
        Check(heard.Count == 2 && view.Session.Step == 0);
        view.Finished = original;
        Check(Chime.Bell([440], 0.1).Length > 1000);
        Chime.Play(true);
    }

    private static void SideDockOpens(Kitty kitty)
    {
        var dock = kitty.Dock;
        dock.Enable(false);
        var d = Displays.Primary;
        var t = DateTime.UtcNow;
        dock.Track(d, new(d.Frame.X + 1, d.Frame.MidY), t);
        Check(!dock.Visible);
        dock.Track(d, new(d.Frame.X + 1, d.Frame.MidY), t.AddSeconds(0.2));
        Check(dock.Visible && d.Work.Contains(dock.Window.Frame));
        dock.Track(d, new(dock.Window.Frame.MidX, dock.Window.Frame.Y + 85), t.AddSeconds(0.3));
        Wait(0.4);
        Screen("08-side-dock");
        dock.Track(d, new(d.Frame.MidX, d.Frame.MidY), t.AddSeconds(1.5));
        Check(!dock.Visible);
        dock.Enable(true);
    }

    /// <summary>Adds sample categories.</summary>
    private static TodoGroup Group(TodoList list)
    {
        var study = list.AddGroup("학교 공부")!;
        var moss = list.AddGroup("식물 관찰")!;
        list.AddGroup("수영");
        list.Add("과학사 책 읽기", null, study);
        list.Add("발표 자료 만들기", null, study);
        list.Add("이끼 사진 정리", null, moss)!.Done = DateTime.Now;
        list.Add("관찰 일지 쓰기", null, moss);
        return study;
    }

    private static void Tap(Tile tile, Rect at)
    {
        // Same path as a click without moving the real pointer.
        typeof(Tile).GetMethod("OnClick", System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.NonPublic)!
            .Invoke(tile, [new Point(at.X + at.Width / 2, at.Y + at.Height / 2)]);
    }

    private static void Categories(Kitty kitty)
    {
        var list = kitty.Daily;
        var general = kitty.Todos.Open.Count;
        var before = kitty.Frames;
        Check(!kitty.Window(Piece.Today).IsVisible, "today's list starts switched off");
        var toggles = kitty.MenuItems().OfType<MenuItem>().First(i => (string)i.Header == "위젯 켜고 끄기");
        toggles.Items.OfType<MenuItem>().First(i => (string)i.Header == "To do list").RaiseEvent(new(MenuItem.ClickEvent));
        Wait(0.5);
        Check(kitty.Window(Piece.Today).IsVisible && kitty.Window(Piece.Reminders).IsVisible, "both lists are visible");
        foreach (var k in Pieces.Kinds.Where(k => k != Piece.Today)) Check(kitty.Frames[k] == before[k], $"{k} stays in place");
        Placed(kitty);
        Screen("15-today-empty");
        var study = Group(list);
        for (var i = 0; i < 12; i++) list.Add($"예시 {i + 1}", null, study);
        kitty.Today.InvalidateVisual();
        Wait(0.4);
        Check(kitty.Today.Scrolls, "a long list scrolls");
        list.Items.RemoveAll(i => i.Title.StartsWith("예시"));
        kitty.Today.InvalidateVisual();
        Wait(0.3);
        var item = list.Today(DateTime.Today)[0].Items[0];
        Check(kitty.Today.Spot(item) is not null && kitty.Today.Spot(Part.Write) is not null, "check box and plus button");
        Tap(kitty.Today, kitty.Today.Spot(item)!.Value);
        Wait(0.3);
        Check(item.Done?.Date == DateTime.Today && kitty.Today.Spot(item) is not null, "checked on the widget and still shown");
        Check(File.ReadAllText(Store.At("today.json")).Contains("학교 공부") && !(File.Exists(Store.At("todo.json")) && File.ReadAllText(Store.At("todo.json")).Contains("학교 공부")), "saved apart from the general list");
        Tap(kitty.Today, kitty.Today.Spot(item)!.Value);
        Check(item.Done is null, "unchecked again");
        Days(kitty, study);
        kitty.OpenToday();
        Wait(0.6);
        Check(kitty.DailyWindow is { IsVisible: true }, "the window opens");
        kitty.DailyWindow!.Add("도서관 가기");
        Check(list.Items[^1] is { Title: "도서관 가기" } added && added.Group == study.Id, "added to that category");
        Check(kitty.Todos.Open.Count == general && !kitty.Todos.Grouped, "the general list is unchanged");
        Wait(0.4);
        Screen("15-today");
        CategorySheet(kitty);

        // Move an item to the general list and back through the real menus.
        var moving = list.Items[^1];
        Choose(kitty.DailyWindow, "도서관 가기 날짜와 분류", "‘일정’으로 옮기기");
        Check(kitty.Todos.Items.Contains(moving) && !list.Items.Contains(moving) && moving.Group is null, "moved to the general list");
        moving.Created = DateTime.Today.AddDays(-9);
        kitty.DailyWindow.Hide();
        kitty.OpenTodos();
        Wait(0.5);
        Screen("16-general");
        Choose(kitty.TodoWindow!, "도서관 가기 날짜와 옮기기", "‘To do list’로 옮기기");
        Check(!kitty.Todos.Items.Contains(moving) && list.Items.Contains(moving) && moving.Created.Date == DateTime.Today, "and back to today");
        Check(File.ReadAllText(Store.At("today.json")).Contains("도서관 가기") && !File.ReadAllText(Store.At("todo.json")).Contains("도서관 가기"), "both files are saved");
        kitty.TodoWindow!.Hide();
        kitty.Apply();
    }

    /// <summary>Writing in the widget, the arrows, the calendar and moving items to another day.</summary>
    private static void Days(Kitty kitty, TodoGroup study)
    {
        var list = kitty.Daily;
        var tile = kitty.Today;
        var composer = kitty.Composer;
        var day = DateTime.Today;
        var kept = list.Items.ToList();
        void Part(Part part)
        {
            Tap(tile, tile.Spot(part)!.Value);
            Wait(0.4);
        }
        static void Push(Button b) => b.RaiseEvent(new(System.Windows.Controls.Primitives.ButtonBase.ClickEvent));
        // A small widget has to scroll to an item first.
        bool Has(TodoItem item)
        {
            tile.Reveal(item);
            Wait(0.2);
            return tile.Spot(item) is not null;
        }

        // The plus button opens the text box, enters the text and closes the empty box.
        var corner = tile.Spot(DeskKitty.Part.Write);
        list.Items.Clear();
        kitty.Apply();
        Wait(0.3);
        Screen("15-today-nothing");
        Part(DeskKitty.Part.Write);
        Check(kitty.Writing && composer.Chosen == study && composer.ActualHeight == composer.Room, $"the text box opens: {composer.ActualHeight}");
        Check(kitty.DailyWindow is not { IsVisible: true } && tile.Spot(DeskKitty.Part.Write) == corner, "in the widget, and plus stays in place");
        Check(composer.Input.IsKeyboardFocused, "ready to type");
        Screen("15-today-writing");
        composer.Input.Text = " 단어 외우기 ";
        Part(DeskKitty.Part.Write);
        Check(list.Items is [{ Title: "단어 외우기" } written] && written.Group == study.Id && composer.Blank && kitty.Writing, "written, and ready for the next one");
        Press(composer, "수영");
        composer.Input.Text = "물안경 찾기";
        Part(DeskKitty.Part.Write);
        Check(list.Items.Count == 2 && list.GroupOf(list.Items[1])?.Name == "수영", "written into the chosen category");
        Check(File.ReadAllText(Store.At("today.json")).Contains("물안경 찾기"), "saved at once");
        for (var i = 0; i < 12; i++)
        {
            composer.Input.Text = $"이어 적기 {i}";
            Part(DeskKitty.Part.Write);
            Check(tile.Spot(list.Items[^1]) is not null, "the new item is scrolled into view");
        }
        Screen("15-today-written");
        Part(DeskKitty.Part.Write);
        Check(!kitty.Writing && !kitty.Window(Piece.Today).TakesKeyboard, "an empty box closes");
        Part(DeskKitty.Part.Write);
        composer.Input.Text = "적다 만 일";
        composer.Stop();
        Part(DeskKitty.Part.Write);
        Check(composer.Input.Text == "적다 만 일", "an unfinished text is kept");
        composer.Input.Clear();
        composer.Stop();

        // Earlier days show what was written on them.
        list.Items.Clear();
        list.Items.AddRange(kept);
        var late = list.Add("도서관 책 반납", null, study)!;
        var open = list.Add("새 화분 고르기", null, list.Groups[1])!;
        (late.Created, late.Done, open.Created) = (day.AddDays(-1).AddHours(10), DateTime.Now, day.AddDays(-1).AddHours(11));
        kitty.Apply();
        Wait(0.3);
        Check(!Has(late) && !Has(open) && Has(kept[0]) && Has(kept[^1]), "today only has its own items");
        Part(DeskKitty.Part.Next);
        Check(tile.Shown is null, "there is nothing after today");
        var arrow = tile.Spot(DeskKitty.Part.Previous);
        Part(DeskKitty.Part.Previous);
        Check(tile.Shown == day.AddDays(-1) && tile.Spot(DeskKitty.Part.Previous) == arrow && !tile.Scrolled, "the day before, from the top");
        Check(Has(late) && Has(open) && !Has(kept[0]) && tile.Spot(DeskKitty.Part.Write) is null, "with its items and no plus button");
        Screen("15-today-before");

        // The calendar chooses a day with one click.
        var asked = 0;
        void Answer(Action<DaySheet> steps) => OnDay = s => s.Dispatcher.BeginInvoke(DispatcherPriority.Background, () =>
        {
            asked++;
            Wait(0.4);
            try { steps(s); }
            finally { if (s.IsVisible) Push(s.Cancel); }
        });
        Answer(s =>
        {
            Check(s.Day(day.AddDays(-1)).IsKeyboardFocused && (string)s.Accept.Content == "오늘", "opens at the shown day");
            Check(s.Days.All(b => b.IsEnabled == (DateTime)b.Tag <= day), "later days cannot be chosen");
            Check(System.Windows.Automation.AutomationProperties.GetName(s.Day(day.AddDays(-1))).EndsWith("적은 일 있음"), "days with items are marked");
            var bounds = new Rect(0, 0, s.ActualWidth, s.ActualHeight);
            Check(bounds.Contains(s.Cancel.TransformToAncestor(s).TransformBounds(new(s.Cancel.RenderSize))), "everything fits");
            Screen("15-today-calendar");
            Press(s, "이전 달");
            Wait(0.2);
            Push(s.Days.First(b => ((DateTime)b.Tag).Day == 15));
        });
        Part(DeskKitty.Part.Date);
        Check(tile.Shown is { Day: 15 } far && far < day, $"chosen: {tile.Shown}");
        Answer(s => Push(s.Accept));
        Part(DeskKitty.Part.Date);
        Check(tile.Shown is null, "back to today");

        // The window follows the day, and an item moves from its menu.
        Part(DeskKitty.Part.Previous);
        kitty.OpenToday();
        Wait(0.5);
        Screen("15-today-before-window");
        Choose(kitty.DailyWindow!, "새 화분 고르기 날짜와 분류", "오늘로 옮기기");
        Check(open.Created.Date == day && tile.Shown == day.AddDays(-1) && !Has(open), "moved to today");
        Answer(s =>
        {
            if (s.Days.All(b => (DateTime)b.Tag != day.AddDays(-2))) Press(s, "이전 달");
            Push(s.Day(day.AddDays(-2)));
        });
        Choose(kitty.DailyWindow!, "도서관 책 반납 날짜와 분류", "날짜 옮기기…");
        Check(late.Created.Date == day.AddDays(-2) && late.Done is not null, "a finished item moves too");
        Check(asked == 3 && kitty.DailyWindow!.IsVisible, "three calendars");
        kitty.DailyWindow!.Add("오늘 새로 적은 일");
        Check(tile.Shown is null && list.Items[^1].Created.Date == day, "a new item goes back to today");
        OnDay = null;
        kitty.DailyWindow!.Hide();
        list.Items.Clear();
        list.Items.AddRange(kept);
        kitty.Apply();
        Wait(0.3);
    }

    /// <summary>Blank and repeated names, a chosen color, cancel and renaming.</summary>
    private static void CategorySheet(Kitty kitty)
    {
        var list = kitty.Daily;
        var window = kitty.DailyWindow!;
        static void Press(Button b) => b.RaiseEvent(new(System.Windows.Controls.Primitives.ButtonBase.ClickEvent));
        var shown = 0;
        void Answer(Action<GroupSheet> steps) => OnGroup = s => s.Dispatcher.BeginInvoke(DispatcherPriority.Background, () =>
        {
            shown++;
            Wait(0.4);
            try { steps(s); }
            finally { if (s.IsVisible) Press(s.Cancel); }
        });
        Answer(s =>
        {
            Check(s.Input.IsKeyboardFocusWithin && !s.Accept.IsEnabled && s.Tint == 0xc9b3ff, "starts empty with an unused color");
            Check(Math.Abs(s.CaretGap) < 2, $"the caret starts at the hint, {s.CaretGap:0.0}");
            Press(s.Accept);
            Check(s.IsVisible, "an empty name is refused");
            Screen("16-new-category");
            s.Input.Text = " 수영 ";
            Press(s.Accept);
            Check(s.IsVisible && !s.Accept.IsEnabled && s.Warning.Length > 0, "a repeated name is refused");
            Wait(0.2);
            Screen("16-new-category-repeated");
        });
        window.NewGroup();
        Check(list.Groups.Count == 3, "cancel adds nothing");
        Answer(s =>
        {
            s.Input.Text = "장보기";
            s.Input.CaretIndex = 3;
            s.Swatches[4].IsChecked = true;
            Check(s.Swatches.Count(w => w.IsChecked == true) == 1 && s.Accept.IsEnabled && s.Warning.Length == 0, "one color is chosen");
            Wait(0.2);
            Screen("16-new-category-typed");
            Press(s.Accept);
        });
        window.NewGroup();
        Check(list.Groups is [.., { Name: "장보기", Color: 0xffdf92 }] && list.Groups.Count == 4, "added with its color");
        var group = list.Groups[^1];
        Answer(s =>
        {
            Check(s.Input.Text == "장보기" && s.Tint == 0xffdf92 && s.Accept.IsEnabled, "shows the current name and color");
            s.Input.Text = "마트 가기";
            s.Swatches[6].IsChecked = true;
            Press(s.Accept);
        });
        Choose(window, "장보기 분류 설정", "이름과 색 바꾸기…");
        Wait(0.4);
        Check(group.Name == "마트 가기" && group.Color == 0xa9ecdd && File.ReadAllText(Store.At("today.json")).Contains("마트 가기"), "renamed and saved");
        Check(shown == 3 && window.IsVisible && window.Content is Decorator { Child.Opacity: 1 }, "the window is back to normal");
        OnGroup = null;
        list.RemoveGroup(group);
        window.Reload();
    }

    /// <summary>Pick any day for a new item and an existing one, by mouse and keyboard.</summary>
    private static void AnyDate(Kitty kitty)
    {
        const string calendar = "달력에서 고르기…";
        static void Push(Button b) => b.RaiseEvent(new(System.Windows.Controls.Primitives.ButtonBase.ClickEvent));
        var shown = 0;
        void Answer(Action<DaySheet> steps) => OnDay = s => s.Dispatcher.BeginInvoke(DispatcherPriority.Background, () =>
        {
            shown++;
            Wait(0.4);
            try { steps(s); }
            finally { if (s.IsVisible) Push(s.Cancel); }
        });
        void Touch(DaySheet s, Button button)
        {
            var spot = Pixel(button, button.ActualWidth / 2, button.ActualHeight / 2);
            if (At(spot) == s.Handle) { Click(spot); return; }
            Say($"  not checked: {ClassOf(At(spot))} covers the calendar");
            Push(button);
            Wait(0.2);
        }
        kitty.OpenTodos();
        Wait(0.5);
        var window = kitty.TodoWindow!;
        var today = DateTime.Today;
        var target = new DateTime(today.Year, today.Month, 15).AddMonths(1);
        Answer(s =>
        {
            Check(s.Month == $"{today.Year}년 {today.Month}월" && s.Day(today).IsKeyboardFocused, "starts at today");
            Check(s.Days.All(b => b.ActualWidth >= 40 && b.ActualHeight >= 36), "days are easy to click");
            var bounds = new Rect(0, 0, s.ActualWidth, s.ActualHeight);
            Check(bounds.Contains(s.Cancel.TransformToAncestor(s).TransformBounds(new(s.Cancel.RenderSize))), "everything fits");
            Screen("18-calendar");
            Press(s, "다음 달");
            Wait(0.2);
            Check(s.Month == $"{target.Year}년 {target.Month}월", "next month");
            Check(!s.Accept.IsEnabled, "nothing is chosen yet");
            Touch(s, s.Day(target));
            Check(s.IsVisible && s.Accept.IsEnabled && s.Summary.Contains("15일"), $"one day is chosen: {s.Summary}");
            Touch(s, s.Accept);
        });
        Choose(window, "새 일정 날짜", calendar);
        Check(System.Windows.Input.Keyboard.FocusedElement is TextBox && window.IsKeyboardFocusWithin, "typing continues after choosing");
        window.Add("치과 예약");
        var item = kitty.Todos.Items[^1];
        Check(item.Title == "치과 예약" && item.When == new Dates(target), $"the new item is due {item.When}");
        Check(File.ReadAllText(Store.At("todo.json")).Contains($"{target:yyyy-MM-dd}"), "the date is saved");

        Answer(s =>
        {
            Check(s.Month == $"{target.Year}년 {target.Month}월" && s.Day(target).IsKeyboardFocused, "opens at the current date");
            Push(s.Day(target.AddDays(1)));
            Push(s.Cancel);
        });
        Choose(window, "치과 예약 날짜와 옮기기", calendar);
        Check(item.When == new Dates(target), "cancel keeps the date");

        item.Title = "강릉 여행";
        window.Reload();
        Answer(s =>
        {
            Touch(s, s.Day(target.AddDays(2)));
            Touch(s, s.Day(target));
            Check(s.Summary.Contains("마지막 날"), "an earlier day starts again");
            Screen("18-calendar-chosen");
            Touch(s, s.Day(target.AddDays(2)));
            Check(s.IsVisible && s.Summary.EndsWith("3일간"), $"three days: {s.Summary}");
            Screen("18-calendar-range");
            Touch(s, s.Accept);
        });
        Choose(window, "강릉 여행 날짜와 옮기기", calendar);
        Check(item.When == new Dates(target, target.AddDays(2)), $"a period: {item.When}");
        Check(File.ReadAllText(Store.At("todo.json")).Contains($"{target.AddDays(2):yyyy-MM-dd}"), "the last day is saved");
        Wait(0.4);
        Screen("18-calendar-added");

        var later = target.AddMonths(1).AddDays(8);
        Answer(s =>
        {
            if (At(Middle(s)) == s.Handle)
            {
                foreach (byte key in new byte[] { 0x22, 0x27, 0x28 }) Key(key); // Page Down, Right, Down
                Check(s.IsVisible && s.Day(later).IsKeyboardFocused, "keys move through the calendar");
                foreach (byte key in new byte[] { 0x0D, 0x27, 0x0D, 0x0D }) Key(key); // Enter, Right, Enter, Enter
            }
            else
            {
                Press(s, "다음 달");
                foreach (var b in new[] { s.Day(later), s.Day(later.AddDays(1)), s.Accept }) Push(b);
            }
        });
        Choose(window, "강릉 여행 날짜와 옮기기", calendar);
        Check(item.When == new Dates(later, later.AddDays(1)), $"changed to {item.When}");
        Check(shown == 4 && window.IsVisible && window.Content is Decorator { Child.Opacity: 1 }, "the window is back to normal");
        OnDay = null;
        kitty.Todos.Items.Remove(item);
        window.Reload();
        window.Hide();
        kitty.Apply();
    }

    private static void Press(DependencyObject window, string button)
    {
        IEnumerable<Button> Buttons(DependencyObject from)
        {
            for (var i = 0; i < VisualTreeHelper.GetChildrenCount(from); i++)
            {
                var child = VisualTreeHelper.GetChild(from, i);
                if (child is Button b) yield return b;
                foreach (var inner in Buttons(child)) yield return inner;
            }
        }
        var found = Buttons(window).FirstOrDefault(b => b.IsVisible && System.Windows.Automation.AutomationProperties.GetName(b) == button);
        Check(found is not null, $"button {button}");
        found?.RaiseEvent(new(System.Windows.Controls.Primitives.ButtonBase.ClickEvent));
    }

    private static void Choose(DependencyObject window, string button, string item)
    {
        Press(window, button);
        Wait(0.3);
        var choice = Menu?.Items.OfType<MenuItem>().FirstOrDefault(i => (string)i.Header == item);
        Check(choice is not null, $"menu item {item}");
        choice?.RaiseEvent(new(MenuItem.ClickEvent));
        if (Menu is not null) Menu.IsOpen = false;
        Wait(0.4);
    }

    private static void CategoryHands(Kitty kitty, nint window)
    {
        var list = kitty.Daily;
        var study = list.Groups[0];
        for (var i = 0; i < 12; i++) list.Add($"예시 {i + 1}", null, list.Groups[2]);
        kitty.Today.InvalidateVisual();
        Native.SetWindowPos(window, 0, 60, 640, 700, 360, 0x40);
        Wait(0.5);
        var item = list.Today(DateTime.Today)[0].Items[0];
        Native.POINT Spot(object key)
        {
            var r = kitty.Today.Spot(key)!.Value;
            return Pixel(kitty.Today, r.X + r.Width / 2, r.Y + r.Height / 2);
        }
        if (At(Spot(item)) != kitty.Window(Piece.Today).Handle)
        {
            Say($"  not checked: {ClassOf(At(Spot(item)))} covers the widget");
            Check(ClassOf(At(Spot(item))) == "Windows.UI.Core.CoreWindow", "today's list can be clicked");
        }
        else
        {
            Click(Spot(item));
            Check(item.Done is not null, "a click checks the item");
            Check(kitty.DailyWindow is not { IsVisible: true }, "without opening the window");
            var before = kitty.Today.Spot(item);
            mouse_event(0x800, 0, 0, unchecked((uint)-120), 0);
            Wait(0.4);
            Check(kitty.Today.Spot(item) != before, "the wheel scrolls the card");
            mouse_event(0x800, 0, 0, 240, 0);
            Wait(0.4);
            Check(kitty.Today.Spot(item) == before, "and scrolls back");
            Click(Spot(Part.Write));
            Check(kitty.Writing && kitty.Composer.Input.IsKeyboardFocused, "plus takes the keyboard");
            Key(0x09); // Tab chooses the next category.
            Check(kitty.Composer.Chosen == study, "Tab chooses the category");
            Write("새 과제");
            Key(0x0D);
            Check(list.Items[^1].Title == "새 과제" && list.Items[^1].Group == study.Id, "typed into the chosen category");
            Write("다음 과제");
            Key(0x0D);
            Check(list.Items[^1].Title == "다음 과제" && kitty.Writing, "and the next one");
            Screen("17-today-typed");
            Under(kitty, 0, "while writing in the widget");
            Key(0x1B);
            Check(!kitty.Writing && Native.GetForegroundWindow() != kitty.Window(Piece.Today).Handle, "Esc gives the keyboard back");
            Click(Spot(Part.Write));
            Click(Middle(kitty.Window(Piece.Clock)));
            Say($"  a click on another widget: writing {kitty.Writing}");
            kitty.Composer.Stop();
            list.Items.RemoveAll(i => i.Title.StartsWith("예시"));
            kitty.Today.InvalidateVisual();
            Wait(0.3);
            Under(kitty, 0, "after using categories");
        }
        list.Items.Clear();
        list.Groups.Clear();
        Settings.Now.Today = false;
        kitty.Apply();
        Wait(0.3);
        Check(!kitty.Window(Piece.Today).IsVisible, "switched off again");
    }

    private static void MenusAndDialogs(Kitty kitty)
    {
        var menu = Menus.Open(kitty.MenuItems());
        Wait(0.3);
        menu.IsOpen = false;
        Wait(0.3);
        // Opening a menu from any item must not throw while building the lists.
        void Walk(ItemsControl c) { foreach (var i in c.Items.OfType<MenuItem>()) { Check(i.Header is string { Length: > 0 }); Walk(i); } }
        Walk(menu);

        kitty.OpenTodos();
        Wait(0.6);
        Check(kitty.TodoWindow!.IsVisible, "to-do window is visible");
        kitty.TodoWindow.Add("새로 추가한 일");
        Check(kitty.Todos.Open.Any(i => i.Title == "새로 추가한 일") && File.ReadAllText(Store.At("todo.json")).Contains("새로 추가한 일"));
        kitty.Todos.Items[1].Done = DateTime.Now;
        Wait(0.3);
        Screen("10-todo-done");
        kitty.TodoWindow.Hide();

        void Answer(bool accept, string? picture = null) => OnSheet = s => s.Dispatcher.BeginInvoke(DispatcherPriority.Background, () =>
        {
            Wait(0.5);
            if (picture is not null) Screen(picture);
            (accept ? s.Accept : s.Cancel ?? s.Accept).RaiseEvent(new(System.Windows.Controls.Primitives.ButtonBase.ClickEvent));
        });
        Answer(false, "11-confirm");
        Check(!Sheet.Confirm("‘여행 사진’을 휴지통으로 옮길까요?", "폴더와 안에 있는 파일이 함께 이동합니다.\n위치: 바탕 화면", "휴지통으로 이동", kitty.Window(Piece.Shelf).Frame));
        Answer(true);
        Check(Sheet.Confirm("확인", "내용", "이동"));
        Answer(true, "12-input");
        Check(Sheet.Ask("GitHub 잔디", "공개 기여 기록을 불러올 사용자 이름만 입력하세요. 비워 두면 연결을 해제합니다.", "octocat", _ => null) == "octocat");
        OnSheet = null;
        Check(File.ReadAllText(BugNotes.Create()).Contains("DeskKitty for Windows " + Program.Version));
    }

    [DllImport("user32.dll")] private static extern bool SetCursorPos(int x, int y);

    // Scaling

    /// <summary>Uses the same private request as the Settings app. Test build only.</summary>
    private static bool SetScale(int steps)
    {
        Native.GetDisplayConfigBufferSizes(2, out var paths, out var modes);
        var path = new byte[paths * 72];
        if (Native.QueryDisplayConfig(2, ref paths, path, ref modes, new byte[modes * 64], 0) != 0) return false;
        var packet = new byte[24];
        BitConverter.TryWriteBytes(packet.AsSpan(0), -4);
        BitConverter.TryWriteBytes(packet.AsSpan(4), 24);
        path.AsSpan(0, 12).CopyTo(packet.AsSpan(8));
        BitConverter.TryWriteBytes(packet.AsSpan(20), steps);
        return DisplayConfigSetDeviceInfo(packet) == 0;
    }

    [DllImport("user32.dll")] private static extern int DisplayConfigSetDeviceInfo(byte[] packet);

    private static void Scaling(Kitty kitty)
    {
        var before = Displays.Primary.Scale;
        if (!SetScale(2)) { Say("  scale cannot be changed on this machine"); return; }
        Wait(4, () => Displays.Primary.Scale > before);
        Wait(1.5);
        Say($"  scale {before} -> {Displays.Primary.Scale}, work {Displays.Primary.Work}");
        if (Displays.Primary.Scale <= before) return;
        Settings.Now.Terminal = Settings.Now.Garden = false;
        kitty.Apply();
        Wait(0.8);
        Placed(kitty);
        foreach (var key in Pieces.All.Where(Settings.Now.Shows)) Check(Displays.Primary.Work.Contains(kitty.Window(key).Frame));
        Screen("13-scaled");
        kitty.Editor.Begin();
        Wait(0.6);
        EditingOnTop(kitty);
        Screen("14-scaled-editing");
        kitty.Editor.End(false);
        SetScale(0);
        Wait(4, () => Displays.Primary.Scale == before);
        Wait(1);
        Placed(kitty);
    }

    // Pictures

    private static void Screen(string name)
    {
        var d = Displays.Primary;
        int w = (int)Math.Round(d.Frame.W * d.Scale), h = (int)Math.Round(d.Frame.H * d.Scale);
        using var bitmap = new System.Drawing.Bitmap(w, h);
        using (var g = System.Drawing.Graphics.FromImage(bitmap)) g.CopyFromScreen((int)d.Frame.X, (int)d.Frame.Y, 0, 0, new(w, h));
        bitmap.Save(Path.Combine(output, name + ".png"));
    }

    private static BitmapSource Render(FrameworkElement view, double scale)
    {
        var image = new RenderTargetBitmap((int)(view.ActualWidth * scale), (int)(view.ActualHeight * scale), 96 * scale, 96 * scale, PixelFormats.Pbgra32);
        image.Render(view);
        return image;
    }

    private static void Save(BitmapSource image, string name)
    {
        using var file = File.Create(Path.Combine(output, name + ".png"));
        var encoder = new PngBitmapEncoder { Frames = { BitmapFrame.Create(image) } };
        encoder.Save(file);
    }

    private static void Picture(FrameworkElement view, string name) => Save(Render(view, 2), name);

    /// <summary>Each widget with sample data on a neutral gradient, for the documentation.</summary>
    private static void Pictures()
    {
        Settings.Now.City = "서울";
        var day = new DateTime(2025, 4, 16);
        var clock = new ClockView();
        clock.Show(day.AddHours(9).AddMinutes(41), false);
        var load = new SystemLoad();
        const ulong gb = 1073741824;
        load.Show(24, 40, new(16 * gb, 7 * gb, 12 * gb, 24 * gb, false));
        var todos = new TodoList();
        for (var i = 0; i < Samples.Titles.Length; i++) todos.Add(Samples.Titles[i], i == 0 ? DateTime.Today : null)!.Created = day.AddMinutes(-i);
        var groups = new TodoList();
        Group(groups);
        ShelfEntry[] folders = [.. new[] { "여행 사진", "드로잉", "독서 노트" }.Select(n => new ShelfEntry(new(), n))];
        (string, string, FrameworkElement, double, double, int)[] items =
        [
            ("clock", "플립 시계", clock, 334, 173, 0), ("calendar", "달력", new CalendarTile { Day = day }, 344, 90, 1),
            ("weather", "날씨", new WeatherTile { Weather = Samples.Weather }, 230, 116, 2), ("todo", "일정", new TodoTile { List = todos }, 280, 160, 2),
            ("github", "GitHub 잔디", new GardenTile { Garden = Samples.Garden(day), Today = day }, 340, 146, 0),
            ("monitor", "시스템 모니터", new MonitorTile { Load = load }, 300, 150, 1),
            ("folders", "폴더 보관함", new ShelfView { Entries = folders }, 370, 96, 1), ("focus", "포모도로", new FocusView(), 320, 102, 1),
            ("today", "To do list", new TodayTile { List = groups }, 270, 218, 2),
        ];
        (int, int)[] tones = [(0x1c3350, 0x9ab596), (0x24395a, 0xa29dc8), (0x272846, 0xc08a7e)];
        var sheet = new DrawingVisual();
        const double w = 400, h = 240, step = 290;
        using (var g = sheet.RenderOpen())
        {
            g.DrawRectangle(Paint.Brush(0x11161f), null, new(0, 0, 3 * (w + 20) + 20, 3 * step + 10));
            for (var i = 0; i < items.Length; i++)
            {
                var (_, title, view, vw, vh, tone) = items[i];
                view.Width = vw;
                view.Height = vh;
                view.Measure(new(vw, vh));
                view.Arrange(new(0, 0, vw, vh));
                view.UpdateLayout();
                var x = 20 + i % 3 * (w + 20);
                var y = 20 + i / 3 * step;
                var fill = new LinearGradientBrush(((SolidColorBrush)Paint.Brush(tones[tone].Item1)).Color, ((SolidColorBrush)Paint.Brush(tones[tone].Item2)).Color, new Point(0, 1), new Point(1, 0));
                g.DrawRoundedRectangle(fill, null, new(x, y, w, h), 14, 14);
                g.DrawImage(Render(view, 3), new(x + (w - vw) / 2, y + (h - vh) / 2, vw, vh));
                g.Label(title, x + w / 2, y + h + 22, 17, FontWeights.SemiBold, align: TextAlignment.Center);
            }
        }
        var image = new RenderTargetBitmap((int)((3 * (w + 20) + 20) * 1.5), (int)((3 * step + 10) * 1.5), 144, 144, PixelFormats.Pbgra32);
        image.Render(sheet);
        Save(image, "gallery");

        var card = new TodayTile { List = groups, Width = 250, Height = 230 };
        card.Measure(new(250, 230));
        card.Arrange(new(0, 0, 250, 230));
        card.UpdateLayout();
        var scene = new DrawingVisual();
        using (var g = scene.RenderOpen())
        {
            g.DrawRectangle(new LinearGradientBrush(((SolidColorBrush)Paint.Brush(tones[0].Item1)).Color, ((SolidColorBrush)Paint.Brush(tones[0].Item2)).Color, new Point(0, 1), new Point(1, 0)), null, new(0, 0, 330, 290));
            g.DrawImage(Render(card, 3), new(40, 30, 250, 230));
        }
        var shot = new RenderTargetBitmap(990, 870, 288, 288, PixelFormats.Pbgra32);
        shot.Render(scene);
        Save(shot, "categories");

        // Sizes and states that are easy to break: smallest cards, long text, weather symbols, tray icons.
        var states = new DrawingVisual();
        using (var g = states.RenderOpen())
        {
            g.DrawRectangle(Paint.Brush(0x35506a), null, new(0, 0, 1600, 760));
            var codes = new[] { 0, 1, 3, 45, 51, 61, 71, 95 };
            for (var i = 0; i < codes.Length; i++)
                foreach (var night in new[] { false, true })
                    g.Weather(new Conditions(1, codes[i], !night, 1, 1).Style.Sky, !night, 40 + i * 60, night ? 90 : 35, 40);
            g.DrawImage(Tray.Picture(64, Paint.White), new(540, 20, 32, 32));
            g.DrawImage(Tray.Picture(64, 0x202020), new(590, 20, 32, 32));
            g.DrawImage(Tray.Picture(128, Paint.White), new(640, 10, 96, 96));
            var stress = new TodoList();
            stress.Add("다음 주까지 준비할 내용과 일정을 아주 길게 정리해서 적어 둔 할 일", DateTime.Today.AddDays(-3));
            stress.Add("짧은 일", DateTime.Today.AddDays(1));
            stress.Add("겨울 여행 준비", null)!.When = new(new(DateTime.Today.Year, 12, 30), new(DateTime.Today.Year + 1, 1, 2));
            var x = 20.0;
            void Add(FrameworkElement v, double vw, double vh, double y)
            {
                v.Width = vw;
                v.Height = vh;
                v.Measure(new(vw, vh));
                v.Arrange(new(0, 0, vw, vh));
                v.UpdateLayout();
                g.DrawImage(Render(v, 2), new(x, y, vw, vh));
                x += vw + 14;
            }
            Add(new CalendarTile { Day = day }, 146, 60, 130);
            Add(new WeatherTile { Weather = new(-12.4, 71, false, -3, -14) }, 122, 62, 130);
            Add(new MonitorTile { Load = load }, 146, 98, 130);
            Add(new GardenTile { Garden = Samples.Garden(day), Today = day }, 218, 98, 130);
            Add(new FocusView(), 200, 64, 130);
            Add(new WeatherTile(), 188, 94, 130);
            x = 20;
            Add(new TodoTile { List = stress }, 184, 124, 250);
            Add(new TodoTile { List = stress }, 146, 121, 250);
            Add(new TodoTile(), 184, 124, 250);
            Add(new TodoTile { List = stress, Mode = 1 }, 184, 124, 250);
            Add(new TodoTile { List = stress }, 164, 82, 250);
            Add(new GardenTile(), 250, 138, 250);
            var grouped = new TodoList();
            Group(grouped);
            grouped.Add("분류 없는 일");
            x = 1230;
            Add(new TodayTile { List = grouped }, 240, 290, 130);
            var writing = new TodayView { Writing = true };
            writing.Tile.List = grouped;
            writing.Update();
            writing.Composer.Choose(grouped.Groups[1]);
            writing.Composer.Input.Text = "물 주기";
            var tight = new TodoList();
            tight.Add("다음 주까지 준비할 내용과 일정을 길게 적어 둔 할 일", DateTime.Today.AddDays(-3), tight.AddGroup("아주 긴 분류 이름을 붙인 경우의 모습"));
            x = 1230;
            Add(new TodayTile { List = tight }, 160, 121, 435);
            Add(new TodayTile(), 160, 121, 435);
            x = 1230;
            tight.Groups.Clear();
            Add(new TodayTile { List = tight }, 160, 121, 570);
            Add(writing, 184, 176, 570);
            x = 20;
            Add(new ShelfView { Entries = folders, Horizontal = false }, 240, 216, 410);
            Add(new ShelfView(), 252, 96, 410);
            foreach (var digits in new[] { (0, 23), (15, 48), (6, 7) })
            {
                var c = new ClockView();
                c.Show(day.AddHours(digits.Item1).AddMinutes(digits.Item2), false);
                Add(c, 209, 108, 410);
            }
        }
        var all = new RenderTargetBitmap(2400, 1140, 144, 144, PixelFormats.Pbgra32);
        all.Render(states);
        Save(all, "states");
    }
}

internal static class Samples
{
    public static readonly string[] Titles = ["도서관에 책 반납하기", "작은 화분에 물 주기", "자전거 타이어 점검", "전시회 입장권 예매", "새 원두 주문하기", "산책 코스 찾아보기"];
    public static readonly Conditions Weather = new(21.2, 2, true, 24, 14);

    public static Garden Garden(DateTime? today = null)
    {
        var random = new Random(7);
        var g = new Garden();
        for (var i = 0; i < 370; i++)
        {
            var n = Math.Max(0, random.Next(-3, 14));
            g.Days[Core.Garden.Key((today ?? DateTime.Today).AddDays(-i))] = new(i == 0 ? 4 : n == 0 ? 0 : Math.Min(4, 1 + n / 4), i == 0 ? 12 : n);
        }
        return g;
    }
}
