# WallCycle Screensaver Guide (Windows & Linux)

WallCycle can run as a full-featured **screensaver** on both **Windows** and **Linux**, automatically reusing your configured wallpaper sources (local folders, Favorites, WallHaven, Bing, Bimg, NASA APOD, National Geographic, 10wallpaper), transitions, real-time Date & Time / Tags overlays, ITU-R BT.709 luminance filter, and permanent blacklist — **without modifying your desktop wallpaper settings**.

Its slide interval (`screensaverIntervalSeconds`) and Linux idle timeout (`screensaverIdleMinutes`) are stored independently in `wallcycle.json`.

---

## Quick Access from the GUI

On both **Windows** and **Linux**, open WallCycle and go to:

> **System & Logs** -> **Screensaver Setup...**

You can also open the same configuration dialog directly from a terminal:
- **Linux**: `wallcycle --screensaver-config` (or `wallcycle -c`)
- **Windows**: `WallCycle.exe /c`

---

## Overview by OS, Desktop Environment, WM & Compositor

| Environment | Screensaver Mode | Rendering Engine | System Lock Screen Safety | Recommended Setup |
| :--- | :--- | :--- | :--- | :--- |
| **Windows 10 / 11** | Native `WallCycle.scr` | OpenGL 3.3 GLSL (20 shaders) + GDI fallback | Native Windows lock screen | **System & Logs -> Screensaver Setup... -> Activate as Windows Screensaver** |
| **XScreensaver** *(i3, Openbox, BSPWM, generic X11)* | Native X11 Host (`-root` / `-window-id`) | OpenGL 3.3 GLX (20 shaders) + X11 fallback | Managed natively by `xscreensaver` | **Register in Native Screensaver** or select *WallCycle* in `xscreensaver-settings` |
| **XFCE 4 / MATE / Cinnamon** | Native XDG Screensaver (`xfce4/mate/cinnamon-screensaver`) | OpenGL 3.3 GLX (embedded) / Multi-monitor overlay | Managed natively by DE screensaver | Installed automatically by `.deb`/`.rpm`/AUR, or **Register in Native Screensaver** |
| **GNOME** *(Wayland & X11 — Mutter)* | **Idle Overlay Mode** | Multi-monitor borderless fullscreen overlay | **Never interferes** — exits automatically when GNOME Lock Screen activates | **Enable Idle Watcher on login** in **Screensaver Setup...** |
| **KDE Plasma** *(Wayland & X11 — KWin)* | **Idle Overlay Mode** | Multi-monitor borderless fullscreen overlay | **Never interferes** — exits automatically when KScreenLocker activates | **Enable Idle Watcher on login** in **Screensaver Setup...** |
| **Hyprland** | Compositor idle trigger (`hypridle`) | Multi-monitor borderless fullscreen overlay | Triggers before `hyprlock` / DPMS off | Add a `listener` block in `~/.config/hypr/hypridle.conf` |
| **Sway / Niri / Labwc / Wayfire / River** | Compositor idle trigger (`swayidle`) | Multi-monitor borderless fullscreen overlay | Triggers before `swaylock` / DPMS off | Add a `timeout` rule to `swayidle` |
| **Minimal X11 WMs** *(i3, bspwm, dwm, AwesomeWM)* | Native `xscreensaver` **or** Built-in Idle Watcher | GLX / Multi-monitor overlay | Compatible with `xsecurelock` / `i3lock` | Use `xscreensaver` or `wallcycle --screensaver-idle` (`libXss` / `xprintidle`) |

---

## 1. Windows (Windows 10 & Windows 11)

WallCycle ships as a native Windows screensaver (`WallCycle.scr`) supporting standard Windows flags (`/s` fullscreen, `/p <HWND>` mini-preview inside Windows settings, `/c` dedicated interval dialog).

### Activation (Recommended — 1 Click)
1. Open WallCycle -> **System & Logs** -> **Screensaver Setup...**.
2. Set your preferred **Image change interval (seconds)**.
3. Click **Activate as Windows Screensaver** (deploys `WallCycle.scr` automatically without requiring administrator privileges and registers it in `HKCU\Control Panel\Desktop`).
4. Click **Open Windows Screen Saver Settings...** if you want to adjust Windows' wait time or *"On resume, display logon screen"*, or click **Test Now** for an immediate preview.

### Installer / Manual Setup
- The Inno Setup installer (`WallCycle-Setup-*.exe`) includes an optional task to register `WallCycle.scr` during installation.
- Manually: copy `WallCycle.exe` to `WallCycle.scr`, right-click it, and select **Install**.

---

## 2. Linux — Native Screensaver Backends (XScreensaver, XFCE, MATE, Cinnamon)

Where the desktop environment supports third-party screensavers natively, WallCycle integrates directly as a native screensaver module.

### XScreensaver (`xscreensaver`)
- **Packages (`.deb`, `.rpm`, Arch `PKGBUILD`)** automatically install `/usr/share/xscreensaver/config/wallcycle.xml`.
- **GUI Registration (including AppImage)**:
  1. Open **System & Logs** -> **Screensaver Setup...**.
  2. Click **Register in Native Screensaver** — WallCycle automatically appends `"WallCycle" wallcycle -root \n\` to your `~/.xscreensaver` `programs:` list.
  3. Click **Open System Screensaver Settings...** (opens `xscreensaver-settings`) and select **WallCycle**.
- **How it works**: XScreensaver passes `-window-id <XID>` (or `XSCREENSAVER_WINDOW`) for both the preview box and fullscreen execution. WallCycle dynamically loads `libX11.so.6` + `libGL.so.1` to render all **20 OpenGL 3.3 GLSL shaders** directly inside XScreensaver's window, with automatic X11 software fallback if OpenGL 3.3 Core is unavailable.

### XFCE 4, MATE & Cinnamon
- **Packages (`.deb`, `.rpm`, Arch `PKGBUILD`)** install `/usr/share/applications/screensavers/wallcycle-screensaver.desktop`.
- **AppImage / Manual builds**: click **Register in Native Screensaver** inside **Screensaver Setup...** to install `~/.local/share/applications/screensavers/wallcycle-screensaver.desktop` pointing to your exact executable/AppImage path.
- Click **Open System Screensaver Settings...** (launches `xfce4-screensaver-preferences`, `mate-screensaver-preferences`, or `cinnamon-settings screensaver`) and choose **WallCycle** as your active theme.

---

## 3. Linux — GNOME (Mutter) & KDE Plasma (KWin)

Modern **GNOME** (Wayland & X11) and **KDE Plasma** (Wayland & X11) intentionally removed support for third-party screensaver plugins for security and compositor architecture reasons.

To provide a seamless screensaver experience anyway, WallCycle includes **Idle Overlay Mode**:
- A lightweight background watcher reads your real user inactivity directly from the desktop compositor:
  - **GNOME (Wayland & X11)**: `org.gnome.Mutter.IdleMonitor.GetIdletime` via D-Bus (`gdbus`)
  - **KDE Plasma (Wayland & X11)**: `org.freedesktop.ScreenSaver.GetSessionIdleTime` via D-Bus (`gdbus` / `qdbus6` / `qdbus`)
- When inactivity reaches your configured threshold, WallCycle opens a borderless, topmost fullscreen window across all connected monitors with hidden cursor, smooth transitions, and your live clock/tags overlay.
- **Zero interference with the system lock screen**:
  - Before launching and every 1.5 seconds while running, WallCycle checks `org.freedesktop.ScreenSaver.GetActive`, `org.gnome.ScreenSaver.GetActive`, and `loginctl LockedHint`.
  - If the screen is already locked or becomes locked by GNOME/KScreenLocker, WallCycle exits cleanly immediately.
  - Any keypress, mouse click, or mouse movement (> 10 px after a 500 ms startup grace period) dismisses the screensaver instantly.
  - If **Smart Pause during fullscreen apps / games** is enabled in WallCycle, the screensaver will not interrupt fullscreen video playback or games.

### Activation on GNOME / KDE Plasma (Recommended — 1 Click)
1. Open WallCycle -> **System & Logs** -> **Screensaver Setup...**.
2. Set **Image change interval (seconds)** (e.g., `15`) and **Idle activation timeout (minutes)** (e.g., `5`).
3. Check **Enable Idle Watcher on login (GNOME / KDE Plasma / Wayland overlay mode)** and click **Save**.
   - This creates `~/.config/autostart/wallcycle-screensaver-idle.desktop` and starts `wallcycle --screensaver-idle` immediately in the background.

> **Tip — Coordinate with your OS lock/blank timeout:**
> Set WallCycle's **Idle activation timeout** slightly *shorter* than your system's screen-blank / auto-lock timeout so the screensaver has time to run before the display turns off or locks.
> Example: **WallCycle Idle = 3–5 min**, **GNOME/Plasma Screen Blank & Lock = 10–15 min**.

### Alternative: Standalone Script or `systemd --user` Service
Packages also install `/usr/bin/wallcycle-screensaver-idle` (standalone Bash script reading the same D-Bus/X11 idle timers):

```bash
# Run manually with a 5-minute (300s) timeout
wallcycle-screensaver-idle 300

# Or with an AppImage
WALLCYCLE_BIN="$HOME/Applications/WallCycle.AppImage" wallcycle-screensaver-idle 300
```

Example `~/.config/systemd/user/wallcycle-screensaver.service`:

```ini
[Unit]
Description=WallCycle Linux Screensaver Idle Watcher
PartOf=graphical-session.target
After=graphical-session.target

[Service]
ExecStart=/usr/bin/wallcycle --screensaver-idle
Restart=on-failure
RestartSec=3

[Install]
WantedBy=graphical-session.target
```

Enable with:
```bash
systemctl --user daemon-reload
systemctl --user enable --now wallcycle-screensaver.service
```

---

## 4. Linux — Wayland Tiling & wlroots Compositors (Hyprland, Sway, Niri, Labwc, Wayfire)

Wayland compositors based on `wlroots` or Smithay implement the `ext-idle-notify-v1` protocol, which is handled cleanly by `hypridle` or `swayidle`. Using the compositor's native idle daemon is the cleanest and lowest-overhead method on these setups.

### Hyprland (`hypridle`)
Add a listener to `~/.config/hypr/hypridle.conf` **before** your `hyprlock` / `dpms off` listeners:

```ini
# Start WallCycle screensaver after 3 minutes of inactivity
listener {
    timeout = 180
    on-timeout = wallcycle --screensaver
    on-resume = pkill -f "wallcycle --screensaver" || true
}

# Lock screen after 10 minutes (WallCycle exits cleanly before/on lock)
listener {
    timeout = 600
    on-timeout = pkill -f "wallcycle --screensaver"; hyprlock
}
```

### Sway / Niri / Labwc / Wayfire / River (`swayidle`)
Start `swayidle` in your compositor config (e.g. `~/.config/sway/config` or `~/.config/niri/config.kdl`):

```bash
swayidle -w \
  timeout 180 'wallcycle --screensaver' \
  resume 'pkill -f "wallcycle --screensaver" || true' \
  timeout 600 'pkill -f "wallcycle --screensaver"; swaylock -f' \
  before-sleep 'pkill -f "wallcycle --screensaver"; swaylock -f'
```

---

## 5. Linux — Minimal X11 Window Managers (i3, bspwm, Openbox, dwm, AwesomeWM)

You have two equally clean options on X11 window managers:

1. **Native XScreensaver (Full OpenGL 3.3 GLX Shaders)**:
   - Install `xscreensaver`, run `xscreensaver --no-splash &` in your WM startup file, then use **System & Logs -> Screensaver Setup... -> Register in Native Screensaver**.
2. **WallCycle Built-in Idle Watcher (Zero extra daemons)**:
   - Enable **Idle Watcher on login** in **Screensaver Setup...** (or add `wallcycle --screensaver-idle &` to your WM autostart).
   - On X11, WallCycle queries inactivity directly via dynamically loaded `libXss.so.1` (`XScreenSaverQueryInfo`) with automatic fallback to `xprintidle`.

---

## 6. AppImage Notes

- WallCycle automatically detects the `APPIMAGE` environment variable when creating `~/.config/autostart/wallcycle-screensaver-idle.desktop`, `~/.local/share/applications/screensavers/wallcycle-screensaver.desktop`, or `~/.xscreensaver` entries, so shortcuts always point to your actual `.AppImage` file (never the temporary `/tmp/.mount_*` directory).
- Keep your `.AppImage` in a permanent path (e.g. `~/Applications/WallCycle.AppImage`) before clicking **Enable Idle Watcher on login** or **Register in Native Screensaver**.

---

## 7. CLI Reference

| Command | Platform | Behavior |
| :--- | :--- | :--- |
| `wallcycle --screensaver` / `-s` / `-root` | Linux / Windows | Launch fullscreen screensaver immediately (independent of the running tray instance) |
| `wallcycle -window-id <XID>` | Linux (X11) | Render screensaver embedded inside an X11 host window (OpenGL 3.3 GLX + X11 fallback) |
| `wallcycle --screensaver-config` / `-c` | Linux / Windows | Open the dedicated Screensaver settings dialog |
| `wallcycle --screensaver-idle [SECONDS]` | Linux | Run the built-in background idle watcher (uses `screensaverIdleMinutes` if `SECONDS` is omitted) |
| `wallcycle-screensaver-idle [SECONDS]` | Linux | Standalone Bash idle watcher script (supports `WALLCYCLE_BIN` and `WALLCYCLE_IDLE_SECONDS`) |
| `WallCycle.scr /p <HWND>` | Windows | Render mini-preview inside Windows Screen Saver Settings dialog |

---

## Troubleshooting

- **Idle Watcher does not trigger on GNOME / KDE Plasma**:
  - Verify `gdbus` is installed (`glib2` / `libglib2.0-bin`). On GNOME Wayland you can test with:
    `gdbus call --session --dest org.gnome.Mutter.IdleMonitor --object-path /org/gnome/Mutter/IdleMonitor/Core --method org.gnome.Mutter.IdleMonitor.GetIdletime`
  - On KDE Plasma you can test with:
    `gdbus call --session --dest org.freedesktop.ScreenSaver --object-path /org/freedesktop/ScreenSaver --method org.freedesktop.ScreenSaver.GetSessionIdleTime`
  - Check whether **Smart Pause during fullscreen apps / games** is pausing activation while a fullscreen window is open.
- **Idle Watcher does not trigger on X11**:
  - Install `libxss1` (Debian/Ubuntu) / `libXScrnSaver` (Fedora/Arch) or `xprintidle`.
- **WallCycle does not appear in `xscreensaver-settings`**:
  - Ensure `~/.xscreensaver` exists (open `xscreensaver-settings` once to generate it), then click **Register in Native Screensaver** again.
