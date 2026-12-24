using System;
using System.ComponentModel;
using System.IO;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>A command box on the desktop. It runs only what the user submits.</summary>
internal sealed class TerminalView : Decorator
{
    private const int Blue = 0x78d5ff;
    private readonly DockPanel layout = new() { LastChildFill = true };
    private readonly TextBox input = new()
    {
        AcceptsReturn = true, TextWrapping = TextWrapping.Wrap, FontFamily = Paint.Mono, Background = Brushes.Transparent, Padding = new(0),
        VerticalScrollBarVisibility = ScrollBarVisibility.Auto, FontSize = 12.5, MaxLength = 65536,
    };
    private readonly RichTextBox log = new()
    {
        IsReadOnly = true, FontFamily = Paint.Mono, FontSize = 12.5, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, IsTabStop = false,
    };
    private readonly Paragraph lines = new() { Margin = new(0) };
    private readonly TextBlock title = Note(12, FontWeights.SemiBold), status = Note(11, FontWeights.Medium), hint = Note(11, FontWeights.Medium);
    private readonly TextBlock placeholder = Note(12.5, FontWeights.Normal);
    private readonly Ellipse light = new() { Width = 6, Height = 6, Margin = new(0, 0, 7, 0), VerticalAlignment = VerticalAlignment.Center };
    private readonly IconButton launch, add, reset, erase, zoom, close, run;
    private readonly Grid prompt = new() { Margin = new(16, 8, 8, 4) };
    private readonly WidgetWindow window;
    private CommandJob? job;
    private int length;
    private string directory = Shell.Home;

    public bool Expanded { get; private set; }
    public bool Busy => job is not null;
    public Box Compact { get; private set; } = new(0, 0, 380, 178);
    public WidgetWindow Window => window;
    public Action Adding { get; init; } = () => { };
    public Action Closing { get; init; } = () => { };

    private static TextBlock Note(double size, FontWeight weight) => new()
    {
        FontSize = size, FontWeight = weight, Foreground = Paint.Brush(Paint.White, 0.76), TextTrimming = TextTrimming.CharacterEllipsis,
        VerticalAlignment = VerticalAlignment.Center,
    };

    public static string StartFolder => Directory.Exists(Settings.Now.TerminalHome) ? Settings.Now.TerminalHome : Shell.Home;

    public TerminalView(string name, Action menu)
    {
        launch = new(Icon.Prompt, "현재 폴더에서 터미널 열기", OpenTerminal);
        add = new(Icon.Plus, "새 터미널 창  Ctrl+N", () => Adding());
        close = new(Icon.Cross, "이 터미널 닫기  Ctrl+W", () => Closing(), 15) { Visibility = Visibility.Collapsed };
        reset = new(Icon.Refresh, "시작 경로로 돌아가기", () => UseStartFolder(true));
        erase = new(Icon.Eraser, "출력 지우기  Ctrl+L", Clear);
        zoom = new(Icon.Expand, "", Toggle, 15);
        run = new(Icon.Enter, "", () => { if (Busy) Stop(); else Execute(); });

        var header = new DockPanel { Height = 38, Margin = new(9, 0, 9, 0) };
        foreach (var b in new[] { close, zoom, erase, reset, add }) { DockPanel.SetDock(b, Dock.Right); header.Children.Add(b); }
        header.Children.Add(launch);
        title.FontFamily = Paint.Mono;
        title.Foreground = Brushes.White;
        title.Margin = new(6, 0, 6, 0);
        header.Children.Add(title);

        var footer = new DockPanel { Height = 26, Margin = new(16, 0, 16, 5) };
        DockPanel.SetDock(hint, Dock.Right);
        footer.Children.Add(hint);
        footer.Children.Add(light);
        footer.Children.Add(status);

        prompt.ColumnDefinitions.Add(new() { Width = new(19) });
        prompt.ColumnDefinitions.Add(new());
        prompt.ColumnDefinitions.Add(new() { Width = GridLength.Auto });
        prompt.Children.Add(new TextBlock { Text = "❯", Foreground = Paint.Brush(Blue), FontSize = 13, FontWeight = FontWeights.Bold, FontFamily = Paint.Mono });
        placeholder.Text = "명령어 입력";
        placeholder.FontFamily = Paint.Mono;
        placeholder.IsHitTestVisible = false;
        placeholder.VerticalAlignment = VerticalAlignment.Top;
        placeholder.Margin = new(2, 0, 0, 0);
        run.VerticalAlignment = VerticalAlignment.Top;
        run.Margin = new(4, -6, 0, 0);
        foreach (var (element, column) in new (UIElement, int)[] { (input, 1), (placeholder, 1), (run, 2) })
        {
            Grid.SetColumn(element, column);
            prompt.Children.Add(element);
        }

        log.Document = new(lines) { PagePadding = new(0), FontFamily = Paint.Mono, FontSize = 12.5, TextAlignment = TextAlignment.Left };
        log.Margin = new(16, 8, 8, 0);
        var rule = new Border { Height = 0.8, Background = Paint.Brush(Paint.White, 0.22), Margin = new(15, 0, 15, 0) };
        DockPanel.SetDock(header, Dock.Top);
        DockPanel.SetDock(rule, Dock.Top);
        DockPanel.SetDock(footer, Dock.Bottom);
        foreach (var e in new UIElement[] { header, rule, footer, prompt, log }) layout.Children.Add(e);
        var back = new Backdrop { Child = layout };
        Child = back;

        AutomationProperties.SetName(input, "명령어 입력");
        AutomationProperties.SetName(log, "실행 결과");
        input.TextChanged += (_, _) => placeholder.Visibility = input.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
        input.PreviewKeyDown += InputKey;
        PreviewKeyDown += PanelKey;
        SizeChanged += (_, _) => Arrange();
        MouseLeftButtonDown += (_, _) => Focus(true);
        header.MouseRightButtonUp += (_, e) => { e.Handled = true; menu(); };
        footer.MouseRightButtonUp += (_, e) => { e.Handled = true; menu(); };

        directory = StartFolder;
        window = new(name, this, focusable: true);
        window.Activated += (_, _) => Desk.Lift(window.Handle); // Terminals may overlap on a small screen.
        Update();
        Arrange();
    }

    /// <summary>The input method handles Enter first while a Korean syllable is being composed.</summary>
    private void InputKey(object sender, KeyEventArgs e)
    {
        if (e.Key != Key.Enter) return;
        var modifiers = Keyboard.Modifiers;
        if (modifiers == ModifierKeys.Shift) return;
        e.Handled = true;
        if (e.IsRepeat) return;
        if (modifiers == ModifierKeys.Control) Toggle();
        else if (modifiers == ModifierKeys.None) Execute();
    }

    private void PanelKey(object sender, KeyEventArgs e)
    {
        var control = Keyboard.Modifiers == ModifierKeys.Control;
        if (e.Key == Key.Escape && Expanded) Collapse();
        else if (control && e.Key == Key.L) Clear();
        else if (control && e.Key == Key.N) { if (!e.IsRepeat) Adding(); }
        else if (control && e.Key == Key.W) { if (!e.IsRepeat) Closing(); }
        else if (control && e.Key == Key.C && Busy && input.SelectionLength == 0 && log.Selection.IsEmpty) Stop();
        else return;
        e.Handled = true;
    }

    /// <summary>The only terminal cannot be closed, and there is a limit to how many can be opened.</summary>
    public void SetPeers(bool several, bool full)
    {
        close.Visibility = several ? Visibility.Visible : Visibility.Collapsed;
        add.IsEnabled = !full;
        add.ToolTip = full ? $"터미널은 {Pieces.Terminals.Length}개까지 열 수 있습니다" : "새 터미널 창  Ctrl+N";
    }

    private static string Short(string path) =>
        path.Equals(Shell.Home, StringComparison.OrdinalIgnoreCase) ? "~"
        : path.StartsWith(Shell.Home + "\\", StringComparison.OrdinalIgnoreCase) ? "~" + path[Shell.Home.Length..] : path;

    private void Update()
    {
        title.Text = Short(directory);
        title.ToolTip = directory;
        reset.IsEnabled = !Busy;
        light.Fill = Busy ? Paint.Brush(0xffcb8a) : Paint.Brush(Paint.White, 0.63);
        zoom.Set(Expanded ? Icon.Collapse : Icon.Expand, Expanded ? "접기  Esc" : "크게 펼치기  Ctrl+Enter");
        run.Set(Busy ? Icon.Stop : Icon.Enter, Busy ? "중지  Ctrl+C" : "실행  Enter", Busy);
        hint.Text = Busy ? "Ctrl+C  중지" : "Shift+Enter  줄바꿈     Enter  실행";
        if (!Busy && status.Text.Length == 0) status.Text = CommandJob.Name;
    }

    private void Arrange()
    {
        // The prompt sits at the top until there is output, then moves below it.
        var empty = length == 0;
        log.Visibility = empty ? Visibility.Hidden : Visibility.Visible;
        DockPanel.SetDock(prompt, empty ? Dock.Top : Dock.Bottom);
        var room = Math.Max(24, ActualHeight - 78);
        input.MaxHeight = Math.Max(18, empty ? room : room * 0.55);
        hint.Visibility = ActualWidth is > 0 and < 330 ? Visibility.Collapsed : Visibility.Visible;
    }

    public void Place(Box box)
    {
        Compact = box;
        window.Place(Expanded ? Large() : box);
    }

    private Box Large()
    {
        var f = Displays.For(Compact).Work.Inset(22);
        var w = Math.Min(f.W, Math.Max(840, Compact.W));
        var h = Math.Min(f.H, Math.Max(510, Compact.H));
        return new(Math.Round(f.MidX - w / 2), Math.Round(f.MidY - h / 2), w, h);
    }

    public void Focus(bool activate)
    {
        if (activate) window.Activate();
        input.Focus();
    }

    public void Toggle()
    {
        if (Expanded) { Collapse(); return; }
        Expanded = true;
        ((Backdrop)Child).Strength = 0.93;
        window.Level = Level.Normal;
        window.Place(Large());
        window.Raise();
        Refresh();
        Focus(true);
    }

    public void Collapse()
    {
        if (!Expanded) return;
        Expanded = false;
        ((Backdrop)Child).Strength = 0.62;
        window.Place(Compact);
        window.Level = Level.Desk;
        Refresh();
    }

    private void Refresh()
    {
        Child.InvalidateVisual();
        Update();
        Arrange();
        input.ScrollToLine(Math.Max(0, input.GetLineIndexFromCharacterIndex(input.CaretIndex)));
    }

    /// <summary>A new start folder affects future commands only.</summary>
    public void UseStartFolder(bool focus = false)
    {
        if (Busy) return;
        directory = StartFolder;
        status.Text = CommandJob.Name;
        Update();
        if (focus) Focus(true);
    }

    private void OpenTerminal()
    {
        var alias = System.IO.Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Microsoft\WindowsApps\wt.exe");
        // A trailing backslash would escape the closing quote.
        if (File.Exists(alias) && Shell.Open(alias, $"-d \"{directory.TrimEnd('\\')}{(directory.EndsWith('\\') ? "\\\\" : "")}\"")) return;
        Shell.Open(CommandJob.Executable, "-NoLogo", directory);
    }

    public void Append(string text, int tint = Paint.White)
    {
        lines.Inlines.Add(new Run(text) { Foreground = Paint.Brush(tint) });
        length += text.Length;
        while (length > 100_000 && lines.Inlines.Count > 1 && lines.Inlines.FirstInline is Run first)
        {
            length -= first.Text.Length;
            lines.Inlines.Remove(first);
        }
        Arrange();
        log.ScrollToEnd();
    }

    public string LogText => new TextRange(log.Document.ContentStart, log.Document.ContentEnd).Text;
    public string StatusText => status.Text;
    public string CurrentFolder => directory;
    public string Draft { get => input.Text; set => input.Text = value; }

    public void Clear()
    {
        lines.Inlines.Clear();
        length = 0;
        Arrange();
        Focus(false);
    }

    public void Stop() => job?.Stop();

    public void Execute(string? executable = null)
    {
        if (Busy) return;
        var code = input.Text;
        var trimmed = code.Trim();
        if (trimmed.Length == 0) { Focus(false); return; }
        input.IsUndoEnabled = false;
        input.Clear();
        input.IsUndoEnabled = true;
        if (trimmed is "clear" or "cls") { Clear(); return; }
        Append("❯ ", Blue);
        Append(code.Replace("\r\n", "\n") + "\n");
        var next = new CommandJob { Output = t => Append(t) };
        next.Finished = (result, folder, cancelled) =>
        {
            job = null;
            if (folder is not null && Directory.Exists(folder)) directory = folder;
            if (lines.Inlines.LastInline is Run { Text: var last } && !last.EndsWith('\n')) Append("\n");
            status.Text = cancelled ? "중지됨" : result == 0 ? CommandJob.Name : $"exit {result}";
            Update();
        };
        try
        {
            next.Start(code, directory, executable);
            job = next;
            status.Text = CommandJob.Name + " · 실행 중";
        }
        catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException)
        {
            status.Text = "실행 실패";
            Append(e.Message + "\n", 0xffb6a2);
            if (!Directory.Exists(directory)) directory = StartFolder;
        }
        Update();
        Focus(false);
    }
}
