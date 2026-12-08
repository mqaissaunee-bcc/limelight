// Limelight for Windows - settings, tools and stroke data.
// The values and behaviours here mirror the Mac app (Settings.swift, DrawingTool.swift,
// StrokePath.swift) so both versions feel the same.

using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using System.Windows;
using System.Windows.Media;

namespace Limelight
{
    public enum DrawingTool { Pen, Highlighter, Line, Arrow, Rectangle, Ellipse }

    public static class Palette
    {
        public static readonly Color Red = Rgb(1.0, 0.231, 0.188);
        public static readonly Color Orange = Rgb(1.0, 0.584, 0.0);
        public static readonly Color Yellow = Rgb(1.0, 0.8, 0.0);
        public static readonly Color Green = Rgb(0.204, 0.780, 0.349);
        public static readonly Color Blue = Rgb(0.0, 0.478, 1.0);
        public static readonly Color White = Rgb(1, 1, 1);

        public static readonly Color BoardWhite = Rgb(0.98, 0.98, 0.98);
        public static readonly Color BoardBlack = Rgb(0.08, 0.08, 0.09);
        public static readonly Color BoardGreen = Rgb(0.13, 0.28, 0.22);

        public static readonly (string Name, Color Color)[] PenColors =
        {
            ("Red", Red), ("Orange", Orange), ("Yellow", Yellow), ("Green", Green), ("Blue", Blue),
        };

        public static readonly (string Name, Color Color)[] Boards =
        {
            ("Whiteboard", BoardWhite), ("Blackboard", BoardBlack), ("Chalkboard", BoardGreen),
        };

        public static Color Rgb(double r, double g, double b) =>
            Color.FromRgb((byte)Math.Round(r * 255), (byte)Math.Round(g * 255), (byte)Math.Round(b * 255));

        public static string ToHex(Color c) => $"#{c.R:X2}{c.G:X2}{c.B:X2}";

        public static Color FromHex(string? hex, Color fallback)
        {
            try
            {
                if (string.IsNullOrWhiteSpace(hex)) return fallback;
                var h = hex.Trim().TrimStart('#');
                if (h.Length != 6) return fallback;
                return Color.FromRgb(Convert.ToByte(h.Substring(0, 2), 16), Convert.ToByte(h.Substring(2, 2), 16),
                                     Convert.ToByte(h.Substring(4, 2), 16));
            }
            catch { return fallback; }
        }

        /// <summary>Same test as the Mac app: relative luminance above 0.6.</summary>
        public static bool IsLight(Color c) => (0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B) / 255.0 > 0.6;
    }

    /// <summary>User settings. Property names are the JSON keys.</summary>
    public sealed class SettingsData
    {
        // Cursor ring
        public double RingRadius { get; set; } = 30;
        public double RingStrokeWidth { get; set; } = 4;
        public string RingColor { get; set; } = Palette.ToHex(Palette.Yellow);
        public double RingOpacity { get; set; } = 0.9;

        // Spotlight
        public double SpotlightRadius { get; set; } = 100;
        public double SpotlightDimOpacity { get; set; } = 0.65;

        // Laser
        public double LaserDotSize { get; set; } = 10;
        public string LaserColor { get; set; } = Palette.ToHex(Palette.Red);
        public double LaserTrailDuration { get; set; } = 0.4;

        // Ink
        public string AnnotationColor { get; set; } = Palette.ToHex(Palette.Red);
        public double AnnotationWidth { get; set; } = 4;
        public double HighlighterOpacity { get; set; } = 0.35;

        // Auto-fade
        public double FadeHoldDelay { get; set; } = 2.5;
        public double FadeDuration { get; set; } = 1.0;

        // Whiteboard
        public string WhiteboardColor { get; set; } = Palette.ToHex(Palette.BoardWhite);

        public string Tool { get; set; } = nameof(DrawingTool.Pen);

        // Zoom region
        /// <summary>"Panel" (a floating panel beside the selection) or "FullScreen".</summary>
        public string ZoomMode { get; set; } = nameof(Limelight.ZoomMode.Panel);
        /// <summary>The most a floating panel enlarges. A full-screen zoom always fills the screen.</summary>
        public double ZoomMaxScale { get; set; } = 3;
        /// <summary>Outline the part of the screen being zoomed.</summary>
        public bool ZoomShowsOutline { get; set; } = true;

        /// <summary>Pull every value back into a usable range. The file can be edited by hand,
        /// and a negative width or a missing colour must not stop the overlay drawing.</summary>
        public void Sanitize()
        {
            var d = new SettingsData();
            RingRadius = Keep(RingRadius, 5, 300, d.RingRadius);
            RingStrokeWidth = Keep(RingStrokeWidth, 1, 40, d.RingStrokeWidth);
            RingOpacity = Keep(RingOpacity, 0.05, 1, d.RingOpacity);
            SpotlightRadius = Keep(SpotlightRadius, 20, 1000, d.SpotlightRadius);
            SpotlightDimOpacity = Keep(SpotlightDimOpacity, 0, 1, d.SpotlightDimOpacity);
            LaserDotSize = Keep(LaserDotSize, 2, 100, d.LaserDotSize);
            LaserTrailDuration = Keep(LaserTrailDuration, 0, 5, d.LaserTrailDuration);
            AnnotationWidth = Keep(AnnotationWidth, 1, 60, d.AnnotationWidth);
            HighlighterOpacity = Keep(HighlighterOpacity, 0.05, 1, d.HighlighterOpacity);
            FadeHoldDelay = Keep(FadeHoldDelay, 0, 60, d.FadeHoldDelay);
            FadeDuration = Keep(FadeDuration, 0.05, 30, d.FadeDuration);
            ZoomMaxScale = Keep(ZoomMaxScale, 1.5, 8, d.ZoomMaxScale);

            RingColor = Palette.ToHex(Palette.FromHex(RingColor, Palette.Yellow));
            LaserColor = Palette.ToHex(Palette.FromHex(LaserColor, Palette.Red));
            AnnotationColor = Palette.ToHex(Palette.FromHex(AnnotationColor, Palette.Red));
            WhiteboardColor = Palette.ToHex(Palette.FromHex(WhiteboardColor, Palette.BoardWhite));
            if (!Enum.TryParse<DrawingTool>(Tool, out var tool) || !Enum.IsDefined(typeof(DrawingTool), tool))
                Tool = nameof(DrawingTool.Pen);
            if (!Enum.TryParse<ZoomMode>(ZoomMode, out var zoom) || !Enum.IsDefined(typeof(ZoomMode), zoom))
                ZoomMode = nameof(Limelight.ZoomMode.Panel);
        }

        /// <summary>Put every setting back to what a fresh install has.</summary>
        public void ResetToDefaults()
        {
            var fresh = new SettingsData();
            foreach (var p in typeof(SettingsData).GetProperties())
                if (p.CanRead && p.CanWrite) p.SetValue(this, p.GetValue(fresh));
        }

        private static double Keep(double value, double low, double high, double fallback) =>
            double.IsFinite(value) ? Math.Clamp(value, low, high) : fallback;
    }

    public sealed class SettingsStore
    {
        private const string PortableName = "limelight_settings.json";
        private static readonly JsonSerializerOptions Json = new JsonSerializerOptions { WriteIndented = true };

        public SettingsData Data { get; private set; } = new SettingsData();
        public string FilePath { get; private set; } = "";

        public static string AppFolder =>
            Path.GetDirectoryName(Environment.ProcessPath ?? AppContext.BaseDirectory) ?? AppContext.BaseDirectory;

        /// <summary>Beside the app: for a USB drive, or a PC that is wiped on restart.</summary>
        public static string PortablePath => Path.Combine(AppFolder, PortableName);

        public static string UserPath => Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Limelight", "settings.json");

        public bool IsPortable =>
            string.Equals(Path.GetFullPath(FilePath), Path.GetFullPath(PortablePath), StringComparison.OrdinalIgnoreCase);

        public static SettingsStore Load(string? overridePath = null)
        {
            var store = new SettingsStore();
            store.FilePath = overridePath ?? (File.Exists(PortablePath) ? PortablePath : UserPath);
            try
            {
                if (File.Exists(store.FilePath))
                    store.Data = JsonSerializer.Deserialize<SettingsData>(File.ReadAllText(store.FilePath), Json)
                                 ?? new SettingsData();
            }
            catch { store.Data = new SettingsData(); }   // unreadable file: start from defaults
            store.Data.Sanitize();
            return store;
        }

        public bool Save()
        {
            try
            {
                var dir = Path.GetDirectoryName(FilePath);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                File.WriteAllText(FilePath, JsonSerializer.Serialize(Data, Json));
                return true;
            }
            catch { return false; }
        }

        /// <summary>Move the settings file beside the app (true) or back to the user folder.</summary>
        public bool SetPortable(bool on)
        {
            var old = FilePath;
            FilePath = on ? PortablePath : UserPath;
            if (!Save()) { FilePath = old; return false; }
            if (!on)
            {
                try { if (File.Exists(PortablePath)) File.Delete(PortablePath); } catch { }
            }
            return true;
        }
    }

    /// <summary>One drawn mark. Freehand tools use Points; the shapes use Start and End.</summary>
    public sealed class Stroke
    {
        public DrawingTool Tool;
        public Color Color;
        public double Width;
        public double Opacity = 1.0;
        public List<Point> Points = new List<Point>();
        public Point Start, End;
        public bool Fades;
        public DateTime CompletedAt;
        public Geometry? Cached;

        public bool IsFreehand => Tool == DrawingTool.Pen || Tool == DrawingTool.Highlighter;

        /// <summary>A stroke the user barely moved is treated as a stray click, as on the Mac.</summary>
        public bool IsTrivial
        {
            get
            {
                if (IsFreehand) return Points.Count < 2;
                return Math.Abs(End.X - Start.X) < 2 && Math.Abs(End.Y - Start.Y) < 2;
            }
        }
    }

    public static class StrokeGeometry
    {
        public const double ArrowheadLength = 18;
        public const double ArrowheadAngle = Math.PI / 7;
        public const double HighlighterWidthMultiple = 4.5;

        public static Geometry Build(Stroke s)
        {
            var g = new StreamGeometry();
            using (var ctx = g.Open())
            {
                switch (s.Tool)
                {
                    case DrawingTool.Pen:
                    case DrawingTool.Highlighter:
                        if (s.Points.Count > 0)
                        {
                            ctx.BeginFigure(s.Points[0], false, false);
                            if (s.Points.Count == 1) ctx.LineTo(s.Points[0], true, true);
                            else ctx.PolyLineTo(s.Points.GetRange(1, s.Points.Count - 1), true, true);
                        }
                        break;
                    case DrawingTool.Line:
                    case DrawingTool.Arrow:
                        ctx.BeginFigure(s.Start, false, false);
                        ctx.LineTo(s.End, true, true);
                        if (s.Tool == DrawingTool.Arrow)
                        {
                            // An open "V" at the end point, opening back toward the start.
                            double angle = Math.Atan2(s.End.Y - s.Start.Y, s.End.X - s.Start.X);
                            var left = new Point(s.End.X - ArrowheadLength * Math.Cos(angle - ArrowheadAngle),
                                                 s.End.Y - ArrowheadLength * Math.Sin(angle - ArrowheadAngle));
                            var right = new Point(s.End.X - ArrowheadLength * Math.Cos(angle + ArrowheadAngle),
                                                  s.End.Y - ArrowheadLength * Math.Sin(angle + ArrowheadAngle));
                            ctx.BeginFigure(left, false, false);
                            ctx.LineTo(s.End, true, true);
                            ctx.LineTo(right, true, true);
                        }
                        break;
                    case DrawingTool.Rectangle:
                        {
                            var r = new Rect(s.Start, s.End);
                            ctx.BeginFigure(r.TopLeft, false, true);
                            ctx.LineTo(r.TopRight, true, true);
                            ctx.LineTo(r.BottomRight, true, true);
                            ctx.LineTo(r.BottomLeft, true, true);
                        }
                        break;
                    case DrawingTool.Ellipse:
                        {
                            var r = new Rect(s.Start, s.End);
                            var c = new Point(r.X + r.Width / 2, r.Y + r.Height / 2);
                            var rx = r.Width / 2;
                            var ry = r.Height / 2;
                            ctx.BeginFigure(new Point(c.X - rx, c.Y), false, true);
                            ctx.ArcTo(new Point(c.X + rx, c.Y), new Size(rx, ry), 0, false, SweepDirection.Clockwise, true, true);
                            ctx.ArcTo(new Point(c.X - rx, c.Y), new Size(rx, ry), 0, false, SweepDirection.Clockwise, true, true);
                        }
                        break;
                }
            }
            g.Freeze();
            return g;
        }
    }
}
