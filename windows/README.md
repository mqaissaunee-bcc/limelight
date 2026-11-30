# Limelight for Windows

A Windows version of Limelight, written in C# (WPF). It is a separate code base from
the Mac app in `Limelight/`, built to behave the same way.

**Status:** first version. Pointer tools, drawing tools and shortcuts work in the
automated test on a Windows machine. Not yet in this version: the toolbar, the text
tool, the math tool, a preferences window, board images, and more than one screen.

## Use it

Run `Limelight.exe`. It has no window of its own: look for the yellow-ring icon near
the clock and click it for the menu.

| Shortcut | Does |
|---|---|
| Ctrl+Alt+R | Cursor ring |
| Ctrl+Alt+S | Spotlight |
| Ctrl+Alt+L | Laser |
| Ctrl+Alt+A | Annotation (draw over the screen) |
| Ctrl+Alt+W | Whiteboard |
| Ctrl+Alt+T | Next tool: pen, highlighter, line, arrow, rectangle, ellipse |
| Ctrl+Alt+F | Auto-fade ink |
| Ctrl+Alt+Z | Undo |
| Ctrl+Alt+C | Clear |
| Esc | Leave the whiteboard or annotation |

These are the Mac shortcuts with Ctrl+Alt in place of Control+Option.

## Classroom PCs that reset (Deep Freeze)

Keep `Limelight.exe` on a USB drive and run it from there. In the tray menu, tick
**Keep settings beside the app** so your settings live on the drive too.

## Build

Every push that touches `windows/` builds one portable `Limelight.exe` and runs
`Limelight.exe --selftest` on a Windows machine (Actions > Build Limelight for
Windows > Artifacts, including screenshots). Pushing a tag such as `win-v0.1.0`
attaches the `.exe` to a release.
