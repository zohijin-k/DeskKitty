using System;
using System.Text.RegularExpressions;

namespace DeskKitty.Core;

/// <summary>
/// Splits command output from the working directory reported at exit. The marker may arrive in
/// pieces, so only a possible prefix is held back until the next read.
/// </summary>
public sealed partial class ShellOutput(string marker, int limit = 65536)
{
    private string pending = "";
    private string? tail;
    private int written;

    [GeneratedRegex(@"\x1b(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\))")]
    private static partial Regex Escapes();

    public string? Directory => tail?.Trim() is { Length: > 0 } path ? path : null;

    public string Feed(string chunk)
    {
        if (tail is not null)
        {
            if (tail.Length < 32768) tail += chunk;
            return "";
        }
        pending += chunk;
        var at = pending.IndexOf(marker, StringComparison.Ordinal);
        if (at >= 0)
        {
            var text = pending[..at];
            tail = pending[(at + marker.Length)..];
            pending = "";
            return Emit(text);
        }
        var keep = Math.Min(marker.Length - 1, pending.Length);
        while (keep > 0 && !marker.StartsWith(pending[^keep..], StringComparison.Ordinal)) keep--;
        // An escape sequence or CR LF pair may also be split between reads.
        var escape = pending.LastIndexOf('\x1b');
        if (escape >= 0 && pending.Length - escape < 64 && !Escapes().IsMatch(pending[escape..]))
            keep = Math.Max(keep, pending.Length - escape);
        if (keep == 0 && pending.EndsWith('\r')) keep = 1;
        var ready = pending[..^keep];
        pending = pending[^keep..];
        return Emit(ready);
    }

    public string Finish()
    {
        var text = pending;
        pending = "";
        return tail is null ? Emit(text) : "";
    }

    private string Emit(string text)
    {
        if (text.Length == 0 || written > limit) return "";
        text = Escapes().Replace(text, "").Replace("\r\n", "\n").Replace('\r', '\n').Replace("\0", "");
        var room = limit - written;
        written += text.Length;
        if (written <= limit) return text;
        if (room > 0 && char.IsHighSurrogate(text[room - 1])) room--;
        return text[..room] + "\n… 출력이 너무 길어 이후 내용은 생략했어요.\n";
    }
}
