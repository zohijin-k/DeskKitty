using System;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>Asks for the name and the color of a category on top of the to-do window.</summary>
internal sealed class GroupSheet : WidgetWindow
{
    private const double Wide = 360, Tall = 248;
    private readonly Func<string, string?> problem;
    private readonly TextBlock hint = new() { Text = "예: 학교 공부, 운동, 장보기", FontSize = 15, Foreground = Paint.Brush(Paint.White, 0.45), IsHitTestVisible = false, VerticalAlignment = VerticalAlignment.Center, Margin = new(16, 0, 16, 0) };
    private readonly TextBlock warning = new() { FontSize = 12, FontWeight = FontWeights.Medium, Foreground = Paint.Brush(0xffb6a2), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center };
    private readonly Border box = new() { Height = 48, CornerRadius = new(12), BorderThickness = new(1.5), Background = Paint.Brush(0x131424, 0.3), Cursor = Cursors.IBeam };
    private bool accepted;

    /// <summary>The text box template applies its padding twice, so this lines up with the hint.</summary>
    public TextBox Input { get; } = new() { FontSize = 15, FontWeight = FontWeights.SemiBold, Background = Brushes.Transparent, Padding = new(7, 0, 7, 0), MaxLength = TodoList.GroupNameLength, VerticalAlignment = VerticalAlignment.Center };
    public CatSwatch[] Swatches { get; }
    public Button Accept { get; }
    public Button Cancel { get; }
    public string Warning => warning.Text;
    public int Tint { get; private set; }
    /// <summary>How far the caret of an empty box is from the start of the hint.</summary>
    public double CaretGap => Input.TranslatePoint(Input.GetRectFromCharacterIndex(0).TopLeft, hint).X;

    /// <param name="problem">Explains why a name cannot be used.</param>
    private GroupSheet(string title, string accept, string name, int tint, Func<string, string?> problem) : base(title, null, Level.Top, true)
    {
        this.problem = problem;
        Transient = true;
        var heading = new Grid { Height = 24, Margin = new(0, 0, 0, 8), Background = Brushes.Transparent };
        heading.Children.Add(new TextBlock { Text = title, FontSize = 17, FontWeight = FontWeights.Bold, Foreground = Brushes.White, VerticalAlignment = VerticalAlignment.Center });
        AutomationProperties.SetLiveSetting(warning, AutomationLiveSetting.Assertive);
        heading.Children.Add(warning);
        heading.MouseLeftButtonDown += (_, _) => DragMove();

        AutomationProperties.SetName(Input, "분류 이름");
        box.Child = new Grid { Children = { hint, Input } };
        box.MouseLeftButtonDown += (_, _) => Input.Focus();

        var colors = new Canvas { Height = 40, Margin = new(0, 24, 0, 24) };
        Swatches = [.. TodoList.Palette.Select(p => new CatSwatch(p.Name, p.Color))];
        for (var i = 0; i < Swatches.Length; i++)
        {
            var swatch = Swatches[i];
            swatch.Checked += (_, _) => Pick(swatch.Tint);
            Canvas.SetLeft(swatch, 50 * i - 10); // The first and last cats line up with the text box.
            colors.Children.Add(swatch);
        }

        Cancel = Large("취소");
        Cancel.Background = Paint.Brush(Paint.White, 0.12);
        Cancel.Click += (_, _) => Close();
        Accept = Large(accept);
        Accept.Foreground = Paint.Brush(0x1d2133);
        Accept.Click += (_, _) => Confirm();
        var row = new Grid { ColumnDefinitions = { new(), new() { Width = new(8) }, new() }, Children = { Cancel, Accept } };
        Grid.SetColumn(Accept, 2);

        Content = new Backdrop { Radius = 16, Strength = 0.97, Child = new StackPanel { Margin = new(16), Children = { heading, box, colors, row } } };
        Input.TextChanged += (_, _) => Validate();
        Input.Text = name;
        Validate();
        Pick(tint);
        PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape) Close();
            else if (e.Key == Key.Enter && e.OriginalSource is not Button) Confirm();
            else return;
            e.Handled = true;
        };
        Loaded += (_, _) =>
        {
            Place(Frame);
            Native.SetForegroundWindow(Handle);
            Activate();
            Input.Focus();
            Input.SelectAll();
        };
    }

    private static Button Large(string text)
    {
        var button = new Button { Content = text, Height = 48, FontSize = 14, FontWeight = FontWeights.Bold };
        button.Loaded += (_, _) =>
        {
            foreach (var part in new[] { "Face", "Glow" })
                if (button.Template.FindName(part, button) is Border border) border.CornerRadius = new(12);
        };
        return button;
    }

    private void Pick(int tint)
    {
        Tint = tint;
        foreach (var s in Swatches) s.IsChecked = s.Tint == tint;
        box.BorderBrush = Paint.Brush(tint, 0.7);
        Accept.Background = Paint.Brush(tint, 0.92);
        // The name is typed in the color it will have in the list.
        Input.Foreground = Input.CaretBrush = Paint.Brush(tint);
    }

    private bool Validate()
    {
        hint.Visibility = Input.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
        var blank = TodoList.GroupName(Input.Text).Length == 0;
        var text = blank ? "" : problem(Input.Text) ?? "";
        if (text != warning.Text)
        {
            warning.Text = text;
            if (text.Length > 0) UIElementAutomationPeer.CreatePeerForElement(warning)?.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged);
        }
        return Accept.IsEnabled = !blank && text.Length == 0;
    }

    private void Confirm()
    {
        if (!Validate()) return;
        accepted = true;
        Close();
    }

    /// <summary>Returns the new name and color, or null when it was cancelled.</summary>
    public static (string Name, int Color)? Ask(WidgetWindow over, TodoGroup? group, TodoList list)
    {
        var sheet = new GroupSheet(
            group is null ? "새 분류" : "분류 바꾸기", group is null ? "추가" : "저장", group?.Name ?? "", group?.Color ?? list.NextColor(),
            name => list.GroupProblem(name, group));
        var area = Displays.For(over.Frame).Work.Inset(12);
        sheet.Place(new(
            Math.Clamp(over.Frame.MidX - Wide / 2, area.X, Math.Max(area.X, area.Right - Wide)),
            Math.Clamp(over.Frame.MidY - Tall / 2, area.Y, Math.Max(area.Y, area.Bottom - Tall)), Wide, Tall));
#if DESKKITTY_TESTS
        Checks.Suite.OnGroup?.Invoke(sheet);
#endif
        var page = (over.Content as Decorator)?.Child;
        if (page is not null) page.Opacity = 0.35;
        try { sheet.ShowDialog(); }
        finally { if (page is not null) page.Opacity = 1; }
        return sheet.accepted ? (TodoList.GroupName(sheet.Input.Text), sheet.Tint) : null;
    }
}

/// <summary>A cat face that picks a color.</summary>
internal sealed class CatSwatch : RadioButton
{
    public int Tint { get; }

    public CatSwatch(string name, int tint)
    {
        Tint = tint;
        Template = null;
        FocusVisualStyle = null;
        Cursor = Cursors.Hand;
        ToolTip = name;
        (Width, Height) = (48, 40);
        AutomationProperties.SetName(this, name);
    }

    protected override void OnPropertyChanged(DependencyPropertyChangedEventArgs e)
    {
        base.OnPropertyChanged(e);
        if (e.Property == IsCheckedProperty || e.Property == IsMouseOverProperty || e.Property == IsKeyboardFocusedProperty) InvalidateVisual();
    }

    protected override void OnRender(DrawingContext g)
    {
        // The fill also makes the space around the cat clickable.
        g.Pill(new(0, 0, ActualWidth, ActualHeight), 10, Paint.Brush(Paint.White, IsMouseOver ? 0.1 : 0),
            IsKeyboardFocused ? Paint.Line(0x78d5ff, 1, 1.5) : null);
        if (IsChecked == true) g.Mark(true, Tint, ActualWidth / 2, ActualHeight / 2, 38);
        else g.Draw(DeskKitty.Icon.Cat, ActualWidth / 2, ActualHeight / 2, 28, true, Tint);
    }
}
