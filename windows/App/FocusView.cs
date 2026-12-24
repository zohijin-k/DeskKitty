using System;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using DeskKitty.Core;

namespace DeskKitty;

internal sealed class FocusView : Tile
{
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(250) };
    private int hover = -1;
    private string shown = "";
    private static readonly string[] Names = ["현재 구간 처음부터", "", "다음 구간"];

    public FocusSession Session { get; private set; } = new();
    /// <summary>Called with true when a break begins and false when the next focus period is ready.</summary>
    public Action<bool>? Finished { get; set; }

    public FocusView() : base("포모도로")
    {
        Cursor = null;
        timer.Tick += (_, _) => Update(DateTime.UtcNow);
        Update(DateTime.UtcNow);
    }

    private double Unit => Math.Min(ActualWidth / 264, ActualHeight / 84);

    private static double Level(int index) => index == 1 ? Icon.FaceLevel : 0.5;

    public Rect Button(int index)
    {
        var k = Unit;
        double[] sizes = [30, 40, 30];
        var x = ActualWidth - 14 * k;
        for (var i = 2; ; i--)
        {
            var side = sizes[i] * k;
            // The ears stand above the row, so that all three symbols stay on one line.
            if (i == index) return new(x - side, ActualHeight / 2 - side * Level(i), side, side);
            x -= side + 4 * k;
        }
    }

    private int Hit(Point p)
    {
        for (var i = 0; i < 3; i++) if (Button(i).Contains(p)) return i;
        return -1;
    }

    protected override void OnMouseMove(MouseEventArgs e) => Point(Hit(e.GetPosition(this)));
    protected override void OnMouseLeave(MouseEventArgs e) => Point(-1);

    private void Point(int next)
    {
        if (next == hover) return;
        hover = next;
        Cursor = next >= 0 ? Cursors.Hand : null;
        ToolTip = next < 0 ? null : next == 1 ? Session.Action : Names[next];
        InvalidateVisual();
    }

    protected override void OnClick(Point p) => Press(Hit(p), DateTime.UtcNow);

    public void Press(int button, DateTime now)
    {
        if (button < 0) return;
        Update(now); // Finish an elapsed period before applying the click.
        if (button == 0) Session.Restart();
        else if (button == 1) Session.Toggle(now);
        else Session.Skip(now);
        Update(now);
    }

    public void Update(DateTime now)
    {
        if (Session.Advance(now)) Finished?.Invoke(Session.Resting);
        timer.IsEnabled = Session.Running;
        var text = $"{Session.Label} {Session.Round} / 4, {Session.Clock}, {Session.Action}";
        if (text == shown) return;
        shown = text;
        AutomationProperties.SetHelpText(this, text);
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext g)
    {
        g.Card(Bounds);
        var k = Unit;
        var mid = ActualHeight / 2;
        var width = g.Label(Session.Label, 20 * k, mid - 21 * k, 12 * k, FontWeights.SemiBold, Session.Resting ? 0xa7ffdb : 0xffbfab);
        g.Label($"{Session.Round} / 4", (27 * k) + width, mid - 21 * k, 12 * k, FontWeights.SemiBold, alpha: 0.86);
        // Fixed columns keep the time from shifting as narrow digits change.
        var clock = Session.Clock;
        double[] columns = [10.5, 31.5, 47, 62.5, 83.5];
        for (var i = 0; i < 5; i++)
            g.Label(clock[i].ToString(), (19 + columns[i]) * k, mid + (i == 2 ? 6 : 9) * k, 36 * k, FontWeights.Bold, align: TextAlignment.Center);
        Geometry[] icons = [Icon.Restart, Session.Running ? Icon.Pause : Icon.Play, Icon.Next];
        for (var i = 0; i < 3; i++)
        {
            var r = Button(i);
            var alpha = (i == 1 ? 0.18 : 0) + (hover == i ? 0.14 : 0);
            double x = r.X + r.Width / 2, y = r.Y + r.Height * Level(i);
            if (i == 1) g.Head(x, y, r.Height, alpha);
            else if (alpha > 0) g.DrawEllipse(Paint.Brush(Paint.White, alpha), null, new(x, y), r.Width / 2, r.Height / 2);
            g.Draw(icons[i], x, y, r.Width * (i == 1 ? 0.45 : 0.56), i != 0, stroke: 2.1);
        }
    }
}
