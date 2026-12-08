// Limelight for Windows - Zoom Region: the window that shows part of the screen enlarged, live.
//
// The picture comes from the Windows magnifier control (Magnification.dll, part of Windows).
// It keeps re-reading one fixed rectangle of the screen, so whatever scrolls under that
// rectangle scrolls in the enlarged copy too. The window never takes the mouse or the
// keyboard: both go straight to the app underneath.

using System;
using SD = System.Drawing;
using WF = System.Windows.Forms;

namespace Limelight
{
    public enum ZoomMode { Panel, FullScreen }

    /// <summary>Where the zoom window goes and how much it enlarges. All in screen pixels.</summary>
    public readonly struct ZoomPlan
    {
        /// <summary>The whole zoom window, on screen.</summary>
        public readonly SD.Rectangle Window;
        /// <summary>The enlarged picture, inside that window.</summary>
        public readonly SD.Rectangle View;
        public readonly double Scale;
        public readonly bool FullScreen;

        public ZoomPlan(SD.Rectangle window, SD.Rectangle view, double scale, bool fullScreen)
        {
            Window = window; View = view; Scale = scale; FullScreen = fullScreen;
        }
    }

    public static class ZoomLayout
    {
        public const int Gap = 16;          // between the selection and the panel
        public const int Margin = 16;       // between the panel and the screen edge
        public const int Border = 3;        // the panel's colored edge
        /// <summary>A selection smaller than this on either side is a stray click.</summary>
        public const double MinSelection = 40;
        /// <summary>A panel that cannot enlarge at least this much is not worth showing.</summary>
        public const double MinPanelScale = 1.5;
        /// <summary>Below this even a full-screen zoom shows nothing new, so no zoom starts.</summary>
        public const double MinUsefulScale = 1.1;

        /// <summary>Work out the zoom window for a selection. A floating panel goes on whichever
        /// side of the selection has the most room and never covers it; when no side has room
        /// for a useful panel, or full screen was asked for, the picture fills the screen.</summary>
        public static ZoomPlan Plan(SD.Rectangle screen, SD.Rectangle source, double maxScale, bool fullScreen)
        {
            source.Intersect(screen);
            if (source.Width < 1 || source.Height < 1) source = new SD.Rectangle(screen.X, screen.Y, 1, 1);

            if (!fullScreen)
            {
                // Room for the picture on each side: right, below, left, above.
                int tall = screen.Height - 2 * Margin - 2 * Border;
                int wide = screen.Width - 2 * Margin - 2 * Border;
                var room = new (int W, int H)[]
                {
                    (screen.Right - Margin - (source.Right + Gap) - 2 * Border, tall),
                    (wide, screen.Bottom - Margin - (source.Bottom + Gap) - 2 * Border),
                    (source.Left - Gap - (screen.Left + Margin) - 2 * Border, tall),
                    (wide, source.Top - Gap - (screen.Top + Margin) - 2 * Border),
                };
                int best = -1;
                double bestScale = 0;
                for (int i = 0; i < room.Length; i++)
                {
                    double scale = Math.Min(maxScale, Math.Min(room[i].W / (double)source.Width, room[i].H / (double)source.Height));
                    if (scale > bestScale + 0.001) { bestScale = scale; best = i; }
                }
                if (best >= 0 && bestScale >= MinPanelScale)
                {
                    int viewW = Math.Max(1, (int)Math.Floor(source.Width * bestScale));
                    int viewH = Math.Max(1, (int)Math.Floor(source.Height * bestScale));
                    int w = viewW + 2 * Border, h = viewH + 2 * Border;
                    int centerX = source.Left + source.Width / 2 - w / 2;
                    int centerY = source.Top + source.Height / 2 - h / 2;
                    int x, y;
                    switch (best)
                    {
                        case 0: x = source.Right + Gap; y = centerY; break;
                        case 1: x = centerX; y = source.Bottom + Gap; break;
                        case 2: x = source.Left - Gap - w; y = centerY; break;
                        default: x = centerX; y = source.Top - Gap - h; break;
                    }
                    x = Math.Clamp(x, screen.Left + Margin, Math.Max(screen.Left + Margin, screen.Right - Margin - w));
                    y = Math.Clamp(y, screen.Top + Margin, Math.Max(screen.Top + Margin, screen.Bottom - Margin - h));
                    return new ZoomPlan(new SD.Rectangle(x, y, w, h), new SD.Rectangle(Border, Border, viewW, viewH), bestScale, false);
                }
            }

            // Full screen: as large as fits, centered, with the rest of the screen left dark.
            double fill = Math.Min(screen.Width / (double)source.Width, screen.Height / (double)source.Height);
            int fw = Math.Max(1, (int)Math.Floor(source.Width * fill));
            int fh = Math.Max(1, (int)Math.Floor(source.Height * fill));
            return new ZoomPlan(screen, new SD.Rectangle((screen.Width - fw) / 2, (screen.Height - fh) / 2, fw, fh), fill, true);
        }
    }

    /// <summary>The zoom window. A plain Windows Forms window, because the magnifier control is a
    /// child window and the see-through WPF overlay cannot hold one.</summary>
    internal sealed class ZoomWindow : WF.Form
    {
        private static bool _magnifierReady;

        private readonly ZoomPlan _plan;
        private readonly SD.Rectangle _source;
        private IntPtr _magnifier;

        public ZoomPlan Plan => _plan;
        /// <summary>True once the magnifier control exists and has been told what to show.</summary>
        public bool IsLive => _magnifier != IntPtr.Zero;

        /// <summary>Start up the Windows magnifier, once. False if this PC cannot provide it.</summary>
        public static bool EnsureMagnifier()
        {
            if (_magnifierReady) return true;
            try { _magnifierReady = Native.MagInitialize(); }
            catch (Exception) { _magnifierReady = false; }   // Magnification.dll missing or unusable
            return _magnifierReady;
        }

        public static void ReleaseMagnifier()
        {
            if (!_magnifierReady) return;
            try { Native.MagUninitialize(); } catch (Exception) { }
            _magnifierReady = false;
        }

        public ZoomWindow(SD.Rectangle source, ZoomPlan plan, SD.Color edge)
        {
            _source = source;
            _plan = plan;
            Text = "Limelight zoom";
            FormBorderStyle = WF.FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = WF.FormStartPosition.Manual;
            AutoScaleMode = WF.AutoScaleMode.None;
            // The panel's edge is this color; around a full-screen picture the screen is black.
            BackColor = plan.FullScreen ? SD.Color.Black : edge;
            Bounds = plan.Window;
        }

        protected override bool ShowWithoutActivation => true;

        protected override WF.CreateParams CreateParams
        {
            get
            {
                var cp = base.CreateParams;
                cp.Style = unchecked((int)Native.WS_POPUP);
                cp.ExStyle |= (int)(Native.WS_EX_LAYERED | Native.WS_EX_TOPMOST | Native.WS_EX_NOACTIVATE
                                    | Native.WS_EX_TRANSPARENT | Native.WS_EX_TOOLWINDOW);
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            // The magnifier control only draws inside a "layered" window that is fully opaque.
            Native.SetLayeredWindowAttributes(Handle, 0, 255, Native.LWA_ALPHA);
            Place();

            _magnifier = Native.CreateWindowEx(0, Native.WC_MAGNIFIER, "LimelightMagnifier",
                unchecked((int)(Native.WS_CHILD | Native.WS_VISIBLE | Native.MS_SHOWMAGNIFIEDCURSOR)),
                _plan.View.X, _plan.View.Y, _plan.View.Width, _plan.View.Height,
                Handle, IntPtr.Zero, Native.GetModuleHandle(null), IntPtr.Zero);
            if (_magnifier == IntPtr.Zero) return;

            var transform = new Native.MAGTRANSFORM { m00 = (float)_plan.Scale, m11 = (float)_plan.Scale, m22 = 1f };
            bool ok = Native.MagSetWindowTransform(_magnifier, ref transform);
            ok &= Native.MagSetWindowSource(_magnifier, new Native.RECT
            {
                Left = _source.Left, Top = _source.Top, Right = _source.Right, Bottom = _source.Bottom,
            });
            // Leave this window out of its own picture (it covers the source when full screen).
            Native.MagSetWindowFilterList(_magnifier, Native.MW_FILTERMODE_EXCLUDE, 1, new[] { Handle });
            if (!ok)
            {
                Native.DestroyWindow(_magnifier);
                _magnifier = IntPtr.Zero;
            }
        }

        /// <summary>Put the window exactly where planned, in screen pixels. Called again once
        /// it is showing, in case Windows Forms resized it for the display's scaling.</summary>
        public void Place()
        {
            if (!IsHandleCreated) return;
            Native.SetWindowPos(Handle, Native.HWND_TOPMOST, _plan.Window.X, _plan.Window.Y,
                                _plan.Window.Width, _plan.Window.Height, Native.SWP_NOACTIVATE);
        }

        /// <summary>Where the window really is on screen, in pixels.</summary>
        public SD.Rectangle ActualBounds
        {
            get
            {
                if (!IsHandleCreated || !Native.GetWindowRect(Handle, out var r)) return SD.Rectangle.Empty;
                return SD.Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom);
            }
        }

        /// <summary>Redraw the enlarged picture from what is on screen now.</summary>
        public void RefreshPicture()
        {
            if (_magnifier != IntPtr.Zero) Native.InvalidateRect(_magnifier, IntPtr.Zero, true);
        }

        public void BringToTop()
        {
            if (IsHandleCreated)
                Native.SetWindowPos(Handle, Native.HWND_TOPMOST, 0, 0, 0, 0,
                                    Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE);
        }

        protected override void OnHandleDestroyed(EventArgs e)
        {
            _magnifier = IntPtr.Zero;      // a child window: Windows destroys it with this one
            base.OnHandleDestroyed(e);
        }
    }
}
