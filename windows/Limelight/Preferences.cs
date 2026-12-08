// Limelight for Windows - the Settings window.
// One tab per tool, with the same settings and ranges as the Mac app's Preferences
// (PreferencesView.swift). Every change applies at once and is saved.

using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using SD = System.Drawing;
using WF = System.Windows.Forms;

namespace Limelight
{
    public sealed class PreferencesWindow : Window
    {
        private readonly Controller _c;
        private readonly Dictionary<string, Slider> _sliders = new Dictionary<string, Slider>();
        private readonly Dictionary<string, Action<Color>> _colorSetters = new Dictionary<string, Action<Color>>();
        private readonly List<Action> _refreshers = new List<Action>();
        private readonly Dictionary<string, Action<string>> _choices = new Dictionary<string, Action<string>>();
        private bool _loading;

        public PreferencesWindow(Controller controller)
        {
            _c = controller;
            Title = "Limelight Settings";
            Width = 480;
            SizeToContent = SizeToContent.Height;
            ResizeMode = ResizeMode.NoResize;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Topmost = true;                 // the overlay is always on top, so this has to be too
            Background = SystemColors.ControlBrush;

            var tabs = new TabControl { Margin = new Thickness(12, 12, 12, 0), MinHeight = 250 };
            tabs.Items.Add(Tab("Ring",
                Toggle("Show the cursor ring", () => _c.RingOn, _c.ToggleRing),
                SliderRow("RingRadius", "Radius", 10, 150, 1, 0, s => s.RingRadius, (s, v) => s.RingRadius = v),
                SliderRow("RingStrokeWidth", "Line width", 1, 20, 1, 0, s => s.RingStrokeWidth, (s, v) => s.RingStrokeWidth = v),
                SliderRow("RingOpacity", "Opacity", 0.1, 1, 0.05, 2, s => s.RingOpacity, (s, v) => s.RingOpacity = v),
                ColorRow("RingColor", "Color", Palette.Yellow, s => s.RingColor, (s, v) => s.RingColor = v)));
            tabs.Items.Add(Tab("Spotlight",
                Toggle("Show the spotlight", () => _c.SpotlightOn, _c.ToggleSpotlight),
                SliderRow("SpotlightRadius", "Radius", 30, 400, 1, 0, s => s.SpotlightRadius, (s, v) => s.SpotlightRadius = v),
                SliderRow("SpotlightDimOpacity", "Darkness around it", 0.1, 0.95, 0.05, 2,
                          s => s.SpotlightDimOpacity, (s, v) => s.SpotlightDimOpacity = v)));
            tabs.Items.Add(Tab("Laser",
                Toggle("Show the laser pointer", () => _c.LaserOn, _c.ToggleLaser),
                SliderRow("LaserDotSize", "Dot size", 4, 40, 1, 0, s => s.LaserDotSize, (s, v) => s.LaserDotSize = v),
                SliderRow("LaserTrailDuration", "Trail length (seconds)", 0.1, 2, 0.05, 2,
                          s => s.LaserTrailDuration, (s, v) => s.LaserTrailDuration = v),
                ColorRow("LaserColor", "Color", Palette.Red, s => s.LaserColor, (s, v) => s.LaserColor = v)));
            tabs.Items.Add(Tab("Ink",
                ColorRow("AnnotationColor", "Ink color", Palette.Red, s => s.AnnotationColor, null),
                SliderRow("AnnotationWidth", "Pen width", 1, 30, 1, 0, s => s.AnnotationWidth, (s, v) => s.AnnotationWidth = v),
                SliderRow("HighlighterOpacity", "Highlighter opacity", 0.05, 1, 0.05, 2,
                          s => s.HighlighterOpacity, (s, v) => s.HighlighterOpacity = v),
                Hint("These apply to the next thing you draw.")));
            tabs.Items.Add(Tab("Fade",
                SliderRow("FadeHoldDelay", "Stay for (seconds)", 0.5, 10, 0.5, 1, s => s.FadeHoldDelay, (s, v) => s.FadeHoldDelay = v),
                SliderRow("FadeDuration", "Fade over (seconds)", 0.2, 5, 0.1, 1, s => s.FadeDuration, (s, v) => s.FadeDuration = v),
                Hint("Used when Auto-Fade Ink is on (Ctrl+Alt+F).")));
            tabs.Items.Add(Tab("Zoom",
                ChoiceRow("ZoomMode", "Show the zoom",
                          new[] { (nameof(ZoomMode.Panel), "In a floating panel"), (nameof(ZoomMode.FullScreen), "Full screen") },
                          s => s.ZoomMode, (s, v) => s.ZoomMode = v),
                SliderRow("ZoomMaxScale", "Largest panel zoom (x)", 1.5, 8, 0.5, 1, s => s.ZoomMaxScale, (s, v) => s.ZoomMaxScale = v),
                Toggle("Outline the area being zoomed", () => _c.Settings.ZoomShowsOutline,
                       () => { _c.Settings.ZoomShowsOutline = !_c.Settings.ZoomShowsOutline; _c.SettingsChanged(); }),
                Hint("Press Ctrl+Alt+M, then drag a rectangle around what to enlarge. Esc closes the zoom. "
                     + "The enlarged picture follows whatever scrolls under the rectangle. "
                     + "Changes here apply to the next zoom.")));

            var version = new TextBlock
            {
                Text = "Limelight " + Program.Version,
                Foreground = SystemColors.GrayTextBrush,
                VerticalAlignment = VerticalAlignment.Center,
            };
            var reset = new Button { Content = "Reset to Defaults", Padding = new Thickness(12, 4, 12, 4), Margin = new Thickness(0, 0, 8, 0) };
            reset.Click += (_, _) => { _c.ResetSettings(); Refresh(); };
            var close = new Button { Content = "Close", Padding = new Thickness(18, 4, 18, 4), IsCancel = true, IsDefault = true };
            close.Click += (_, _) => Close();
            var buttons = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
            buttons.Children.Add(reset);
            buttons.Children.Add(close);
            var bottom = new Grid { Margin = new Thickness(12) };
            bottom.Children.Add(version);
            bottom.Children.Add(buttons);

            var root = new StackPanel();
            root.Children.Add(tabs);
            root.Children.Add(bottom);
            Content = root;

            _c.StateChanged += OnControllerChanged;
            Closed += (_, _) => _c.StateChanged -= OnControllerChanged;
            Refresh();
        }

        // ---- used by the self-test, and by the controls themselves ----

        /// <summary>Move a slider as the user would. The key is the setting's name.</summary>
        internal void SetSlider(string key, double value) => _sliders[key].Value = value;

        /// <summary>Pick a color as the user would. The key is the setting's name.</summary>
        internal void SetColor(string key, Color color) => _colorSetters[key](color);

        /// <summary>Pick from a drop-down as the user would. The key is the setting's name.</summary>
        internal void SetChoice(string key, string value) => _choices[key](value);

        /// <summary>Show what the settings are now (after a reset, or a change made elsewhere).</summary>
        public void Refresh()
        {
            _loading = true;
            try { foreach (var refresh in _refreshers) refresh(); }
            finally { _loading = false; }
        }

        private void OnControllerChanged()
        {
            Refresh();
            // The overlay has just put itself on top of everything; stay above it so this
            // window can still be reached while drawing.
            var handle = new WindowInteropHelper(this).Handle;
            if (handle != IntPtr.Zero && IsVisible)
                Native.SetWindowPos(handle, Native.HWND_TOPMOST, 0, 0, 0, 0,
                                    Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE);
        }

        // ---- building blocks ----

        private static TabItem Tab(string title, params UIElement[] rows)
        {
            var panel = new StackPanel { Margin = new Thickness(16, 14, 16, 14) };
            foreach (var row in rows) panel.Children.Add(row);
            return new TabItem { Header = title, Content = panel, Padding = new Thickness(10, 3, 10, 3) };
        }

        private static Grid Row(string title)
        {
            var grid = new Grid { Margin = new Thickness(0, 0, 0, 12) };
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(150) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(52) });
            grid.Children.Add(new TextBlock { Text = title, VerticalAlignment = VerticalAlignment.Center });
            return grid;
        }

        private static UIElement Hint(string text) => new TextBlock
        {
            Text = text,
            Foreground = SystemColors.GrayTextBrush,
            TextWrapping = TextWrapping.Wrap,
        };

        /// <summary>A tick box that switches a tool on, so its settings can be seen as they change.</summary>
        private UIElement Toggle(string title, Func<bool> isOn, Action toggle)
        {
            var box = new CheckBox { Content = title, Margin = new Thickness(0, 0, 0, 14) };
            box.Click += (_, _) => { if (box.IsChecked == true != isOn()) toggle(); };
            _refreshers.Add(() => box.IsChecked = isOn());
            return box;
        }

        private UIElement SliderRow(string key, string title, double min, double max, double step, int decimals,
                                    Func<SettingsData, double> get, Action<SettingsData, double> set)
        {
            var grid = Row(title);
            var slider = new Slider
            {
                Minimum = min,
                Maximum = max,
                TickFrequency = step,
                IsSnapToTickEnabled = true,
                SmallChange = step,
                LargeChange = step * 5,
                VerticalAlignment = VerticalAlignment.Center,
            };
            var shown = new TextBlock { TextAlignment = TextAlignment.Right, VerticalAlignment = VerticalAlignment.Center };
            string Format(double v) => v.ToString("F" + decimals, System.Globalization.CultureInfo.CurrentCulture);
            slider.ValueChanged += (_, e) =>
            {
                shown.Text = Format(e.NewValue);
                if (_loading) return;
                set(_c.Settings, Math.Round(e.NewValue, 2));
                _c.SettingsChanged();
            };
            Grid.SetColumn(slider, 1);
            Grid.SetColumn(shown, 2);
            grid.Children.Add(slider);
            grid.Children.Add(shown);
            _sliders[key] = slider;
            _refreshers.Add(() =>
            {
                slider.Value = Math.Clamp(get(_c.Settings), min, max);
                shown.Text = Format(slider.Value);
            });
            return grid;
        }

        /// <summary>A drop-down of named choices. The key is the setting's name.</summary>
        private UIElement ChoiceRow(string key, string title, (string Value, string Label)[] choices,
                                    Func<SettingsData, string> get, Action<SettingsData, string> set)
        {
            var grid = Row(title);
            var box = new ComboBox { VerticalAlignment = VerticalAlignment.Center };
            foreach (var (value, label) in choices) box.Items.Add(new ComboBoxItem { Content = label, Tag = value });
            box.SelectionChanged += (_, _) =>
            {
                if (_loading || box.SelectedItem is not ComboBoxItem item) return;
                set(_c.Settings, (string)item.Tag);
                _c.SettingsChanged();
            };
            Grid.SetColumn(box, 1);
            Grid.SetColumnSpan(box, 2);
            grid.Children.Add(box);
            _choices[key] = value =>
            {
                foreach (ComboBoxItem item in box.Items)
                    if ((string)item.Tag == value) { box.SelectedItem = item; return; }
            };
            _refreshers.Add(() =>
            {
                string now = get(_c.Settings);
                foreach (ComboBoxItem item in box.Items)
                    if ((string)item.Tag == now) { box.SelectedItem = item; break; }
            });
            return grid;
        }

        /// <summary>A color: the current one, six quick choices, and "More..." for any color.
        /// With no setter given it is the ink color, which the controller looks after.</summary>
        private UIElement ColorRow(string key, string title, Color fallback,
                                   Func<SettingsData, string> get, Action<SettingsData, string>? set)
        {
            var grid = Row(title);
            var current = new Border
            {
                Width = 30,
                Height = 22,
                BorderBrush = Brushes.Gray,
                BorderThickness = new Thickness(1),
                Margin = new Thickness(0, 0, 10, 0),
                ToolTip = "The color in use",
            };

            void Apply(Color color)
            {
                if (set == null) _c.SetInkColor(color);
                else { set(_c.Settings, Palette.ToHex(color)); _c.SettingsChanged(); }
                current.Background = new SolidColorBrush(color);
            }
            _colorSetters[key] = Apply;

            var line = new StackPanel { Orientation = Orientation.Horizontal };
            line.Children.Add(current);
            var quick = new List<(string Name, Color Color)>(Palette.PenColors) { ("White", Palette.White) };
            foreach (var (name, color) in quick)
            {
                var c = color;
                var swatch = new Button
                {
                    Width = 22,
                    Height = 22,
                    Margin = new Thickness(0, 0, 4, 0),
                    Background = new SolidColorBrush(c),
                    ToolTip = name,
                    Focusable = false,
                };
                // A plain colored square: the standard button look would hide the color.
                var template = new ControlTemplate(typeof(Button));
                var face = new FrameworkElementFactory(typeof(Border));
                face.SetValue(Border.BackgroundProperty, new SolidColorBrush(c));
                face.SetValue(Border.BorderBrushProperty, Brushes.Gray);
                face.SetValue(Border.BorderThicknessProperty, new Thickness(1));
                template.VisualTree = face;
                swatch.Template = template;
                swatch.Click += (_, _) => Apply(c);
                line.Children.Add(swatch);
            }
            var more = new Button { Content = "More…", Padding = new Thickness(8, 1, 8, 1), Margin = new Thickness(6, 0, 0, 0) };
            more.Click += (_, _) =>
            {
                var now = Palette.FromHex(get(_c.Settings), fallback);
                using var dialog = new WF.ColorDialog { Color = SD.Color.FromArgb(now.R, now.G, now.B), FullOpen = true };
                if (dialog.ShowDialog(new OwnerWindow(new WindowInteropHelper(this).Handle)) == WF.DialogResult.OK)
                    Apply(Color.FromRgb(dialog.Color.R, dialog.Color.G, dialog.Color.B));
            };
            line.Children.Add(more);

            Grid.SetColumn(line, 1);
            Grid.SetColumnSpan(line, 2);
            grid.Children.Add(line);
            _refreshers.Add(() => current.Background = new SolidColorBrush(Palette.FromHex(get(_c.Settings), fallback)));
            return grid;
        }

        /// <summary>Lets the Windows color picker open in front of this window.</summary>
        private sealed class OwnerWindow : WF.IWin32Window
        {
            public OwnerWindow(IntPtr handle) { Handle = handle; }
            public IntPtr Handle { get; }
        }
    }
}
