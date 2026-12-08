// Limelight for Windows - the icon near the clock, and its menu.

using System;
using System.Linq;
using SD = System.Drawing;
using WF = System.Windows.Forms;

namespace Limelight
{
    public sealed class Tray : IDisposable
    {
        private readonly Controller _c;
        private readonly WF.NotifyIcon _icon;
        private readonly Action _quit;
        private PreferencesWindow? _settings;

        public Tray(Controller controller, Action quit)
        {
            _c = controller;
            _quit = quit;
            _icon = new WF.NotifyIcon
            {
                Icon = MakeIcon(),
                Text = "Limelight " + Program.Version,
                Visible = true,
                ContextMenuStrip = new WF.ContextMenuStrip(),
            };
            _icon.ContextMenuStrip.Opening += (_, _) => Rebuild();
            _icon.MouseClick += (_, e) => { if (e.Button == WF.MouseButtons.Left) ShowMenu(); };
            _c.Notice += text => Balloon(text, 1500);
            Rebuild();
        }

        private void ShowMenu()
        {
            // Left-click opens the same menu as right-click.
            var method = typeof(WF.NotifyIcon).GetMethod("ShowContextMenu",
                System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.NonPublic);
            method?.Invoke(_icon, null);
        }

        public void Balloon(string text, int milliseconds = 4000)
        {
            try { _icon.ShowBalloonTip(milliseconds, "Limelight", text, WF.ToolTipIcon.None); } catch { }
        }

        private static string Shortcut(HotKeyAction action)
        {
            var key = Controller.HotKeys.First(h => h.Action == action).Key;
            return "Ctrl+Alt+" + key;
        }

        private WF.ToolStripMenuItem Item(string text, Action onClick, bool isChecked = false, HotKeyAction? action = null)
        {
            var item = new WF.ToolStripMenuItem(text) { Checked = isChecked };
            if (action.HasValue) item.ShortcutKeyDisplayString = Shortcut(action.Value);
            item.Click += (_, _) => onClick();
            return item;
        }

        private void Rebuild()
        {
            var menu = _icon.ContextMenuStrip!;
            menu.Items.Clear();
            menu.Items.Add(new WF.ToolStripMenuItem("Limelight " + Program.Version) { Enabled = false });
            menu.Items.Add(new WF.ToolStripSeparator());
            menu.Items.Add(Item("Annotation", _c.ToggleAnnotation, _c.Annotating, HotKeyAction.ToggleAnnotation));
            menu.Items.Add(Item("Cursor Ring", _c.ToggleRing, _c.RingOn, HotKeyAction.ToggleRing));
            menu.Items.Add(Item("Spotlight", _c.ToggleSpotlight, _c.SpotlightOn, HotKeyAction.ToggleSpotlight));
            menu.Items.Add(Item("Laser", _c.ToggleLaser, _c.LaserOn, HotKeyAction.ToggleLaser));
            menu.Items.Add(Item("Whiteboard", _c.ToggleWhiteboard, _c.WhiteboardOn, HotKeyAction.ToggleWhiteboard));
            menu.Items.Add(Item("Auto-Fade Ink", _c.ToggleAutoFade, _c.AutoFade, HotKeyAction.ToggleAutoFade));
            menu.Items.Add(Item("Zoom Region", _c.ToggleZoom, _c.ZoomOn || _c.Selecting, HotKeyAction.ToggleZoom));
            menu.Items.Add(new WF.ToolStripSeparator());

            var tools = new WF.ToolStripMenuItem("Tool") { ShortcutKeyDisplayString = Shortcut(HotKeyAction.CycleTool) };
            foreach (DrawingTool tool in Enum.GetValues(typeof(DrawingTool)))
            {
                var t = tool;
                tools.DropDownItems.Add(Item(t.ToString(), () => _c.SetTool(t), _c.Tool == t));
            }
            menu.Items.Add(tools);

            var ink = new WF.ToolStripMenuItem("Ink Color");
            foreach (var (name, color) in Palette.PenColors)
            {
                var c = color;
                ink.DropDownItems.Add(Item(name, () => _c.SetInkColor(c),
                    string.Equals(_c.Settings.AnnotationColor, Palette.ToHex(c), StringComparison.OrdinalIgnoreCase)));
            }
            menu.Items.Add(ink);

            var board = new WF.ToolStripMenuItem("Board Color");
            foreach (var (name, color) in Palette.Boards)
            {
                var c = color;
                board.DropDownItems.Add(Item(name, () => _c.SetWhiteboardColor(c),
                    string.Equals(_c.Settings.WhiteboardColor, Palette.ToHex(c), StringComparison.OrdinalIgnoreCase)));
            }
            menu.Items.Add(board);
            menu.Items.Add(new WF.ToolStripSeparator());
            menu.Items.Add(Item("Undo", _c.Undo, false, HotKeyAction.Undo));
            menu.Items.Add(Item("Clear", _c.Clear, false, HotKeyAction.Clear));
            menu.Items.Add(new WF.ToolStripSeparator());
            menu.Items.Add(Item("Settings…", ShowSettings));
            menu.Items.Add(Item("Keep settings beside the app (USB drive)", TogglePortable, _c.Store.IsPortable));
            menu.Items.Add(Item("Quit Limelight", _quit));
        }

        private void ShowSettings()
        {
            if (_settings == null)
            {
                _settings = new PreferencesWindow(_c);
                _settings.Closed += (_, _) => _settings = null;
                _settings.Show();
            }
            _settings.Activate();
        }

        private void TogglePortable()
        {
            bool want = !_c.Store.IsPortable;
            if (!_c.Store.SetPortable(want)) Balloon("Can't write settings beside the app here.");
        }

        /// <summary>A yellow ring on a dark disc, drawn at run time so no icon file is needed.</summary>
        private static SD.Icon MakeIcon()
        {
            using var bmp = new SD.Bitmap(32, 32);
            using (var g = SD.Graphics.FromImage(bmp))
            {
                g.SmoothingMode = SD.Drawing2D.SmoothingMode.AntiAlias;
                g.Clear(SD.Color.Transparent);
                using var back = new SD.SolidBrush(SD.Color.FromArgb(255, 30, 30, 32));
                g.FillEllipse(back, 1, 1, 30, 30);
                using var pen = new SD.Pen(SD.Color.FromArgb(255, 255, 204, 0), 4f);
                g.DrawEllipse(pen, 8, 8, 16, 16);
            }
            IntPtr handle = bmp.GetHicon();
            try { return (SD.Icon)SD.Icon.FromHandle(handle).Clone(); }
            finally { Native.DestroyIcon(handle); }
        }

        public void Dispose()
        {
            _settings?.Close();
            _icon.Visible = false;
            _icon.Dispose();
        }
    }
}
