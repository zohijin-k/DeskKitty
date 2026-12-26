using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;
using DeskKitty.Core;
using Microsoft.Win32;

namespace DeskKitty;

/// <summary>Menu building shared by the tray icon and the widgets.</summary>
internal static class Menus
{
    public static MenuItem Item(string text, Action action, bool check = false, bool enabled = true)
    {
        var item = new MenuItem { Header = text, IsChecked = check, IsEnabled = enabled };
        // Let the menu close first so that dialogs receive the keyboard focus.
        item.Click += (_, _) => item.Dispatcher.BeginInvoke(DispatcherPriority.Background, action);
        return item;
    }

    public static MenuItem Title(string text) => new() { Header = text, IsEnabled = false, FontWeight = FontWeights.SemiBold };

    public static MenuItem Group(string text, params IEnumerable<object?> items)
    {
        var group = new MenuItem { Header = text };
        foreach (var i in items) if (i is not null) group.Items.Add(i);
        return group;
    }

    public static Separator Line() => new();

    private static WidgetWindow? anchor;

    public static ContextMenu Open(params IEnumerable<object?> items)
    {
        var menu = new ContextMenu { Placement = PlacementMode.MousePoint };
        foreach (var i in items) if (i is not null) menu.Items.Add(i);
#if DESKKITTY_TESTS
        Checks.Suite.Menu = menu;
#endif
        // A menu needs an active window of its own application, or a click elsewhere does not close it.
        // Activating the menu's popup itself makes WPF drop the keyboard focus and close the menu.
        if (anchor is null)
        {
            anchor = new("DeskKitty 메뉴", null, Level.Normal, true);
            anchor.Deactivated += (_, _) => { if (anchor.Tag is ContextMenu open) open.IsOpen = false; };
        }
        anchor.Place(new(Displays.Primary.Frame.X, Displays.Primary.Frame.Y, 1, 1));
        anchor.Tag = null;
        anchor.Show();
        Native.SetForegroundWindow(anchor.Handle);
        menu.Closed += (_, _) => { if (anchor.Tag == menu) { anchor.Tag = null; anchor.Hide(); } };
        menu.IsOpen = true;
        anchor.Tag = menu;
        return menu;
    }
}

/// <summary>
/// Shows the file and folder dialogs of Windows. Without an owner they open in the top left corner
/// or behind another application, because widgets are never active windows.
/// </summary>
internal static class Picker
{
    private static WidgetWindow? owner;

    /// <summary>The open dialog, or 0.</summary>
    public static nint Dialog => owner is null ? 0
        : Native.GetWindow(owner.Handle, 6) is var h && h != owner.Handle && Native.IsWindowVisible(h) ? h : 0; // GW_ENABLEDPOPUP

    /// <summary>Returns true when something was chosen. Only one dialog is open at a time.</summary>
    public static bool Show(CommonDialog dialog)
    {
        if (owner is not null)
        {
            if (Dialog is not 0 and var open) Native.SetForegroundWindow(open);
            return false;
        }
        Displays.Cursor(out var screen);
        var area = screen.Work;
        // A dialog stays above its owner, so a topmost owner keeps it above every application.
        owner = new("DeskKitty 선택 창", null, Level.Top, true) { Transient = true };
        owner.Place(new(area.MidX, area.MidY, 1, 1));
        // Windows remembers the last position of the dialog, so it is centered after it opens.
        var watch = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(15) };
        watch.Tick += (_, _) =>
        {
            if (Dialog is not (not 0 and var open)) return;
            watch.Stop();
            Center(open, screen);
        };
        try
        {
            owner.Show();
            Native.SetForegroundWindow(owner.Handle);
            watch.Start();
            return dialog.ShowDialog(owner) == true;
        }
        finally
        {
            watch.Stop();
            var used = owner;
            owner = null;
            used.Close();
        }
    }

    private static void Center(nint dialog, DisplayInfo screen)
    {
        if (!Native.GetWindowRect(dialog, out var r)) return;
        var (x, y, w, h) = screen.ToPixels(screen.Work);
        int wide = Math.Min(r.Right - r.Left, w), tall = Math.Min(r.Bottom - r.Top, h);
        Native.SetWindowPos(dialog, Native.HWND_TOPMOST, x + (w - wide) / 2, y + (h - tall) / 2, wide, tall, Native.SWP_NOOWNERZORDER);
        Native.SetForegroundWindow(dialog);
    }
}

/// <summary>Dark rounded background for windows with real controls.</summary>
internal sealed class Backdrop : Decorator
{
    public double Radius { get; init; } = 17;
    public double Strength { get; set; } = 0.62;
    protected override void OnRender(DrawingContext g) => g.Card(new(0, 0, ActualWidth, ActualHeight), Radius, Strength);
}

internal sealed class IconButton : Button
{
    private readonly System.Windows.Shapes.Path shape = new()
    {
        Stroke = Paint.Brush(Paint.White, 0.86), StrokeThickness = 1.8, StrokeStartLineCap = PenLineCap.Round,
        StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round,
    };

    public IconButton(Geometry icon, string name, Action action, double size = 17)
    {
        SetResourceReference(StyleProperty, typeof(Button)); // Implicit styles skip derived types.
        Content = new Viewbox { Width = size, Height = size, Child = new Canvas { Width = 24, Height = 24, Children = { shape } } };
        Background = Brushes.Transparent;
        Padding = new(0);
        Width = Height = 28;
        MinHeight = 28;
        Focusable = false;
        Set(icon, name);
        Click += (_, _) => action();
    }

    public void Set(Geometry icon, string name, bool filled = false)
    {
        shape.Data = icon;
        shape.Fill = filled ? shape.Stroke : null;
        shape.StrokeThickness = filled ? 0 : 1.8;
        ToolTip = name;
        AutomationProperties.SetName(this, name);
    }
}

/// <summary>A small modal dialog. Dangerous actions never have the initial focus.</summary>
internal sealed class Sheet : WidgetWindow
{
    private readonly StackPanel body = new() { Margin = new(20, 18, 20, 18) };
    private readonly TextBox? input;
    private readonly TextBlock text;
    private bool accepted;
    public Button Accept { get; }
    public Button? Cancel { get; }

    private Sheet(string title, string message, string accept, string? cancel, string? value, bool danger)
        : base(title, null, Level.Top, true)
    {
        Transient = true;
        Width = 340;
        body.Children.Add(new TextBlock
        {
            Text = title, FontSize = 16, FontWeight = FontWeights.SemiBold, Foreground = Brushes.White, TextTrimming = TextTrimming.CharacterEllipsis,
        });
        text = new() { Text = message, FontSize = 13, Foreground = Paint.Brush(Paint.White, 0.85), TextWrapping = TextWrapping.Wrap, Margin = new(0, 8, 0, 0), LineHeight = 19 };
        body.Children.Add(text);
        if (value is not null)
        {
            input = new() { Text = value, Margin = new(0, 12, 0, 0), FontSize = 14, MaxLength = 100 };
            body.Children.Add(input);
        }
        var row = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new(0, 18, 0, 0) };
        if (cancel is not null)
        {
            Cancel = new() { Content = cancel, MinWidth = 76, Margin = new(0, 0, 8, 0) };
            Cancel.Click += (_, _) => Close();
            row.Children.Add(Cancel);
        }
        Accept = new() { Content = accept, MinWidth = 76, Background = danger ? Paint.Brush(0xffada3) : Paint.Brush(0x78d5ff, 0.32) };
        if (danger) Accept.Foreground = Paint.Brush(0x531c19);
        Accept.Click += (_, _) => Confirm();
        row.Children.Add(Accept);
        body.Children.Add(row);
        Content = new Backdrop { Radius = 16, Strength = 0.97, Child = body };
        MouseLeftButtonDown += (_, _) => DragMove();
        PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape) Close();
            else if (e.Key == Key.Enter && input is not null) Confirm();
            else return;
            e.Handled = true;
        };
        Loaded += (_, _) =>
        {
            Native.SetForegroundWindow(Handle);
            Activate();
            if (input is not null) { input.Focus(); input.SelectAll(); }
            else (danger && Cancel is not null ? Cancel : Accept).Focus();
        };
    }

    /// <summary>Return an error message to keep the dialog open.</summary>
    private Func<string, string?>? validate;

    private void Confirm()
    {
        if (validate?.Invoke(input?.Text.Trim() ?? "") is { } error)
        {
            text.Text = error;
            text.Foreground = Paint.Brush(0xffb6a2);
            Fit();
            return;
        }
        accepted = true;
        Close();
    }

    private Box? anchor;

    private void Fit()
    {
        var content = (UIElement)Content;
        content.Measure(new(340, 900));
        var h = Math.Ceiling(content.DesiredSize.Height);
        DisplayInfo screen;
        if (anchor is null) Displays.Cursor(out screen); else screen = Displays.For(anchor.Value);
        var area = screen.Work.Inset(12);
        var x = anchor is { } a ? a.MidX - 170 : area.MidX - 170;
        var y = anchor is { } b ? (b.Y - 12 - h >= area.Y ? b.Y - 12 - h : b.Bottom + 12) : area.MidY - h / 2;
        Place(new(Math.Clamp(x, area.X, Math.Max(area.X, area.Right - 340)), Math.Clamp(y, area.Y, Math.Max(area.Y, area.Bottom - h)), 340, h));
    }

    private bool Run()
    {
        ClearValue(WidthProperty);
        Fit();
        Loaded += (_, _) => Place(Frame);
#if DESKKITTY_TESTS
        Checks.Suite.OnSheet?.Invoke(this);
#endif
        ShowDialog();
        return accepted;
    }

    public static void Notice(string title, string message) => new Sheet(title, message, "확인", null, null, false).Run();

    public static bool Confirm(string title, string message, string accept, Box? anchor = null) =>
        new Sheet(title, message, accept, "취소", null, true) { anchor = anchor }.Run();

    public static string? Ask(string title, string message, string value, Func<string, string?> validate)
    {
        var sheet = new Sheet(title, message, "저장", "취소", value, false) { validate = validate };
        return sheet.Run() ? sheet.input!.Text.Trim() : null;
    }
}
