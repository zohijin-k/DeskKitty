using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Threading;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>
/// Runs one explicit submission in a new PowerShell process. Pipes keep draining after the display
/// limit, so a verbose program cannot block on a full pipe.
/// </summary>
internal sealed class CommandJob
{
    private readonly string marker = "__DK_" + Guid.NewGuid().ToString("N") + "__";
    private readonly StringBuilder ready = new();
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(40) };
    private Process? process;
    private Task readers = Task.CompletedTask;
    private DateTime? ended;
    private ShellOutput? output;
    private bool cancelled;

    public Action<string>? Output { get; set; }
    public Action<int, string?, bool>? Finished { get; set; }

    private static readonly Lazy<string> Pwsh = new(() => Find());
    public static string Executable => Pwsh.Value;
    public static string Name => Path.GetFileNameWithoutExtension(Executable) == "pwsh" ? "PowerShell 7" : "PowerShell";

    private static string Find()
    {
        var folders = (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';', StringSplitOptions.RemoveEmptyEntries)
            .Prepend(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "PowerShell", "7"));
        foreach (var folder in folders)
        {
            try
            {
                var file = Path.Combine(folder.Trim('"'), "pwsh.exe");
                if (File.Exists(file)) return file;
            }
            catch (ArgumentException) { }
        }
        return Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
    }

    // The command arrives through standard input, which has no length limit and needs no quoting.
    // -EncodedCommand is avoided because Windows PowerShell 5.1 then writes errors as XML.
    // Only the resulting directory is returned. No profile, history or files on disk.
    private string Script => $$"""
        $ProgressPreference = 'SilentlyContinue'
        $u = New-Object Text.UTF8Encoding $false
        try { [Console]::OutputEncoding = $u } catch {}
        $OutputEncoding = $u
        if ($PSStyle) { $PSStyle.OutputRendering = 'PlainText' }
        $__dk = (New-Object IO.StreamReader([Console]::OpenStandardInput(), $u)).ReadToEnd()
        $global:__dkok = $true; $global:LASTEXITCODE = 0; $__dkerr = $false
        try { . ([scriptblock]::Create($__dk + "`n`$global:__dkok = `$?")) | Out-Default }
        catch { $__dkerr = $true; [Console]::Out.WriteLine(($_ | Out-String).Trim()) }
        finally {
            $p = ''; try { $p = (Get-Location -PSProvider FileSystem).ProviderPath } catch {}
            [Console]::Out.Write('{{marker}}' + $p); [Console]::Out.Flush()
        }
        if ($__dkerr) { exit 1 } elseif ($global:__dkok) { exit 0 } elseif ($LASTEXITCODE) { exit $LASTEXITCODE } else { exit 1 }
        """;

    public void Start(string code, string directory, string? executable = null)
    {
        var start = new ProcessStartInfo(executable ?? Executable)
        {
            WorkingDirectory = directory, UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true,
            StandardInputEncoding = new UTF8Encoding(false), StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8,
        };
        foreach (var a in new[] { "-NoLogo", "-NoProfile", "-NonInteractive", "-OutputFormat", "Text", "-Command", Script })
            start.ArgumentList.Add(a);
        start.Environment["NO_COLOR"] = "1";
        start.Environment["TERM"] = "dumb";
        process = Process.Start(start) ?? throw new Win32Exception("PowerShell을 시작하지 못했습니다.");
        output = new(marker);
        readers = Task.WhenAll(Drain(process.StandardOutput, output), Drain(process.StandardError, new(marker)));
        _ = Send(process.StandardInput, code);
        timer.Tick += (_, _) => Poll();
        timer.Start();
    }

    private static async Task Send(StreamWriter input, string code)
    {
        try
        {
            await input.WriteAsync(code);
            input.Close();
        }
        catch (Exception e) when (e is IOException or ObjectDisposedException) { }
    }

    private async Task Drain(StreamReader reader, ShellOutput parser)
    {
        var buffer = new char[8192];
        try
        {
            int n;
            while ((n = await reader.ReadAsync(buffer).ConfigureAwait(false)) > 0)
                lock (ready) ready.Append(parser.Feed(new(buffer, 0, n)));
        }
        catch (Exception e) when (e is IOException or ObjectDisposedException or InvalidOperationException) { }
        lock (ready) ready.Append(parser.Finish());
    }

    private void Poll()
    {
        // A program left in the background can keep the pipe open after PowerShell itself exits.
        if (process!.HasExited) ended ??= DateTime.UtcNow;
        var done = ended is { } at && (readers.IsCompleted || DateTime.UtcNow - at > TimeSpan.FromSeconds(1));
        string text;
        lock (ready)
        {
            text = ready.ToString();
            ready.Clear();
        }
        if (text.Length > 0) Output?.Invoke(text);
        if (!done) return;
        timer.Stop();
        var code = process.ExitCode;
        process.Dispose();
        Finished?.Invoke(code, output!.Directory, cancelled);
    }

    public void Stop()
    {
        cancelled = true;
        try { process?.Kill(true); } catch (Exception e) when (e is InvalidOperationException or Win32Exception or AggregateException) { }
    }
}
