using System;

namespace DeskKitty.Core;

/// <summary>
/// Four focus periods with short breaks, then a long one. Time comes from a deadline, so sleep
/// or a late timer never stretches a period.
/// </summary>
public sealed class FocusSession
{
    private DateTime? end;

    public int Step { get; private set; }
    public double Left { get; private set; } = 1500;
    public bool Running => end is not null;
    public bool Resting => Step % 2 == 1;
    public int Round => Step / 2 + 1;
    public double Duration => Step == 7 ? 900 : Resting ? 300 : 1500;
    public string Label => Step == 7 ? "Long Break" : Resting ? "Break" : "Focus";
    public string Clock
    {
        get
        {
            var seconds = (int)Math.Ceiling(Left);
            return $"{seconds / 60:00}:{seconds % 60:00}";
        }
    }
    public string Action => Running ? "일시 정지" : Left < Duration ? "계속" : "시작";

    private void Move(bool start, DateTime at)
    {
        Step = (Step + 1) % 8;
        Left = Duration;
        end = start ? at.AddSeconds(Left) : null;
    }

    /// <summary>
    /// A break starts by itself. The next focus period waits for a click. Returns true when a
    /// period ran out, so skipping never counts as finishing.
    /// </summary>
    public bool Advance(DateTime now)
    {
        if (end is not { } deadline) return false;
        Left = (deadline - now).TotalSeconds;
        if (Left > 0) return false;
        Move(!Resting, deadline);
        if (end is not { } next) return true;
        Left = (next - now).TotalSeconds;
        if (Left <= 0) Move(false, now);
        return true;
    }

    public void Toggle(DateTime now)
    {
        Advance(now);
        end = Running ? null : now.AddSeconds(Left);
    }

    public void Restart()
    {
        Left = Duration;
        end = null;
    }

    public void Skip(DateTime now)
    {
        Advance(now);
        Move(Running && !Resting, now);
    }
}
