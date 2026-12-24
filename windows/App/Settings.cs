using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Serialization;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>Everything the app stores lives in one folder under the user's local app data.</summary>
internal static class Store
{
    public static string Folder { get; private set; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "DeskKitty");

    private static readonly JsonSerializerOptions Options = new()
    {
        IgnoreReadOnlyProperties = true,
        WriteIndented = true,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
    };

    public static void UseFolder(string folder) => Folder = folder;
    public static string At(string name) => Path.Combine(Folder, name);

    public static T Load<T>(string name) where T : class, new()
    {
        var path = At(name);
        try
        {
            if (File.Exists(path)) return JsonSerializer.Deserialize<T>(File.ReadAllText(path), Options) ?? new();
        }
        catch (JsonException)
        {
            // Keep the unreadable file for recovery instead of overwriting it.
            try { File.Move(path, path + ".broken", true); } catch (IOException) { }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        return new();
    }

    public static bool Save<T>(string name, T value)
    {
        try
        {
            AtomicFile.Write(At(name), JsonSerializer.Serialize(value, Options));
            return true;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
    }

    public static void Delete(string name)
    {
        try { File.Delete(At(name)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
}

internal sealed class PinnedFolder
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Path { get; set; } = "";
    /// <summary>Volume and file ID. Null on network drives that do not provide one.</summary>
    public string? Identity { get; set; }
}

internal sealed class Settings
{
    public bool Clock { get; set; } = true;
    public bool Weather { get; set; } = true;
    public bool Calendar { get; set; } = true;
    public bool Todo { get; set; } = true;
    public bool Today { get; set; }
    /// <summary>The first preview had one switch for these three. Read once, never written again.</summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public bool? Cards { get; set; }
    public bool Garden { get; set; }
    public bool Monitor { get; set; } = true;
    public bool Terminal { get; set; }
    /// <summary>The open terminals. They stay open while the widget is switched off.</summary>
    public List<Piece> TerminalWindows { get; set; } = [Piece.Terminal];
    public bool Focus { get; set; } = true;
    public bool Shelf { get; set; } = true;
    public bool Dock { get; set; } = true;

    public bool Corner { get; set; } = true;
    public int ClockPercent { get; set; } = 115;
    public int Glass { get; set; } = 65;
    public int[] CardSize { get; set; } = [0, 0, 2];
    public ShelfPlace ShelfPlace { get; set; }
    public bool HideOriginals { get; set; }
    public int TodoMode { get; set; } = TodoList.Automatic;
    public bool FocusSound { get; set; } = true;
    public bool FreePlacement { get; set; }
    public bool Welcomed { get; set; }

    // Opt-in network settings. Neither service is contacted on first launch.
    public string GitHubUser { get; set; } = "";
    public string City { get; set; } = "";
    public string TerminalHome { get; set; } = "";
    public List<string>? DockApps { get; set; }
    public List<PinnedFolder> Folders { get; set; } = [];
    public ScreenProfiles Profiles { get; set; } = new();

    public static Settings Now { get; private set; } = new();
    public static void Load()
    {
        Now = Store.Load<Settings>("settings.json");
        if (Now.Cards == false) Now.Weather = Now.Calendar = Now.Todo = false;
        Now.Cards = null;
        if (Now.CardSize is not { Length: 3 }) Now.CardSize = [0, 0, 2];
        if (!Core.Garden.ValidLogin(Now.GitHubUser)) Now.GitHubUser = "";
        Now.Folders ??= [];
        Now.Profiles ??= new();
        Now.TerminalWindows = [.. Pieces.Terminals.Where(k => Now.TerminalWindows?.Contains(k) == true)];
        if (Now.TerminalWindows.Count == 0) Now.TerminalWindows = [Piece.Terminal];
        Now.ClockPercent = Math.Clamp(Now.ClockPercent, 40, 250);
        Now.Glass = Math.Clamp(Now.Glass, 5, 100);
        Now.TodoMode = Math.Clamp(Now.TodoMode, 0, TodoList.Automatic);
    }

    public static void Save() => Store.Save("settings.json", Now);

    public Extent Card(int i) => CardSizes.Options[i][Math.Clamp(CardSize[i], 0, 2)];

    public bool Shows(Piece piece) => piece switch
    {
        Piece.Clock => Clock,
        Piece.Weather => Weather,
        Piece.Calendar => Calendar,
        Piece.Reminders => Todo,
        Piece.Today => Today,
        Piece.Garden => Garden,
        Piece.Monitor => Monitor,
        Piece.Terminal or Piece.Terminal2 or Piece.Terminal3 or Piece.Terminal4 => Terminal && TerminalWindows.Contains(piece),
        Piece.Focus => Focus,
        _ => Shelf,
    };
}
