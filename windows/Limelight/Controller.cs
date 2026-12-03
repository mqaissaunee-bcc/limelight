// Limelight for Windows - the brain: what is switched on, the ink, the shortcuts.
// Behaviour follows the Mac app's OverlayController.swift.

using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;

namespace Limelight
{
    public enum HotKeyAction
    {
        ToggleAnnotation, ToggleRing, ToggleSpotlight, ToggleLaser, ToggleWhiteboard,
        ToggleAutoFade, CycleTool, Undo, Clear,
    }

    public sealed class Controller
    {
        /// <summary>The same letters as the Mac app, with Ctrl+Alt in place of Control+Option.</summary>
        public static readonly (HotKeyAction Action, string Title, char Key)[] HotKeys =
        {
            (HotKeyAction.ToggleAnnotation, "Annotation", 'A'),
            (HotKeyAction.ToggleRing, "Cursor Ring", 'R'),
            (HotKeyAction.ToggleSpotlight, "Spotlight", 'S'),
            (HotKeyAction.ToggleLaser, "Laser", 'L'),
            (HotKeyAction.ToggleWhiteboard, "Whiteboard", 'W'),
            (HotKeyAction.ToggleAutoFade, "Auto-Fade Ink", 'F'),
            (HotKeyAction.CycleTool, "Cycle Tool", 'T'),
            (HotKeyAction.Undo, "Undo", 'Z'),
            (HotKeyAction.Clear, "Clear", 'C'),
        };
        private const int EscapeHotKeyId = 900;

        public SettingsStore Store { get; }
        public SettingsData Settings => Store.Data;
        public OverlayWindow Window { get; private set; } = null!;

        public bool RingOn { get; private set; }
        public bool SpotlightOn { get; private set; }
        public bool LaserOn { get; private set; }
        public bool Annotating { get; private set; }
        public bool WhiteboardOn { get; private set; }
        public bool AutoFade { get; private set; }
        public DrawingTool Tool { get; private set; } = DrawingTool.Pen;
        public bool DrawingActive => Annotating || WhiteboardOn;

        public List<Stroke> Strokes { get; } = new List<Stroke>();
        public Stroke? ActiveStroke { get; private set; }
        public Point Cursor { get; private set; }
        public IReadOnlyList<LaserSample> LaserSamples => _laser;
        public List<string> FailedHotKeys { get; } = new List<string>();

        /// <summary>Raised when something a menu shows has changed.</summary>
        public event Action? StateChanged;
        /// <summary>Raised with a short message worth telling the user.</summary>
        public event Action<string>? Notice;

        private readonly List<LaserSample> _laser = new List<LaserSample>();
        private readonly DispatcherTimer _timer;
        private readonly DispatcherTimer _saveTimer;
        private HwndSource? _messages;
        private bool _escapeRegistered;
        private bool _annotatingBeforeBoard;
        private string? _inkBeforeBoard;
        private bool _dirty;

        public Controller(SettingsStore store)
        {
            Store = store;
            if (Enum.TryParse<DrawingTool>(Settings.Tool, out var tool)) Tool = tool;
            _timer = new DispatcherTimer(DispatcherPriority.Render) { Interval = TimeSpan.FromMilliseconds(15) };
            _timer.Tick += (_, _) => Tick();
            // Sliders in the Settings window change a value many times a second; write the
            // file once they have been still for a moment.
            _saveTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(400) };
            _saveTimer.Tick += (_, _) => { _saveTimer.Stop(); Store.Save(); };
        }

        /// <summary>A setting was changed in the Settings window: redraw now, save shortly.</summary>
        public void SettingsChanged()
        {
            Settings.Sanitize();
            _saveTimer.Stop();
            _saveTimer.Start();
            Invalidate();
        }

        public void ResetSettings()
        {
            Settings.ResetToDefaults();
            Tool = DrawingTool.Pen;
            _inkBeforeBoard = null;
            if (WhiteboardOn) AdaptInkToBackdrop();
            _saveTimer.Stop();
            Store.Save();
            UpdateOverlay();
        }

        public void Start()
        {
            Window = new OverlayWindow(this);
            new WindowInteropHelper(Window).EnsureHandle();
            var p = new HwndSourceParameters("LimelightMessages") { ParentWindow = Native.HWND_MESSAGE, Width = 0, Height = 0 };
            _messages = new HwndSource(p);
            _messages.AddHook(OnMessage);
            foreach (var (action, title, key) in HotKeys)
            {
                if (!Native.RegisterHotKey(_messages.Handle, (int)action + 1,
                        Native.MOD_CONTROL | Native.MOD_ALT | Native.MOD_NOREPEAT, key))
                    FailedHotKeys.Add($"Ctrl+Alt+{key} ({title})");
            }
            SystemEvents_Attach();
        }

        private void SystemEvents_Attach()
        {
            Microsoft.Win32.SystemEvents.DisplaySettingsChanged += (_, _) =>
                Window.Dispatcher.BeginInvoke(new Action(() => { Window.FitToScreen(); Invalidate(); }));
        }

        public void Shutdown()
        {
            _timer.Stop();
            if (_saveTimer.IsEnabled) { _saveTimer.Stop(); Store.Save(); }
            if (_messages != null)
            {
                foreach (var (action, _, _) in HotKeys) Native.UnregisterHotKey(_messages.Handle, (int)action + 1);
                if (_escapeRegistered) Native.UnregisterHotKey(_messages.Handle, EscapeHotKeyId);
                _messages.Dispose();
                _messages = null;
            }
            Window.Close();
        }

        private IntPtr OnMessage(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
        {
            if (msg == Native.WM_HOTKEY)
            {
                int id = wParam.ToInt32();
                if (id == EscapeHotKeyId) Escape();
                else if (id >= 1 && id <= HotKeys.Length) Perform((HotKeyAction)(id - 1));
                handled = true;
            }
            return IntPtr.Zero;
        }

        public void Perform(HotKeyAction action)
        {
            switch (action)
            {
                case HotKeyAction.ToggleAnnotation: ToggleAnnotation(); break;
                case HotKeyAction.ToggleRing: ToggleRing(); break;
                case HotKeyAction.ToggleSpotlight: ToggleSpotlight(); break;
                case HotKeyAction.ToggleLaser: ToggleLaser(); break;
                case HotKeyAction.ToggleWhiteboard: ToggleWhiteboard(); break;
                case HotKeyAction.ToggleAutoFade: ToggleAutoFade(); break;
                case HotKeyAction.CycleTool: CycleTool(); break;
                case HotKeyAction.Undo: Undo(); break;
                case HotKeyAction.Clear: Clear(); break;
            }
        }

        // ---- pointer tools ----
        public void ToggleRing() { RingOn = !RingOn; UpdateOverlay(); }
        public void ToggleSpotlight() { SpotlightOn = !SpotlightOn; UpdateOverlay(); }
        public void ToggleLaser() { LaserOn = !LaserOn; _laser.Clear(); UpdateOverlay(); }

        // ---- annotation ----
        public void ToggleAnnotation() { Annotating = !Annotating; UpdateOverlay(); }

        /// <summary>Esc leaves the board if one is up, otherwise leaves annotation.</summary>
        public void Escape()
        {
            if (WhiteboardOn) HideWhiteboard();
            else if (Annotating) { Annotating = false; UpdateOverlay(); }
        }

        // ---- whiteboard ----
        public void ToggleWhiteboard() { if (WhiteboardOn) HideWhiteboard(); else ShowWhiteboard(); }

        private void ShowWhiteboard()
        {
            // The board is a drawing surface, so annotation comes on with it; the earlier
            // state and ink colour are put back when the board is dismissed.
            _annotatingBeforeBoard = Annotating;
            _inkBeforeBoard ??= Settings.AnnotationColor;
            WhiteboardOn = true;
            Annotating = true;
            AdaptInkToBackdrop();
            UpdateOverlay();
        }

        private void HideWhiteboard()
        {
            WhiteboardOn = false;
            Annotating = _annotatingBeforeBoard;
            if (_inkBeforeBoard != null) { Settings.AnnotationColor = _inkBeforeBoard; _inkBeforeBoard = null; }
            UpdateOverlay();
        }

        public void SetWhiteboardColor(Color color)
        {
            Settings.WhiteboardColor = Palette.ToHex(color);
            if (WhiteboardOn) AdaptInkToBackdrop();
            Store.Save();
            UpdateOverlay();
        }

        private void AdaptInkToBackdrop()
        {
            var backdrop = Palette.FromHex(Settings.WhiteboardColor, Palette.BoardWhite);
            var ink = Palette.FromHex(Settings.AnnotationColor, Palette.Red);
            if (Palette.IsLight(backdrop)) { if (Palette.IsLight(ink)) Settings.AnnotationColor = Palette.ToHex(Palette.Red); }
            else if (!Palette.IsLight(ink)) Settings.AnnotationColor = Palette.ToHex(Palette.White);
        }

        // ---- ink ----
        public void SetInkColor(Color color)
        {
            Settings.AnnotationColor = Palette.ToHex(color);
            if (WhiteboardOn) _inkBeforeBoard = null;    // a colour chosen on the board is kept afterwards
            Store.Save();
            StateChanged?.Invoke();
        }

        public void SetTool(DrawingTool tool)
        {
            Tool = tool;
            Settings.Tool = tool.ToString();
            Store.Save();
            StateChanged?.Invoke();
        }

        public void CycleTool()
        {
            var all = (DrawingTool[])Enum.GetValues(typeof(DrawingTool));
            SetTool(all[(Array.IndexOf(all, Tool) + 1) % all.Length]);
            Notice?.Invoke("Tool: " + Tool);
        }

        public void ToggleAutoFade()
        {
            AutoFade = !AutoFade;
            Notice?.Invoke(AutoFade ? "Auto-fade ink on" : "Auto-fade ink off");
            StateChanged?.Invoke();
        }

        public void Undo()
        {
            if (Strokes.Count > 0) Strokes.RemoveAt(Strokes.Count - 1);
            UpdateOverlay();
        }

        public void Clear()
        {
            Strokes.Clear();
            ActiveStroke = null;
            UpdateOverlay();
        }

        public void BeginStroke(Point at)
        {
            bool highlighter = Tool == DrawingTool.Highlighter;
            ActiveStroke = new Stroke
            {
                Tool = Tool,
                Color = Palette.FromHex(Settings.AnnotationColor, Palette.Red),
                Width = highlighter ? Settings.AnnotationWidth * StrokeGeometry.HighlighterWidthMultiple : Settings.AnnotationWidth,
                Opacity = highlighter ? Math.Clamp(Settings.HighlighterOpacity, 0.05, 1) : 1.0,
                Start = at,
                End = at,
            };
            ActiveStroke.Points.Add(at);
            Invalidate();
        }

        public void ContinueStroke(Point at)
        {
            if (ActiveStroke == null) return;
            if (ActiveStroke.IsFreehand) ActiveStroke.Points.Add(at);
            ActiveStroke.End = at;
            Invalidate();
        }

        public void EndStroke(Point? at)
        {
            var stroke = ActiveStroke;
            if (stroke == null) return;
            ActiveStroke = null;
            if (at.HasValue)
            {
                if (stroke.IsFreehand) stroke.Points.Add(at.Value);
                stroke.End = at.Value;
            }
            if (!stroke.IsTrivial)
            {
                stroke.Cached = StrokeGeometry.Build(stroke);
                stroke.CompletedAt = DateTime.UtcNow;
                stroke.Fades = AutoFade;     // only strokes finished while the mode is on fade
                Strokes.Add(stroke);
            }
            UpdateOverlay();
        }

        /// <summary>1 while a stroke is fully shown, falling to 0 as it fades out.</summary>
        public double FadeFactor(Stroke stroke, DateTime now)
        {
            if (!stroke.Fades) return 1.0;
            double age = (now - stroke.CompletedAt).TotalSeconds - Settings.FadeHoldDelay;
            if (age <= 0) return 1.0;
            return Math.Max(0, 1 - age / Math.Max(0.05, Settings.FadeDuration));
        }

        // ---- keeping the window in step ----
        private bool NeedsTimer => RingOn || SpotlightOn || LaserOn || Strokes.Any(s => s.Fades);
        public bool OverlayNeeded => RingOn || SpotlightOn || LaserOn || DrawingActive || Strokes.Count > 0;

        public void UpdateOverlay()
        {
            if (OverlayNeeded)
            {
                Window.SetClickThrough(!DrawingActive);
                Window.Cursor = DrawingActive ? Cursors.Pen : Cursors.Arrow;
                if (!Window.IsVisible) Window.Show();
                Window.BringToTop();
                ReadCursor();
            }
            else if (Window.IsVisible)
            {
                Window.Hide();
            }
            SetEscapeHotKey(DrawingActive);
            if (NeedsTimer) _timer.Start(); else _timer.Stop();
            Invalidate();
            StateChanged?.Invoke();
        }

        private void SetEscapeHotKey(bool on)
        {
            if (_messages == null || on == _escapeRegistered) return;
            if (on) _escapeRegistered = Native.RegisterHotKey(_messages.Handle, EscapeHotKeyId, Native.MOD_NOREPEAT, Native.VK_ESCAPE);
            else { Native.UnregisterHotKey(_messages.Handle, EscapeHotKeyId); _escapeRegistered = false; }
        }

        private void Invalidate()
        {
            _dirty = false;
            Window.Canvas.InvalidateVisual();
        }

        private bool ReadCursor()
        {
            if (!Native.GetCursorPos(out var p)) return false;
            try
            {
                var at = Window.Canvas.PointFromScreen(new Point(p.X, p.Y));
                if (at == Cursor) return false;
                Cursor = at;
                return true;
            }
            catch (InvalidOperationException) { return false; }   // window not on screen yet
        }

        private void Tick()
        {
            var now = DateTime.UtcNow;
            if (ReadCursor()) _dirty = true;

            if (LaserOn)
            {
                if (_laser.Count == 0 || _laser[_laser.Count - 1].Point != Cursor) _laser.Add(new LaserSample(Cursor, now));
                int before = _laser.Count;
                _laser.RemoveAll(s => (now - s.Time).TotalSeconds > Settings.LaserTrailDuration);
                if (_laser.Count == 0) _laser.Add(new LaserSample(Cursor, now));   // the head dot stays put
                if (_laser.Count > 1 || before != _laser.Count) _dirty = true;     // the trail is still fading
            }

            if (Strokes.Any(s => s.Fades))
            {
                int removed = Strokes.RemoveAll(s => s.Fades && FadeFactor(s, now) <= 0);
                _dirty = true;
                if (removed > 0) { UpdateOverlay(); return; }
            }

            if (_dirty) Invalidate();
        }
    }
}
