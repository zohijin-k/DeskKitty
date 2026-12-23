using System;
using System.IO;
using System.Linq;

namespace DeskKitty;

/// <summary>
/// Start a local note only on request. It contains no screenshots, paths, commands or account
/// details, and nothing is sent.
/// </summary>
internal static class BugNotes
{
    public static string Folder => Store.At("Bug Notes");

    public static string Create()
    {
        Directory.CreateDirectory(Folder);
        var file = Path.Combine(Folder, $"DeskKitty-{DateTime.Now:yyyy-MM-dd-HHmmss}-{Guid.NewGuid().ToString()[..4]}.txt");
        var screens = string.Join(", ", Displays.All.Select(d => $"{d.Frame.W * d.Scale:0}×{d.Frame.H * d.Scale:0} ({d.Scale:P0})"));
        File.WriteAllText(file, $"""
            {DateTime.Now:yyyy-MM-dd HH:mm:ss}  ·  DeskKitty for Windows {Program.Version}
            Windows {Environment.OSVersion.Version}  ·  화면 {screens}
            어떤 동작을 했나요?
            어떤 문제가 생겼나요?


            """);
        return file;
    }
}
