// Limelight for Windows - self-test.
// Run as "Limelight.exe --selftest <folder>". Drives the real app with a real mouse
// pointer and real key presses, checks pixels on screen, and writes selftest.txt plus
// screenshots. The build runs this on a Windows machine before any release.

using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Media;
using SD = System.Drawing;
using WF = System.Windows.Forms;

namespace Limelight
{
    public sealed class SelfTest
    {
        private readonly Controller _c;
        private readonly string _dir;
        private readonly List<string> _log = new List<string>();
        private readonly List<string> _failures = new List<string>();
        private double _scale = 1.0;

        public SelfTest(Controller controller, string dir)
        {
            _c = controller;
            _dir = dir;
        }

        private void Note(string name, bool ok, string detail = "")
        {
            _log.Add($"{(ok ? "PASS" : "FAIL")} {name} {detail}".TrimEnd());
            if (!ok) _failures.Add(name);
        }

        private static SD.Bitmap Capture()
        {
            var b = WF.Screen.PrimaryScreen!.Bounds;
            var bmp = new SD.Bitmap(b.Width, b.Height);
            using var g = SD.Graphics.FromImage(bmp);
            // CAPTUREBLT includes see-through (layered) windows such as our overlay.
            IntPtr screenDc = Native.GetDC(IntPtr.Zero);
            IntPtr target = g.GetHdc();
            try { Native.BitBlt(target, 0, 0, b.Width, b.Height, screenDc, b.X, b.Y, Native.SRCCOPY | Native.CAPTUREBLT); }
            finally { g.ReleaseHdc(target); Native.ReleaseDC(IntPtr.Zero, screenDc); }
            return bmp;
        }

        private SD.Bitmap Shot(string name)
        {
            var bmp = Capture();
            try { bmp.Save(Path.Combine(_dir, name + ".png"), SD.Imaging.ImageFormat.Png); }
            catch (Exception e) { _log.Add("NOTE could not save " + name + ": " + e.Message); }
            return bmp;
        }

        /// <summary>Screen pixel for a point given in the overlay's own units.</summary>
        private (int X, int Y) Px(double x, double y) => ((int)Math.Round(x * _scale), (int)Math.Round(y * _scale));

        private static string Rgb(SD.Color c) => $"({c.R},{c.G},{c.B})";

        private void MoveTo(double x, double y)
        {
            var (px, py) = Px(x, y);
            Native.SetCursorPos(px, py);
        }

        private async Task Drag(double x1, double y1, double x2, double y2)
        {
            MoveTo(x1, y1);
            await Task.Delay(120);
            Native.MouseButton(true);
            await Task.Delay(80);
            for (int i = 1; i <= 12; i++)
            {
                MoveTo(x1 + (x2 - x1) * i / 12.0, y1 + (y2 - y1) * i / 12.0);
                await Task.Delay(25);
            }
            Native.MouseButton(false);
            await Task.Delay(250);
        }

        private static async Task Chord(params uint[] keys)
        {
            foreach (var k in keys) { Native.Key(k, true); await Task.Delay(30); }
            foreach (var k in keys.Reverse()) { Native.Key(k, false); await Task.Delay(30); }
        }

        private static bool Near(SD.Color c, Color want, int tolerance = 40) =>
            Math.Abs(c.R - want.R) <= tolerance && Math.Abs(c.G - want.G) <= tolerance && Math.Abs(c.B - want.B) <= tolerance;

        public async Task<int> RunAsync()
        {
            try
            {
                Directory.CreateDirectory(_dir);
                await Body();
            }
            catch (Exception e)
            {
                Note("self-test ran to the end", false, e.ToString());
            }
            _log.Add("SELFTEST " + (_failures.Count == 0 ? "OK" : "FAILED: " + string.Join(", ", _failures)));
            try { File.WriteAllLines(Path.Combine(_dir, "selftest.txt"), _log); } catch { }
            return _failures.Count == 0 ? 0 : 1;
        }

        private async Task Body()
        {
            var s = _c.Settings;
            await Task.Delay(700);
            var screen = WF.Screen.PrimaryScreen!.Bounds;
            _log.Add($"NOTE Limelight {Program.Version}, screen {screen.Width}x{screen.Height}, .NET {Environment.Version}, settings at {_c.Store.FilePath}");
            Note("built on a supported .NET", Environment.Version.Major >= 10, Environment.Version.ToString());
            Note("shortcuts registered", _c.FailedHotKeys.Count == 0, string.Join(", ", _c.FailedHotKeys));
            Note("hidden when nothing is on", !_c.Window.IsVisible);

            // ---- cursor ring ----
            MoveTo(400, 300);
            using (var before = Capture())
            {
                _c.ToggleRing();
                await Task.Delay(600);
                _scale = VisualTreeHelper.GetDpi(_c.Window.Canvas).DpiScaleX;
                MoveTo(400, 300);
                await Task.Delay(400);
                Note("overlay shown for the ring", _c.Window.IsVisible, $"scale {_scale}");
                Note("mouse passes through while pointing", _c.Window.IsClickThrough
                     && (Native.GetExStyle(_c.Window.Handle) & Native.WS_EX_TRANSPARENT) != 0);
                using var ring = Shot("1_ring");
                var (rx, ry) = Px(400 + s.RingRadius, 300);
                var onRing = ring.GetPixel(rx, ry);
                Note("ring drawn at the pointer", onRing.R > 180 && onRing.G > 130 && onRing.B < 140, Rgb(onRing));
                _c.ToggleRing();
                await Task.Delay(300);

                // ---- spotlight ----
                _c.ToggleSpotlight();
                await Task.Delay(500);
                using var spot = Shot("2_spotlight");
                var (fx, fy) = Px(900, 600);
                var (cx, cy) = Px(400, 300);
                var farBefore = before.GetPixel(fx, fy);
                var farAfter = spot.GetPixel(fx, fy);
                var midBefore = before.GetPixel(cx + 20, cy + 20);
                var midAfter = spot.GetPixel(cx + 20, cy + 20);
                int sumBefore = farBefore.R + farBefore.G + farBefore.B, sumAfter = farAfter.R + farAfter.G + farAfter.B;
                Note("spotlight dims away from the pointer", sumBefore < 60 || sumAfter < sumBefore * 0.6,
                     $"{Rgb(farBefore)} -> {Rgb(farAfter)}");
                Note("spotlight leaves the pointer area clear",
                     Math.Abs(midBefore.R - midAfter.R) + Math.Abs(midBefore.G - midAfter.G) + Math.Abs(midBefore.B - midAfter.B) < 30,
                     $"{Rgb(midBefore)} -> {Rgb(midAfter)}");
                _c.ToggleSpotlight();
                await Task.Delay(300);
            }

            // ---- laser ----
            _c.ToggleLaser();
            for (int i = 0; i <= 10; i++) { MoveTo(300 + i * 30, 500); await Task.Delay(20); }
            await Task.Delay(120);
            using (var laser = Shot("3_laser"))
            {
                var (lx, ly) = Px(600, 500 - s.LaserDotSize * 0.35);
                var head = laser.GetPixel(lx, ly);
                Note("laser dot drawn at the pointer", head.R > 180 && head.G < 140, Rgb(head));
            }
            _c.ToggleLaser();
            await Task.Delay(300);
            Note("hidden again when all tools are off", !_c.Window.IsVisible);

            // ---- annotation, started with the real shortcut ----
            await Chord(Native.VK_CONTROL, Native.VK_MENU, 'A');
            await Task.Delay(500);
            Note("Ctrl+Alt+A turns annotation on", _c.Annotating);
            if (!_c.Annotating) _c.ToggleAnnotation();
            await Task.Delay(300);
            Note("mouse is captured while annotating", !_c.Window.IsClickThrough
                 && (Native.GetExStyle(_c.Window.Handle) & Native.WS_EX_TRANSPARENT) == 0);

            _c.SetTool(DrawingTool.Pen);
            await Drag(300, 200, 700, 200);
            Note("pen stroke drawn with the mouse", _c.Strokes.Count == 1, $"strokes {_c.Strokes.Count}");
            MoveTo(900, 650);
            await Task.Delay(200);
            using (var pen = Shot("4_pen"))
            {
                var (px, py) = Px(500, 200);
                var ink = pen.GetPixel(px, py);
                Note("ink appears on screen", Near(ink, Palette.Red, 60), Rgb(ink));
            }

            var tools = new[] { DrawingTool.Highlighter, DrawingTool.Line, DrawingTool.Arrow, DrawingTool.Rectangle, DrawingTool.Ellipse };
            for (int i = 0; i < tools.Length; i++)
            {
                _c.SetTool(tools[i]);
                double y = 260 + i * 70;
                await Drag(300, y, 700, y + 45);
            }
            Note("every tool draws", _c.Strokes.Count == 6, $"strokes {_c.Strokes.Count}");
            MoveTo(900, 650);
            await Task.Delay(200);
            Shot("5_tools").Dispose();

            await Chord(Native.VK_CONTROL, Native.VK_MENU, 'Z');
            await Task.Delay(300);
            Note("Ctrl+Alt+Z undoes the last stroke", _c.Strokes.Count == 5, $"strokes {_c.Strokes.Count}");
            await Chord(Native.VK_CONTROL, Native.VK_MENU, 'C');
            await Task.Delay(300);
            Note("Ctrl+Alt+C clears", _c.Strokes.Count == 0, $"strokes {_c.Strokes.Count}");

            // ---- whiteboard ----
            _c.ToggleWhiteboard();
            await Task.Delay(500);
            _c.SetTool(DrawingTool.Pen);
            await Drag(300, 300, 700, 420);
            MoveTo(900, 650);
            await Task.Delay(200);
            using (var board = Shot("6_whiteboard"))
            {
                var (bx, by) = Px(60, 60);
                var corner = board.GetPixel(bx, by);
                Note("whiteboard covers the screen", Near(corner, Palette.FromHex(s.WhiteboardColor, Palette.BoardWhite), 12), Rgb(corner));
            }
            await Chord(Native.VK_ESCAPE);
            await Task.Delay(400);
            Note("Esc leaves the whiteboard", !_c.WhiteboardOn);
            await Chord(Native.VK_ESCAPE);
            await Task.Delay(400);
            Note("Esc leaves annotation", !_c.Annotating);
            _c.Clear();

            // ---- auto-fade ----
            _c.ToggleAutoFade();
            _c.ToggleAnnotation();
            await Task.Delay(300);
            await Drag(300, 200, 700, 260);
            Note("fading stroke starts out drawn", _c.Strokes.Count == 1, $"strokes {_c.Strokes.Count}");
            await Task.Delay((int)((s.FadeHoldDelay + s.FadeDuration) * 1000) + 900);
            Note("ink fades away by itself", _c.Strokes.Count == 0, $"strokes {_c.Strokes.Count}");
            _c.ToggleAutoFade();
            _c.ToggleAnnotation();
            await Task.Delay(300);
            Note("hidden at the end", !_c.Window.IsVisible);

            // ---- zoom region: where the window goes (sums only, nothing on screen) ----
            var hd = new SD.Rectangle(0, 0, 1920, 1080);
            var leftish = new SD.Rectangle(100, 300, 400, 300);
            var beside = ZoomLayout.Plan(hd, leftish, 3, false);
            Note("zoom panel goes beside the selection",
                 !beside.FullScreen && Math.Abs(beside.Scale - 3) < 0.01 && hd.Contains(beside.Window)
                 && !beside.Window.IntersectsWith(leftish) && beside.Window.Left > leftish.Right,
                 $"{beside.Window} x{beside.Scale:F2}");
            var rightish = new SD.Rectangle(1500, 300, 400, 300);
            var otherSide = ZoomLayout.Plan(hd, rightish, 3, false);
            Note("zoom panel moves to the side with room",
                 !otherSide.FullScreen && hd.Contains(otherSide.Window) && !otherSide.Window.IntersectsWith(rightish)
                 && otherSide.Window.Right < rightish.Left, $"{otherSide.Window} x{otherSide.Scale:F2}");
            var huge = ZoomLayout.Plan(hd, new SD.Rectangle(100, 100, 1700, 900), 3, false);
            Note("a selection too big for a panel goes full screen", huge.FullScreen && huge.Window == hd, $"x{huge.Scale:F2}");
            var filled = ZoomLayout.Plan(hd, leftish, 3, true);
            Note("full screen zoom fills the screen", filled.FullScreen && filled.Window == hd
                 && Math.Abs(filled.Scale - 3.6) < 0.01 && filled.View.Width == 1440 && filled.View.Height == 1080,
                 $"{filled.View} x{filled.Scale:F2}");

            // ---- zoom region: the real thing, started with the real shortcut ----
            await Chord(Native.VK_CONTROL, Native.VK_MENU, 'M');
            await Task.Delay(500);
            Note("Ctrl+Alt+M starts choosing a zoom region", _c.Selecting);
            if (!_c.Selecting) _c.ToggleZoom();
            await Task.Delay(300);
            Note("mouse is captured while choosing", !_c.Window.IsClickThrough
                 && (Native.GetExStyle(_c.Window.Handle) & Native.WS_EX_TRANSPARENT) == 0);
            await Chord(Native.VK_ESCAPE);
            await Task.Delay(400);
            Note("Esc cancels choosing", !_c.Selecting && !_c.ZoomOn);

            _c.ToggleZoom();
            await Task.Delay(300);
            await Drag(300, 300, 312, 310);
            Note("a tiny drag is ignored", !_c.Selecting && !_c.ZoomOn);

            _c.ToggleZoom();
            await Task.Delay(300);
            await Drag(200, 200, 500, 380);
            await Task.Delay(500);
            Note("dragging a rectangle starts the zoom", _c.ZoomOn && !_c.Selecting, $"source {_c.ZoomSourcePixels}");
            Note("zoom window is on screen", _c.ZoomIsLive, $"window {_c.ZoomWindowBounds}");
            Note("zoom window is where it was planned", _c.ZoomWindowActualBounds == _c.ZoomWindowBounds,
                 $"planned {_c.ZoomWindowBounds}, actual {_c.ZoomWindowActualBounds}");
            Note("zoom panel does not cover what it shows", _c.ZoomOn && !_c.ZoomIsFullScreen
                 && !_c.ZoomWindowBounds.IntersectsWith(_c.ZoomSourcePixels) && screen.Contains(_c.ZoomWindowBounds));
            Note("mouse passes through while zoomed", _c.Window.IsClickThrough
                 && (Native.GetExStyle(_c.Window.Handle) & Native.WS_EX_TRANSPARENT) != 0);
            using (var zoomed = Shot("8_zoom"))
            {
                // For the record only: a test machine without a real display may not draw the
                // magnifier, and that must not stop a build.
                var w = _c.ZoomWindowBounds;
                if (!w.IsEmpty)
                {
                    var edge = zoomed.GetPixel(w.X + 1, w.Y + 1);
                    _log.Add("NOTE zoom panel edge pixel " + Rgb(edge) + (Near(edge, Palette.Yellow, 60) ? " (yellow, as expected)" : " (not yellow)"));
                }
            }
            await Chord(Native.VK_ESCAPE);
            await Task.Delay(400);
            Note("Esc closes the zoom", !_c.ZoomOn && _c.ZoomWindowBounds.IsEmpty);

            s.ZoomMode = nameof(ZoomMode.FullScreen);
            _c.ToggleZoom();
            await Task.Delay(300);
            await Drag(200, 200, 500, 380);
            await Task.Delay(500);
            Note("full screen zoom covers the screen", _c.ZoomOn && _c.ZoomIsFullScreen && _c.ZoomWindowBounds == screen,
                 $"window {_c.ZoomWindowBounds}");
            Shot("9_zoom_full").Dispose();
            await Chord(Native.VK_CONTROL, Native.VK_MENU, 'M');
            await Task.Delay(400);
            Note("Ctrl+Alt+M closes the zoom", !_c.ZoomOn);
            if (_c.ZoomOn) _c.StopZoom();
            s.ZoomMode = nameof(ZoomMode.Panel);
            await Task.Delay(300);
            Note("hidden after the zoom closes", !_c.Window.IsVisible);

            // ---- the Settings window ----
            var prefs = new PreferencesWindow(_c);
            prefs.Show();
            await Task.Delay(700);
            // Out of the way of the ring we are about to look at.
            prefs.Left = Math.Max(0, System.Windows.SystemParameters.PrimaryScreenWidth - prefs.ActualWidth - 10);
            prefs.Top = Math.Max(0, System.Windows.SystemParameters.PrimaryScreenHeight - prefs.ActualHeight - 60);
            Note("settings window opens", prefs.IsVisible && prefs.ActualHeight > 200,
                 $"{prefs.ActualWidth:F0}x{prefs.ActualHeight:F0}");
            prefs.SetSlider("RingRadius", 60);
            prefs.SetSlider("RingStrokeWidth", 8);
            prefs.SetColor("RingColor", Palette.Blue);
            prefs.SetColor("LaserColor", Palette.Green);
            prefs.SetColor("AnnotationColor", Palette.Orange);
            Note("settings window changes the settings",
                 s.RingRadius == 60 && s.RingStrokeWidth == 8 && s.RingColor == Palette.ToHex(Palette.Blue)
                 && s.LaserColor == Palette.ToHex(Palette.Green) && s.AnnotationColor == Palette.ToHex(Palette.Orange),
                 $"{s.RingRadius} {s.RingStrokeWidth} {s.RingColor} {s.LaserColor} {s.AnnotationColor}");
            prefs.SetChoice("ZoomMode", nameof(ZoomMode.FullScreen));
            prefs.SetSlider("ZoomMaxScale", 5);
            Note("settings window changes the zoom settings",
                 s.ZoomMode == nameof(ZoomMode.FullScreen) && s.ZoomMaxScale == 5, $"{s.ZoomMode} {s.ZoomMaxScale}");
            _c.ToggleRing();
            MoveTo(150, 150);
            await Task.Delay(700);
            using (var ringNow = Shot("7_settings"))
            {
                var (qx, qy) = Px(150 + 60, 150);
                var onRing = ringNow.GetPixel(qx, qy);
                Note("ring is drawn in the new color and size", onRing.B > 170 && onRing.R < 120, Rgb(onRing));
            }
            _c.ToggleRing();
            await Task.Delay(700);       // longer than the save delay
            var afterEdit = SettingsStore.Load(_c.Store.FilePath).Data;
            Note("settings window changes are saved", afterEdit.RingRadius == 60
                 && afterEdit.RingColor == Palette.ToHex(Palette.Blue), $"{afterEdit.RingRadius} {afterEdit.RingColor}");
            _c.ResetSettings();
            prefs.Refresh();
            Note("reset puts the defaults back", s.RingRadius == 30 && s.RingColor == Palette.ToHex(Palette.Yellow)
                 && s.AnnotationColor == Palette.ToHex(Palette.Red) && s.ZoomMode == nameof(ZoomMode.Panel)
                 && s.ZoomMaxScale == 3 && s.ZoomShowsOutline,
                 $"{s.RingRadius} {s.RingColor} {s.AnnotationColor} {s.ZoomMode} {s.ZoomMaxScale}");
            prefs.Close();
            await Task.Delay(300);
            Note("hidden after the settings window closes", !_c.Window.IsVisible);

            // ---- settings ----
            _c.SetInkColor(Palette.Blue);
            var reloaded = SettingsStore.Load(_c.Store.FilePath);
            Note("settings are saved", reloaded.Data.AnnotationColor == Palette.ToHex(Palette.Blue), reloaded.Data.AnnotationColor);

            // ---- a hand-edited settings file with unusable values ----
            string badPath = Path.Combine(_dir, "bad_settings.json");
            File.WriteAllText(badPath, "{\"RingRadius\": -50, \"RingStrokeWidth\": 1e9, \"LaserTrailDuration\": -1, "
                                       + "\"AnnotationWidth\": 0, \"RingColor\": null, \"LaserColor\": \"blue-ish\", \"Tool\": \"99\", "
                                       + "\"ZoomMaxScale\": 99, \"ZoomMode\": \"Sideways\"}");
            var bad = SettingsStore.Load(badPath).Data;
            Note("bad settings are pulled back into range",
                 bad.RingRadius == 5 && bad.RingStrokeWidth == 40 && bad.LaserTrailDuration == 0 && bad.AnnotationWidth == 1
                 && bad.RingColor == Palette.ToHex(Palette.Yellow) && bad.LaserColor == Palette.ToHex(Palette.Red)
                 && bad.Tool == nameof(DrawingTool.Pen) && bad.ZoomMaxScale == 8 && bad.ZoomMode == nameof(ZoomMode.Panel),
                 $"{bad.RingRadius} {bad.RingStrokeWidth} {bad.LaserTrailDuration} {bad.AnnotationWidth} {bad.RingColor} {bad.LaserColor} {bad.Tool}");

            // ---- the crash log cannot grow without limit ----
            string crashDir = Path.Combine(_dir, "crashlog_test");
            for (int i = 0; i < 500; i++) Program.LogCrash(new InvalidOperationException("self-test: repeated error"), crashDir);
            for (int i = 0; i < 500; i++) Program.LogCrash(new InvalidOperationException("self-test: error " + i), crashDir);
            long logSize = new FileInfo(Path.Combine(crashDir, "limelight_crash.txt")).Length;
            Note("crash log is capped", logSize > 0 && logSize < 20000, $"{logSize} bytes after 1000 errors");
        }
    }
}
