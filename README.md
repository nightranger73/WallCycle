# WallCycle — Cross-Platform Desktop Wallpaper Manager + OpenGL 3.3 Shader Engine (Lazarus / FPC)


https://github.com/user-attachments/assets/75315b4a-9389-4e44-b50f-3c20facc01c6


Native desktop application written in **Object Pascal (Free Pascal 3.2+ / Lazarus 3.x)** to run an automatic wallpaper slideshow from local folders and built-in online providers (**WallHaven.cc**, **Bing Wallpaper of the Day**, **Bimg.cc Bing Archive**, **NASA APOD Archive**, **National Geographic Photo of the Day**, and **10wallpaper.com**), featuring a **60 FPS OpenGL 3.3 Core GLSL Shader Transition Engine**, a **real-time Date & Time overlay**, **multi-monitor support**, **Smart Pause**, **Favorites & Blacklist**, and a **perceived-luminance filter (ITU-R BT.709)** to protect desktop icon readability.


This project is partially coded using Goggle Studio AI Gemini (Shaders and OpenGL code)

[![Featured on LinuxLinks](https://www.linuxlinks.com/badges/linuxlinks-badge-white.png)](https://www.linuxlinks.com/)

## Key Features

1. **OpenGL 3.3 Core GPU Shader Engine + Classic OS Backend Fallback**:
   - Dedicated background OpenGL 3.3 render thread (`uLiveWallpaper.pas`, `uShaderEngine.pas`) driving a **Wayland `zwlr_layer_shell_v1` BACKGROUND layer** (`uWaylandLayer.pas`, EGL + non-variadic `wl_proxy_marshal_array*`, compatible with **GTK2 / Qt5 / Qt6** main-thread LCL UI), **Windows `WorkerW`** (`uWinWallpaper.pas`), and **macOS Cocoa `kCGDesktopWindowLevel`** (`uMacWallpaper.pas`, OpenGL 3.2/4.1 Core Profile).
   - All **20 GLSL `#version 330 core` shaders** are embedded directly inside `uShaderEngine.pas` (with optional external `shaders/` folder overrides): **Crossfade**, **Wipe**, **Slide Left**, **Slide Right**, **Expand from Center**, **Film Burn**, **Natural Wave**, **Rain Melt**, **Ink Dissolve**, **Prism Wipe**, **Earthquake Collapse**, **Puzzle Build**, **Kaleido Prism**, **Bioluminescent Spores**, **Shattered Glass**, **Spatial Vortex**, **Dune Drift**, **Atelier Louvers**, **Flip Tiles 16x10**, and **Mosaic Overlay** (customizable via a per-effect checklist supporting immediate switch, fixed single effect, sequential cycle, **Randomize**, and one-click foreground **Effect Preview**).
   - Automatic transparent fallback to classic OS backends (`gsettings`, `qdbus`, `xfconf-query`, `awww`, `swww`, `hyprpaper`, `swaymsg`, `feh`, `nitrogen`, `SystemParametersInfoW`, macOS `NSWorkspace` / `osascript`) whenever `zwlr_layer_shell_v1` or OpenGL 3.3 is unavailable (e.g., GNOME Wayland without the companion extension, or X11) or unchecked in **System & Logs**.
2. **Multi-Folder Slideshow, Visual Gallery & History, Extensible Online Providers & Multi-Monitor Support**:
   - Mix multiple local PC folders with modular online feeds: **WallHaven.cc**, **Bing Wallpaper of the Day** (4K UHD / 1080p, multi-region), **Bimg.cc** (Bing archive by latest/random/year with automatic mirror fallback), **NASA APOD** (official `science.nasa.gov` archive, auto-skipping videos and preferring HD originals), **National Geographic Photo of the Day**, and **10wallpaper.com** (by category, Latest or Random pages, with 5K/4K/QHD/1080p automatic resolution fallback); navigate exact **Previous Wallpaper** history or browse the built-in **Gallery & History** thumbnail tab with resolution, BT.709 luminance, source metadata, and quick actions (**Apply Now**, **Favorites**, **Blacklist**, **Open Web Page / Folder**).
   - **Primary (Mirror)**, **Per-Monitor (Distinct)**, and **Span All Displays** modes with aspect-ratio cover fit, real-time **Date & Time overlay**, and optional **Wallpaper Info & Tags overlay** (multi-column WallHaven tags or wrapped titles & descriptions for online sources, with independent corner, max width, and horizontal/vertical screen margins, locally cached and instantly toggleable from the system tray menu).
3. **Smart Pause, Favorites, Blacklist & Luminance Filter (ITU-R BT.709)**:
   - Automatic Smart Pause on fullscreen games/apps or battery power; permanent `wh:<id>` & path blacklist; one-click Favorites copy; pixel-level + left 24% icon-zone darkness filter.
4. **Tray Icon, Single Instance & CLI Flags (`TUniqueInstance`)**:
   - CLI control via `--next`, `--previous`, `--pause`, `--resume`, `--toggle-pause`, `--favorite`, `--blacklist`, `--apply`, `--fetch`, `--info`, `--toggle-tags`, `--tags-on`, `--tags-off`, `--show`, `--minimized`, `--quit`.
5. **Native Windows Screensaver (`WallCycle.scr`)**:
   - Full support for Windows screensaver switches (`/s` fullscreen, `/p <HWND>` mini-monitor preview, `/c` dedicated settings dialog) reusing your configured sources, all 15 OpenGL 3.3 shaders, real-time clock/date overlay, luminance filter, and blacklist without touching your desktop wallpaper settings.


https://github.com/user-attachments/assets/9e37effa-c845-46a4-9ab8-65b7ffe840bf


Other transition not covered on desktop recording

## Windows Screensaver (`WallCycle.scr`)

The Windows Inno Setup installer deploys `WallCycle.scr` alongside `WallCycle.exe` and offers an optional task to register WallCycle as your active Windows screensaver.

- **Manual installation**: Copy or rename `WallCycle.exe` to `WallCycle.scr`, then right-click `WallCycle.scr` and choose **Install** (or copy it into `C:\Windows\System32`).
- **Dedicated Screensaver Timer (`/c`)**: Clicking **Settings** in Windows Screen Saver Settings opens a compact dialog that configures **only** the screensaver image-change interval in seconds (`screensaverIntervalSeconds`), leaving all desktop wallpaper settings intact.
- **Quick test from terminal**: Run `WallCycle.exe /s` (or `WallCycle.exe --screensaver`) to preview fullscreen mode, or `WallCycle.exe /c` to open the screensaver timer dialog.

## Linux Screensaver (Native Backends + GNOME / KDE Plasma Idle Mode)

WallCycle supports both **native Linux screensaver hosts** and **idle-triggered fullscreen overlay mode** on desktops that do not allow third-party screensavers (GNOME, KDE Plasma):

- **Native Screensaver Backends (`xscreensaver`, `xfce4-screensaver`, `mate-screensaver`, `cinnamon-screensaver`)**:
  - Packages install `/usr/share/applications/screensavers/wallcycle-screensaver.desktop` and `/usr/share/xscreensaver/config/wallcycle.xml`.
  - Supports standard XScreensaver switches (`-root`, `-window-id <XID>`, and `XSCREENSAVER_WINDOW`) with OpenGL 3.3 GLSL shader rendering (plus automatic X11 software fallback).
  - You can also register WallCycle for the current user (including AppImage builds) via **System & Logs -> Screensaver... -> Register Native Backend**.
- **GNOME & KDE Plasma (Idle Overlay Mode — Never Interferes with OS Lock Screen)**:
  - Open **System & Logs -> Screensaver...** (or run `wallcycle --screensaver-config`), set your slide interval and idle timeout, and check **Enable Idle Watcher on login**.
  - WallCycle reads user inactivity natively via `org.gnome.Mutter.IdleMonitor` (GNOME Wayland/X11), `org.freedesktop.ScreenSaver.GetSessionIdleTime` (KDE Plasma / FreeDesktop), or `libXss` / `xprintidle` (X11), and launches a borderless fullscreen overlay across all monitors.
  - Before starting and while running, WallCycle monitors `org.freedesktop.ScreenSaver.GetActive` / `org.gnome.ScreenSaver.GetActive` and `loginctl LockedHint` so it **never blocks or conflicts with the system lock screen**, exiting immediately on mouse/keyboard activity or screen lock.
  - A standalone helper script (`wallcycle-screensaver-idle [SECONDS]`) and CLI flags (`wallcycle --screensaver`, `wallcycle --screensaver-idle [SECONDS]`, `wallcycle --screensaver-config`) are also included for `swayidle`, `hypridle`, or custom systemd user units.

## macOS Support (`WallCycle.app` / `.dmg`)

WallCycle runs natively on macOS using the **Cocoa** widgetset with a **60 FPS OpenGL 3.2/4.1 Core Profile** desktop layer (`uMacWallpaper.pas` at `kCGDesktopWindowLevel` across all Spaces) and automatic fallback to `NSWorkspace.setDesktopImageURL` (per-monitor) / `osascript`.

- **Installation**: Open the `.dmg` image from GitHub Releases and drag `WallCycle.app` into **Applications**.
- **First launch (ad-hoc signed bundle)**: Since releases are ad-hoc signed rather than notarized with an Apple Developer ID, on first launch right-click `WallCycle.app` -> **Open** (or clear quarantine via `xattr -cr /Applications/WallCycle.app`).
- **Autostart & Smart Pause**: Enabling autostart creates a user LaunchAgent at `~/Library/LaunchAgents/com.nightranger73.wallcycle.plist` launched with `--minimized`. Battery detection uses `pmset -g batt` and fullscreen detection checks Cocoa presentation options.

## Tested Environments (Full Transitions)

- **Linux**: **Umbriel**, **Niri**, **KDE Plasma**, **Budgie**, **COSMIC**
- **Windows**: **Windows 10 / 11**
- **macOS**: **macOS (Cocoa)** — OpenGL 3.2/4.1 Core desktop layer + `NSWorkspace` per-monitor fallback
- **GNOME / Ubuntu (Mutter Wayland)**:
  - **Without extension**: native single-shot GNOME `gsettings` crossfade fallback (Mutter does not implement `zwlr_layer_shell_v1`).
  - **With bundled GNOME Shell Extension** (`gnome-extension/wallcycle@nightranger73.github.io`): **full 60 FPS OpenGL 3.3 GLSL shader transitions** via Mutter `xdg_toplevel` layered directly above `Main.layoutManager._backgroundGroup` inside `global.window_group`.

## Full OpenGL Shaders on GNOME / Ubuntu (Mutter Wayland)

GNOME Mutter intentionally omits the `zwlr_layer_shell_v1` Wayland protocol. To unlock all **20 OpenGL 3.3 GLSL shaders** on GNOME 45–51, enable the bundled companion GNOME Shell extension:

- **Installed via `.deb`, `.rpm`, or Arch (`PKGBUILD`)**: the extension files are installed automatically to `/usr/share/gnome-shell/extensions/wallcycle@nightranger73.github.io/`.
  1. **Log out and log back in** (required on Wayland so GNOME Shell scans newly installed extensions).
  2. **Enable the extension** and restart WallCycle with **OpenGL 3.3 Live Engine** checked:
     ```bash
     gnome-extensions enable wallcycle@nightranger73.github.io
     ```
- **AppImage**: on first launch under GNOME / Mutter, WallCycle automatically copies the bundled extension to `~/.local/share/gnome-shell/extensions/wallcycle@nightranger73.github.io/` (no `sudo` required) and displays a dialog reminding you to **log out and log back in**, then run:
  ```bash
  gnome-extensions enable wallcycle@nightranger73.github.io
  ```
- **Manual build from source**:
  1. **Copy the extension folder**:
     ```bash
     mkdir -p ~/.local/share/gnome-shell/extensions
     cp -r gnome-extension/wallcycle@nightranger73.github.io ~/.local/share/gnome-shell/extensions/
     ```
  2. **Log out and log back in**, then enable it:
     ```bash
     gnome-extensions enable wallcycle@nightranger73.github.io
     ```

WallCycle automatically checks `gnome-extensions` at startup:
- If `wallcycle@nightranger73.github.io` is enabled, it attaches its OpenGL 3.3 surface behind desktop icons and hides it from the GNOME Overview.
- If `wallcycle@nightranger73.github.io` is installed but disabled—or if third-party video-only wallpaper extensions such as **Hanabi** (`hanabi-extension@jeffshee.github.io`) or **Hidamari** (`hidamari@jeffshee.github.io`) are detected—WallCycle logs the detected status in **System & Logs** and falls back cleanly to GNOME's native crossfade until the WallCycle extension is enabled.

## Building

### Lazarus Prerequisites
- Install **UniqueInstance** (`uniqueinstance_package`) via *Package -> Online Package Manager (OPM)* in Lazarus.

### From Lazarus IDE or Terminal (`lazbuild`)
```bash
# Linux (GTK2 / Qt5 / Qt6)
lazbuild --build-mode=Release WallCycle.lpi

# Windows
lazbuild --build-mode=Release WallCycle.lpi

# macOS (Cocoa)
lazbuild --widgetset=cocoa --build-mode=Release WallCycle.lpi
```

### Arch Linux & Derivatives (AUR)
On **Arch Linux** and derivatives (Manjaro, EndeavourOS, CachyOS, Garuda, etc.), in addition to building manually with the included `PKGBUILD` (`makepkg -si`), you can use any AUR package manager such as **`yay`** or **`paru`** to build and install **`wallcycle-git`**:
```bash
# Using yay
yay -S wallcycle-git

# Using paru
paru -S wallcycle-git

# Or manually from the repository PKGBUILD
makepkg -si
```

### Runtime Dependencies (Linux, Windows & macOS)
- **OpenGL Live Engine on Wayland**: `libwayland-client0`, `libwayland-egl1`, `libegl1` (dynamically loaded via `dynlibs` only when `WAYLAND_DISPLAY` is active).
- **macOS**: Uses built-in `Cocoa`, `CoreGraphics`, and `OpenGL.framework` (no extra libraries required).
- **HTTPS for WallHaven**: `curl` (built into macOS and Windows 10/11).
- **Fallback compositor backend (Linux)**: `gsettings`, `qdbus6`/`qdbus`, `xfconf-query`, `awww`, `hyprpaper`, `swaymsg`, `feh`.

## Building & Running on ARM / Raspberry Pi

WallCycle compiles cleanly on ARM Linux without x86-specific flags (`WallCycle.lpi` targets `lib/$(TargetCPU)-$(TargetOS)` and `uWaylandLayer.pas` uses non-variadic `wl_proxy_marshal_array*` calls that are ABI-safe on `aarch64`).

### Architecture & Packaging Notes
- **64-bit ARM (`aarch64` — Raspberry Pi 3 / 4 / 5 with 64-bit OS)**: Supported directly. On **Arch Linux ARM / Manjaro ARM**, the `PKGBUILD` already declares `arch=('x86_64' 'aarch64')` and builds with `fpc`, `lazarus-qt6`, and `qt6pas` via `makepkg -si`.
- **32-bit ARM (`armv7h`)**: Add `'armv7h'` to `arch=()` in `PKGBUILD`, or compile directly with `lazbuild`.
- **Raspberry Pi OS 64-bit (Debian-based)**: Install `fpc lazarus lcl-qt5 libqt5pas-dev git` (or `lcl-gtk2`), build `uniqueinstance_package.lpk`, then run `lazbuild --widgetset=qt5 --build-mode=Release -B WallCycle.lpi`.
- **Low-RAM boards (1–2 GB)**: Keep swap enabled during compilation, as FPC Release smart-linking (`-O3` / `-XX`) can briefly spike memory usage.

### GPU & OpenGL 3.3 Behavior on Raspberry Pi
- **Raspberry Pi 4 / 5 (Mesa `v3d`)**: VideoCore VI/VII exposes up to **OpenGL 3.1** natively (not OpenGL 3.3 Core). By default, WallCycle detects this cleanly at startup and falls back automatically to the classic desktop backend (`awww`, `swww`, `gsettings`, `feh`, etc.).
- **Testing GLSL Shaders on Pi 4 / 5 (Wayland `labwc`, `wayfire`, `sway`)**: Compositors that expose `zwlr_layer_shell_v1` (including Raspberry Pi OS's default `labwc`) can run the OpenGL shader engine via Mesa's version override:
```bash
MESA_GL_VERSION_OVERRIDE=3.3 wallcycle
```
- **Raspberry Pi 3 and older (Mesa `vc4`)**: Limited to OpenGL 2.1; use a classic OS wallpaper backend (you can uncheck **OpenGL 3.3 Live Engine** in **System & Logs** to skip OpenGL probing at startup).

--------------------------------------------------------------------
<a href="https://buymeacoffee.com/nightranger73" target="_blank">
  <img src="https://storage.ghost.io/c/82/26/8226fcac-0ba5-48ac-bc0b-f7d857cc1992/content/images/2024/04/IMG_1172.png" alt="Buy Me A Coffee" height="80">
</a>
