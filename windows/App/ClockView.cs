using System;
using System.Collections.Generic;
using System.Globalization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Media;
using System.Windows.Media.Animation;

namespace DeskKitty;

/// <summary>Two flip cards on a 418 by 216 canvas. Only a changed pair is animated.</summary>
internal sealed class ClockView : Tile
{
    private static readonly DependencyProperty HourTurn = Register(nameof(HourTurn));
    private static readonly DependencyProperty MinuteTurn = Register(nameof(MinuteTurn));
    private static readonly Dictionary<char, Geometry> Digits = [];
    private string hour = "", minute = "", oldHour = "", oldMinute = "";
    private double glass = 0.65;

    private static DependencyProperty Register(string name) => DependencyProperty.Register(
        name, typeof(double), typeof(ClockView), new FrameworkPropertyMetadata(1.0, FrameworkPropertyMetadataOptions.AffectsRender));

    public ClockView() : base("시계") => Cursor = null;

    public double Glass
    {
        get => glass;
        set { glass = value; InvalidateVisual(); }
    }

    public void Show(DateTime now, bool animate)
    {
        var (h, m) = (now.ToString("HH", CultureInfo.InvariantCulture), now.ToString("mm", CultureInfo.InvariantCulture));
        if (h == hour && m == minute) return;
        animate &= hour.Length > 0 && SystemParameters.ClientAreaAnimation;
        if (h != hour) Turn(HourTurn, ref hour, ref oldHour, h, animate);
        if (m != minute) Turn(MinuteTurn, ref minute, ref oldMinute, m, animate);
        AutomationProperties.SetHelpText(this, $"{h}:{m}");
        InvalidateVisual();
    }

    private void Turn(DependencyProperty property, ref string current, ref string previous, string next, bool animate)
    {
        previous = current;
        current = next;
        BeginAnimation(property, animate ? new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(460)) { FillBehavior = FillBehavior.Stop } : null);
    }

    /// <summary>Fit each digit into the same box so every font keeps the narrow clock proportions.</summary>
    private static Geometry Digit(char c)
    {
        if (Digits.TryGetValue(c, out var known)) return known;
        var face = new Typeface(new FontFamily("Bahnschrift, Segoe UI"), FontStyles.Normal, FontWeights.Bold, FontStretches.Condensed);
        var text = new FormattedText(c.ToString(), CultureInfo.InvariantCulture, FlowDirection.LeftToRight, face, 160, Brushes.White, 1);
        var shape = text.BuildGeometry(default);
        var box = shape.Bounds;
        double width = c == '1' ? 29.5 : 48, height = 116;
        var fit = new Matrix();
        fit.Translate(-box.X - box.Width / 2, -box.Y - box.Height / 2);
        fit.Scale(width / box.Width, height / box.Height);
        var result = Geometry.Combine(shape, Geometry.Empty, GeometryCombineMode.Union, new MatrixTransform(fit));
        result.Freeze();
        return Digits[c] = result;
    }

    protected override void OnRender(DrawingContext g)
    {
        if (hour.Length == 0) return;
        g.PushTransform(new ScaleTransform(ActualWidth / 418, ActualHeight / 216));
        Pair(g, 0, hour, oldHour, (double)GetValue(HourTurn));
        Pair(g, 218, minute, oldMinute, (double)GetValue(MinuteTurn));
        g.Pop();
    }

    private void Pair(DrawingContext g, double x, string now, string old, double t)
    {
        g.PushTransform(new TranslateTransform(x, 0));
        g.Card(new(0, 0, 200, 216), 25, glass);
        void Draw(string value, Rect clip, double squash)
        {
            if (value.Length != 2 || clip.Height <= 0 || squash <= 0.001) return;
            g.PushClip(new RectangleGeometry(clip));
            for (var i = 0; i < 2; i++)
            {
                g.PushTransform(new MatrixTransform(1, 0, 0, squash, i == 0 ? 59 : 141, 108));
                g.DrawGeometry(Paint.Brush(0xfffcff, 0.93), null, Digit(value[i]));
                g.Pop();
            }
            g.Pop();
        }
        // The falling flap covers part of each half, so clip the digits behind it.
        if (t >= 1) Draw(now, new(0, 0, 200, 216), 1);
        else if (t < 0.5)
        {
            var fold = Math.Cos(Math.PI * t * t * 2);
            Draw(now, new(0, 0, 200, 108 * (1 - fold)), 1);
            Draw(old, new(0, 108 * (1 - fold), 200, 108 * fold), fold);
            Draw(old, new(0, 108, 200, 108), 1);
        }
        else
        {
            var fold = Math.Sin(Math.PI / 2 * (1 - (2 - 2 * t) * (2 - 2 * t)));
            Draw(now, new(0, 0, 200, 108), 1);
            Draw(now, new(0, 108, 200, 108 * fold), fold);
            Draw(old, new(0, 108 + 108 * fold, 200, 108 * (1 - fold)), 1);
        }
        g.DrawRectangle(Paint.Brush(0x171a2a, 0.95), null, new(0.5, 107, 199, 2));
        foreach (var side in new[] { 0.5, 194.5 }) g.Pill(new(side, 105, 5, 6), 1.3, Paint.Brush(0x171a2a, 0.7));
        g.Pop();
    }
}
