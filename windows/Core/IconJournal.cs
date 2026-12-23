using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;

namespace DeskKitty.Core;

/// <summary>File system access used by the journal. Identity combines the volume and file ID.</summary>
public interface IFolderAccess
{
    /// <summary>Null when the path is missing, a link, or not a folder.</summary>
    string? Identity(string path);
    bool IsHidden(string path);
    /// <summary>Must verify the identity on the same handle that changes the attribute.</summary>
    bool SetHidden(string path, string identity, bool hidden);
    IEnumerable<string> Folders(string root);
}

/// <summary>
/// Record ownership before hiding a desktop folder. Only the folder with the recorded identity
/// is ever shown again, so a replacement or a folder the user hid is left alone.
/// </summary>
public sealed class IconJournal
{
    private readonly string? file;
    private readonly IFolderAccess access;
    public Dictionary<string, string> Saved { get; private set; } = [];
    public bool Failed { get; private set; }

    public IconJournal(string? file, IFolderAccess access)
    {
        this.file = file;
        this.access = access;
        if (file is null || !File.Exists(file)) return;
        try
        {
            Saved = JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(file)) ?? [];
        }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException)
        {
            // Preserve an unreadable journal for recovery. Do not hide more folders.
            Failed = true;
        }
    }

    private bool Commit(Dictionary<string, string> records)
    {
        if (Failed) return false;
        try
        {
            if (file is not null) AtomicFile.Write(file, JsonSerializer.Serialize(records));
            Saved = records;
            return true;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            Failed = true;
            return false;
        }
    }

    private void Forget(string id)
    {
        var records = new Dictionary<string, string>(Saved);
        records.Remove(id);
        Commit(records);
    }

    private void Conceal(string path)
    {
        if (Failed || access.Identity(path) is not { } id || Saved.ContainsKey(id) || access.IsHidden(path)) return;
        if (!Commit(new(Saved) { [id] = Path.GetFileName(path) })) return;
        if (!access.SetHidden(path, id, true)) Forget(id);
    }

    public void Restore(string path)
    {
        if (access.Identity(path) is not { } id || !Saved.ContainsKey(id)) return;
        if (!access.IsHidden(path) || access.SetHidden(path, id, false)) Forget(id);
    }

    /// <summary>Hide exactly these direct children of <paramref name="root"/> and show the rest again.</summary>
    public void Sync(IEnumerable<string> targets, string root)
    {
        var parent = Path.TrimEndingDirectorySeparator(Path.GetFullPath(root));
        var eligible = targets.Select(Path.GetFullPath)
            .Where(p => string.Equals(Path.GetDirectoryName(p), parent, StringComparison.OrdinalIgnoreCase))
            .Where(p => access.Identity(p) is not null).ToList();
        var keep = eligible.Select(access.Identity).ToHashSet();
        if (Saved.Keys.Any(id => !keep.Contains(id)))
            foreach (var path in access.Folders(root).ToList())
                if (access.Identity(path) is { } id && Saved.ContainsKey(id) && !keep.Contains(id)) Restore(path);
        foreach (var path in eligible) Conceal(path);
    }
}

public static class AtomicFile
{
    public static void Write(string path, string text)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var draft = path + ".new";
        File.WriteAllText(draft, text);
        File.Move(draft, path, true);
    }
}
