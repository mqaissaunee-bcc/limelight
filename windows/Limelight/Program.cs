// Limelight for Windows - start-up.

using System;
using System.IO;
using System.Threading;
using System.Windows;

namespace Limelight
{
    public static class Program
    {
        [STAThread]
        public static int Main(string[] args)
        {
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
                    tray.Balloon("Running. Ctrl+Alt+S spotlight, Ctrl+Alt+A draw, Esc to stop. Click this icon for the menu.", 6000);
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

        private static void LogCrash(Exception ex, string? testDir)
        {
            try
            {
                string dir = testDir != null ? Path.GetFullPath(testDir) : Path.GetTempPath();
                Directory.CreateDirectory(dir);
                File.AppendAllText(Path.Combine(dir, "limelight_crash.txt"), DateTime.Now + "\n" + ex + "\n\n");
            }
            catch { }
        }
    }
}
