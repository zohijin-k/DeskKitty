using System;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows;
using System.Windows.Threading;

namespace DeskKitty;

internal static class Program
{
    public static string Version => typeof(Program).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion.Split('+')[0] ?? "?";

    [STAThread]
    private static int Main(string[] args)
    {
#if DESKKITTY_TESTS
        return Checks.Suite.Run(args);
#else
        using var once = new Mutex(true, "DeskKitty.Running", out var first);
        using var signal = new EventWaitHandle(false, EventResetMode.AutoReset, "DeskKitty.Show");
        using var quit = new EventWaitHandle(false, EventResetMode.AutoReset, "DeskKitty.Quit");
        if (args is ["--quit"])
        {
            // The installer waits until the running copy has restored hidden folders and exited.
            if (first) return 0;
            quit.Set();
            try { return once.WaitOne(TimeSpan.FromSeconds(10)) ? 0 : 1; }
            catch (AbandonedMutexException) { return 0; }
        }
        if (!first)
        {
            signal.Set(); // Starting it again opens the menu of the running copy.
            return 0;
        }
        var app = CreateApp();
        Settings.Load();
        Displays.Refresh();
        if (Displays.All.Count == 0) return 2;
        var kitty = new Kitty();
        var faults = 0;
        app.DispatcherUnhandledException += (_, e) =>
        {
            Log(e.Exception);
            e.Handled = ++faults <= 20;
            if (!e.Handled) kitty.Stop();
        };
        AppDomain.CurrentDomain.UnhandledException += (_, e) => Log(e.ExceptionObject as Exception);
        app.SessionEnding += (_, _) => kitty.Stop();
        app.Exit += (_, _) => kitty.Stop();
        var wait = ThreadPool.RegisterWaitForSingleObject(signal, (_, _) => app.Dispatcher.BeginInvoke(kitty.OpenMenu), null, -1, false);
        var leave = ThreadPool.RegisterWaitForSingleObject(quit, (_, _) => app.Dispatcher.BeginInvoke(app.Shutdown), null, -1, true);
        app.Startup += (_, _) => kitty.Start();
        var code = app.Run();
        wait.Unregister(null);
        leave.Unregister(null);
        once.ReleaseMutex();
        return code;
#endif
    }

    public static Application CreateApp()
    {
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        app.Resources.MergedDictionaries.Add(new() { Source = new("pack://application:,,,/DeskKitty;component/Theme.xaml") });
        app.Exit += (_, _) => WidgetWindow.Quitting = true;
        return app;
    }

    /// <summary>Kept locally for a bug report the user may choose to write.</summary>
    private static void Log(Exception? e)
    {
        try
        {
            Directory.CreateDirectory(Store.Folder);
            var file = Store.At("error.log");
            if (File.Exists(file) && new FileInfo(file).Length > 200_000) File.Delete(file);
            File.AppendAllText(file, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss} {Version}\n{e}\n\n");
        }
        catch (Exception x) when (x is IOException or UnauthorizedAccessException) { }
    }
}
