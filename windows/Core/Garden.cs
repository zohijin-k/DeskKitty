using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text.RegularExpressions;

namespace DeskKitty.Core;

public sealed record GardenCell(int Level, int? Count);

/// <summary>
/// GitHub renders a public HTML fragment. Neither attribute order nor tooltip markup is stable.
/// Prefer explicit counts and never turn missing data into zero.
/// </summary>
public sealed partial class Garden
{
    public Dictionary<string, GardenCell> Days { get; set; } = [];
    public DateTime Fetched { get; set; } = DateTime.Now;

    [GeneratedRegex(@"<(td|tool-tip|div|span)\b([^<>]{0,4096})>", RegexOptions.IgnoreCase)]
    private static partial Regex Tags();
    [GeneratedRegex(@"([a-zA-Z0-9_:.-]+)\s*=\s*(?:""([^""]*)""|'([^']*)'|([^\s""'=<>]+))")]
    private static partial Regex Attributes();
    [GeneratedRegex(@"^\s*(no|[0-9]{1,3}(?:,[0-9]{3}){1,2}|[0-9]{1,9})\s+contributions?\b", RegexOptions.IgnoreCase)]
    private static partial Regex CountText();
    [GeneratedRegex("<[^>]*>")]
    private static partial Regex Markup();

    public static string Key(DateTime day) => day.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    public static bool ValidLogin(string name)
    {
        if (name.Length is 0 or > 39 || name[0] == '-' || name[^1] == '-' || name.Contains("--")) return false;
        foreach (var c in name)
            if (!char.IsAsciiLetterOrDigit(c) && c != '-') return false;
        return true;
    }

    public static Garden? Parse(string html)
    {
        if (html.Length > 4_000_000) return null;
        var numbers = new Dictionary<string, int>();
        var cells = new Dictionary<string, (int Level, string Id, int? Count)>();
        foreach (Match match in Tags().Matches(html))
        {
            var values = new Dictionary<string, string>();
            foreach (Match a in Attributes().Matches(match.Groups[2].Value))
                for (var i = 2; i <= 4; i++)
                    if (a.Groups[i].Success) values[a.Groups[1].Value.ToLowerInvariant()] = a.Groups[i].Value;
            if (match.Groups[1].Value.Equals("tool-tip", StringComparison.OrdinalIgnoreCase)
                && values.TryGetValue("for", out var owner))
            {
                var start = match.Index + match.Length;
                var length = Math.Min(512, html.Length - start);
                var stop = html.IndexOf("</tool-tip", start, length, StringComparison.OrdinalIgnoreCase);
                if (stop < 0) continue;
                var text = Markup().Replace(html[start..stop], "").Replace("&nbsp;", " ");
                if (CountText().Match(text) is { Success: true } found)
                {
                    var token = found.Groups[1].Value;
                    numbers[owner] = token.Equals("no", StringComparison.OrdinalIgnoreCase)
                        ? 0 : int.Parse(token.Replace(",", ""), CultureInfo.InvariantCulture);
                }
                continue;
            }
            if (!values.TryGetValue("data-date", out var date) || !values.TryGetValue("data-level", out var raw))
                continue;
            if (!DateTime.TryParseExact(
                    date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out _)
                || !int.TryParse(raw, NumberStyles.None, CultureInfo.InvariantCulture, out var level)
                || level > 4 || cells.ContainsKey(date))
                return null;
            int? direct = values.TryGetValue("data-count", out var c)
                && int.TryParse(c, NumberStyles.None, CultureInfo.InvariantCulture, out var n) ? n : null;
            cells[date] = (level, values.GetValueOrDefault("id", ""), direct);
        }
        if (cells.Count is < 365 or > 378) return null;
        var garden = new Garden();
        foreach (var (date, cell) in cells)
            garden.Days[date] = new(
                cell.Level, cell.Count ?? (numbers.TryGetValue(cell.Id, out var n) ? n : null));
        return garden;
    }
}
