// Limelight for Windows - start-up.

using System;
using System.IO;
using System.Threading;
using System.Windows;

namespace Limelight
{
    public static class Program
    {
        /// <summary>The version set in Limelight.csproj, such as "0.2.0".</summary>
        public static string Version =>
            typeof(Program).Assembly.GetName().Version?.ToString(3) ?? "0.0.0";

        [STAThread]
        public static int Main(string[] args)
        {
            if (Array.IndexOf(args, "--version") >= 0)
            {
                try { Console.WriteLine("Limelight " + Version); } catch { }
                return 0;
            }
            int testIndex = Array.IndexOf(args, "--selftest");
            string? testDir = testIndex >= 0
                ? (args.Length > testIndex + 1 ? args[testIndex + 1] : "selftest_out")
                : null;

            using var mutex = new Mutex(true, "Limelight.Windows.SingleInstance", out bool first);
            if (!first && testDir == null) return 0;      // already running: the tray icon is there

            int exitCode = 0;
            try
            {
                var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
                app.DispatcherUnhandledException += (_, e) =>
                {
                    LogCrash(e.Exception, testDir);
                    e.Handled = true;
                    if (testDir != null) { exitCode = 2; app.Shutdown(); }
                };

                var store = SettingsStore.Load(testDir != null ? Path.Combine(Path.GetFullPath(testDir), "settings.json") : null);
                var controller = new Controller(store);
                controller.Start();

                Tray? tray = null;
                void Quit()
                {
                    tray?.Dispose();
                    controller.Shutdown();
                    app.Shutdown();
                }
                tray = new Tray(controller, Quit);

                if (testDir != null)
                {
                    var test = new SelfTest(controller, Path.GetFullPath(testDir));
                    app.Dispatcher.BeginInvoke(new Action(async () =>
                    {
                        exitCode = await test.RunAsync();
                        Quit();
                    }));
                }
                else if (controller.FailedHotKeys.Count > 0)
                {
                    tray.Balloon("These shortcuts are used by another app: " + string.Join(", ", controller.FailedHotKeys), 8000);
                }
                else
                {
                    tray.Balloon("Limelight " + Version + " is running. Ctrl+Alt+S spotlight, Ctrl+Alt+A draw, Esc to stop. Click this icon for the menu.", 6000);
                }

                app.Run();
            }
            catch (Exception ex)
            {
                LogCrash(ex, testDir);
                return 3;
            }
            return exitCode;
        }

        private const int MaxCrashesLoggedPerRun = 20;
        private const long MaxCrashLogBytes = 256 * 1024;
        private static string? _lastCrash;
        private static int _crashesLogged;

        /// <summary>Notes an error in limelight_crash.txt. The app carries on after an error,
        /// and one that repeats on every redraw would otherwise fill the disk: so the same
        /// error twice in a row is written once, each run writes at most 20, and a log that
        /// has grown past 256 KB is started afresh.</summary>
        internal static void LogCrash(Exception ex, string? testDir)
        {
            try
            {
                string text = ex.ToString();
                if (text == _lastCrash || _crashesLogged >= MaxCrashesLoggedPerRun) return;
                _lastCrash = text;
                _crashesLogged++;
                string dir = testDir != null ? Path.GetFullPath(testDir) : Path.GetTempPath();
                Directory.CreateDirectory(dir);
                string path = Path.Combine(dir, "limelight_crash.txt");
                var info = new FileInfo(path);
                if (info.Exists && info.Length > MaxCrashLogBytes) File.Delete(path);
                File.AppendAllText(path, DateTime.Now + "  Limelight " + Version + "\n" + text + "\n\n");
            }
            catch { }
        }
    }
}
