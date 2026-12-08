// Limelight for Windows - the see-through, always-on-top window that everything is drawn on.

using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;

namespace Limelight
{
    /// <summary>A borderless transparent window covering the main screen.</summary>
    public sealed class OverlayWindow : Window
    {
        public OverlayCanvas Canvas { get; }
        public IntPtr Handle { get; private set; }
        public bool IsClickThrough { get; private set; } = true;

        public OverlayWindow(Controller controller)
        {
            WindowStyle = WindowStyle.None;
            AllowsTransparency = true;
            Background = Brushes.Transparent;
            Topmost = true;
            ShowInTaskbar = false;
            ShowActivated = false;
            Focusable = false;
            ResizeMode = ResizeMode.NoResize;
            WindowStartupLocation = WindowStartupLocation.Manual;
            Title = "Limelight overlay";
            FitToScreen();
            Canvas = new OverlayCanvas(controller);
            Content = Canvas;
        }

        public void FitToScreen()
        {
            Left = 0;
            Top = 0;
            Width = SystemParameters.PrimaryScreenWidth;
            Height = SystemParameters.PrimaryScreenHeight;
        }

        protected override void OnSourceInitialized(EventArgs e)
        {
            base.OnSourceInitialized(e);
            Handle = new WindowInteropHelper(this).Handle;
            ApplyStyle();
        }

        /// <summary>True: the mouse goes straight through to the apps below. False: we draw.</summary>
        public void SetClickThrough(bool on)
        {
            IsClickThrough = on;
            ApplyStyle();
        }

        private void ApplyStyle()
        {
            if (Handle == IntPtr.Zero) return;
            long style = Native.GetExStyle(Handle) | Native.WS_EX_TOOLWINDOW | Native.WS_EX_NOACTIVATE;
            if (IsClickThrough) style |= Native.WS_EX_TRANSPARENT;
            else style &= ~Native.WS_EX_TRANSPARENT;
            Native.SetExStyle(Handle, style);
        }

        public void BringToTop()
        {
            if (Handle != IntPtr.Zero)
                Native.SetWindowPos(Handle, Native.HWND_TOPMOST, 0, 0, 0, 0,
                                    Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE);
        }
    }

    /// <summary>Draws the backdrop, spotlight, ink, cursor ring and laser, and takes mouse strokes.</summary>
    public sealed class OverlayCanvas : FrameworkElement
    {
        private readonly Controller _c;
        // Nearly invisible, but enough for Windows to send us the mouse while drawing.
        private static readonly Brush HitBrush = Frozen(new SolidColorBrush(Color.FromArgb(1, 0, 0, 0)));

        public OverlayCanvas(Controller controller)
        {
            _c = controller;
            IsHitTestVisible = true;
        }

        private static T Frozen<T>(T f) where T : Freezable { f.Freeze(); return f; }

        private static Pen RoundPen(Color color, double width)
        {
            var pen = new Pen(new SolidColorBrush(color), width)
            {
                StartLineCap = PenLineCap.Round,
                EndLineCap = PenLineCap.Round,
                LineJoin = PenLineJoin.Round,
            };
            pen.Freeze();
            return pen;
        }

        protected override void OnRender(DrawingContext dc)
        {
            var bounds = new Rect(0, 0, ActualWidth, ActualHeight);
            var s = _c.Settings;

            // 1. Backdrop: an opaque board, or a hit-test film while annotating over the screen.
            if (_c.WhiteboardOn)
                dc.DrawRectangle(Frozen(new SolidColorBrush(Palette.FromHex(s.WhiteboardColor, Palette.BoardWhite))), null, bounds);
            else if (_c.Annotating)
                dc.DrawRectangle(HitBrush, null, bounds);

            // 2. Spotlight: dim everything except a circle at the cursor (drawn under the ink).
            if (_c.SpotlightOn)
            {
                var hole = new EllipseGeometry(_c.Cursor, s.SpotlightRadius, s.SpotlightRadius);
                var dim = new CombinedGeometry(GeometryCombineMode.Exclude, new RectangleGeometry(bounds), hole);
                byte alpha = (byte)Math.Round(Math.Clamp(s.SpotlightDimOpacity, 0, 1) * 255);
                dc.DrawGeometry(Frozen(new SolidColorBrush(Color.FromArgb(alpha, 0, 0, 0))), null, dim);
            }

            // 3. Ink.
            var now = DateTime.UtcNow;
            foreach (var stroke in _c.Strokes) DrawStroke(dc, stroke, _c.FadeFactor(stroke, now));
            if (_c.ActiveStroke != null) DrawStroke(dc, _c.ActiveStroke, 1.0);

            // 4. Cursor ring, with a soft glow.
            if (_c.RingOn)
            {
                var color = Palette.FromHex(s.RingColor, Palette.Yellow);
                dc.PushOpacity(Math.Clamp(s.RingOpacity, 0, 1));
                dc.DrawEllipse(null, RoundPen(Color.FromArgb(40, color.R, color.G, color.B), s.RingStrokeWidth + 10),
                               _c.Cursor, s.RingRadius, s.RingRadius);
                dc.DrawEllipse(null, RoundPen(Color.FromArgb(80, color.R, color.G, color.B), s.RingStrokeWidth + 5),
                               _c.Cursor, s.RingRadius, s.RingRadius);
                dc.DrawEllipse(null, RoundPen(color, s.RingStrokeWidth), _c.Cursor, s.RingRadius, s.RingRadius);
                dc.Pop();
            }

            // 5. Laser: a tapering, fading trail and a glowing head dot.
            if (_c.LaserOn) DrawLaser(dc, s);

            // 6. Zoom region: the dim layer and rectangle while choosing, then an outline
            //    around the part of the screen being zoomed.
            if (_c.Selecting) DrawSelection(dc, bounds);
            else if (_c.ZoomOn && s.ZoomShowsOutline && !_c.ZoomIsFullScreen) DrawZoomOutline(dc);
        }

        private static readonly Brush SelectionDim = Frozen(new SolidColorBrush(Color.FromArgb(70, 0, 0, 0)));
        private static readonly Pen ZoomEdge = RoundPen(Palette.Yellow, 2);
        private static readonly Pen ZoomEdgeShadow = RoundPen(Color.FromArgb(150, 0, 0, 0), 4);

        private void DrawSelection(DrawingContext dc, Rect bounds)
        {
            // The dim layer also catches the mouse for the drag.
            var chosen = _c.Selection;
            if (chosen == null || chosen.Value.Width < 1 || chosen.Value.Height < 1)
            {
                dc.DrawRectangle(SelectionDim, null, bounds);
                return;
            }
            // Dim everything except the rectangle, which keeps a faint film so it still takes the mouse.
            var outside = new CombinedGeometry(GeometryCombineMode.Exclude, new RectangleGeometry(bounds),
                                               new RectangleGeometry(chosen.Value));
            dc.DrawGeometry(SelectionDim, null, outside);
            dc.DrawRectangle(HitBrush, null, chosen.Value);
            dc.DrawRectangle(null, ZoomEdgeShadow, chosen.Value);
            dc.DrawRectangle(null, ZoomEdge, chosen.Value);
        }

        private void DrawZoomOutline(DrawingContext dc)
        {
            // Drawn just outside the zoomed area, so the outline is not in the enlarged picture.
            var around = _c.ZoomSource;
            around.Inflate(3, 3);
            dc.DrawRectangle(null, ZoomEdgeShadow, around);
            dc.DrawRectangle(null, ZoomEdge, around);
        }

        private static void DrawStroke(DrawingContext dc, Stroke stroke, double fade)
        {
            if (fade <= 0) return;
            var geometry = stroke.Cached ?? StrokeGeometry.Build(stroke);
            double opacity = stroke.Opacity * fade;
            if (opacity < 1) dc.PushOpacity(opacity);
            dc.DrawGeometry(null, RoundPen(stroke.Color, stroke.Width), geometry);
            if (opacity < 1) dc.Pop();
        }

        private void DrawLaser(DrawingContext dc, SettingsData s)
        {
            IReadOnlyList<LaserSample> samples = _c.LaserSamples;
            if (samples.Count == 0 || s.LaserTrailDuration <= 0) return;
            var color = Palette.FromHex(s.LaserColor, Palette.Red);
            double d = s.LaserDotSize;
            var now = DateTime.UtcNow;
            for (int i = 1; i < samples.Count; i++)
            {
                double age = (now - samples[i].Time).TotalSeconds;
                double t = Math.Max(0, 1 - age / s.LaserTrailDuration);   // 1 newest, 0 oldest
                if (t <= 0) continue;
                byte alpha = (byte)Math.Round(t * t * 255);
                dc.DrawLine(RoundPen(Color.FromArgb(alpha, color.R, color.G, color.B), d * (0.2 + 0.8 * t)),
                            samples[i - 1].Point, samples[i].Point);
            }
            var head = samples[samples.Count - 1].Point;
            var glow = new RadialGradientBrush(Color.FromArgb(150, color.R, color.G, color.B),
                                               Color.FromArgb(0, color.R, color.G, color.B));
            glow.Freeze();
            dc.DrawEllipse(glow, null, head, d / 2 + 8, d / 2 + 8);
            dc.DrawEllipse(Frozen(new SolidColorBrush(color)), null, head, d / 2, d / 2);
            dc.DrawEllipse(Frozen(new SolidColorBrush(Color.FromArgb(230, 255, 255, 255))), null, head, d * 0.225, d * 0.225);
        }

        // ---- drawing with the mouse ----
        protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e)
        {
            if (_c.Selecting)
            {
                CaptureMouse();
                _c.BeginSelection(e.GetPosition(this));
                e.Handled = true;
                return;
            }
            if (!_c.DrawingActive) return;
            CaptureMouse();
            _c.BeginStroke(e.GetPosition(this));
            e.Handled = true;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            if (_c.Selecting)
            {
                if (e.LeftButton == MouseButtonState.Pressed) _c.ContinueSelection(e.GetPosition(this));
                return;
            }
            if (_c.ActiveStroke != null && e.LeftButton == MouseButtonState.Pressed)
                _c.ContinueStroke(e.GetPosition(this));
        }

        protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
        {
            if (_c.Selecting)
            {
                // Finish the selection first, then let go of the mouse: letting go is also
                // how a drag is cancelled (see OnLostMouseCapture).
                _c.EndSelection(e.GetPosition(this));
                ReleaseMouseCapture();
                return;
            }
            if (_c.ActiveStroke != null) _c.EndStroke(e.GetPosition(this));
            ReleaseMouseCapture();
        }

        protected override void OnLostMouseCapture(MouseEventArgs e)
        {
            if (_c.Selecting && _c.Selection != null) _c.EndSelection(null);   // the drag was interrupted
            if (_c.ActiveStroke != null) _c.EndStroke(null);
        }
    }

    public readonly struct LaserSample
    {
        public readonly Point Point;
        public readonly DateTime Time;
        public LaserSample(Point point, DateTime time) { Point = point; Time = time; }
    }
}
