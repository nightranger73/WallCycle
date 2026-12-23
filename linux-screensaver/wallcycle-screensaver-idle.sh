#!/usr/bin/env bash
# WallCycle Linux Screensaver Idle Helper
# Launches WallCycle in a topmost fullscreen window over the desktop when the
# user has been idle for N seconds, WITHOUT interfering with GNOME or KDE Plasma
# lock screens.
#
# Usage:
#   wallcycle-screensaver-idle [IDLE_SECONDS]
#   WALLCYCLE_IDLE_SECONDS=300 wallcycle-screensaver-idle
#   WALLCYCLE_BIN=/path/to/WallCycle.AppImage wallcycle-screensaver-idle 180

set -u

WALLCYCLE_BIN="${WALLCYCLE_BIN:-}"
if [ -z "$WALLCYCLE_BIN" ]; then
  if command -v wallcycle >/dev/null 2>&1; then
    WALLCYCLE_BIN="$(command -v wallcycle)"
  elif [ -x "/usr/bin/wallcycle" ]; then
    WALLCYCLE_BIN="/usr/bin/wallcycle"
  elif [ -x "$(dirname "$0")/wallcycle" ]; then
    WALLCYCLE_BIN="$(dirname "$0")/wallcycle"
  else
    echo "wallcycle binary not found. Set WALLCYCLE_BIN=/path/to/wallcycle." >&2
    exit 1
  fi
fi

# Read default timeout from ~/.config/wallcycle/wallcycle.json if not passed
read_config_idle_seconds() {
  local cfg="${XDG_CONFIG_HOME:-$HOME/.config}/wallcycle/wallcycle.json"
  if [ -f "$cfg" ]; then
    local mins
    mins="$(grep -oE '"screensaverIdleMinutes"[[:space:]]*:[[:space:]]*[0-9]+' "$cfg" 2>/dev/null | head -n1 | grep -oE '[0-9]+')"
    if [ -n "$mins" ] && [ "$mins" -ge 1 ] 2>/dev/null; then
      echo "$((mins * 60))"
      return 0
    fi
  fi
  echo 300
}

IDLE_SECONDS="${1:-${WALLCYCLE_IDLE_SECONDS:-}}"
if [ -z "$IDLE_SECONDS" ]; then
  IDLE_SECONDS="$(read_config_idle_seconds)"
fi
if ! [ "$IDLE_SECONDS" -ge 10 ] 2>/dev/null; then
  IDLE_SECONDS=300
fi
THRESHOLD_MS="$((IDLE_SECONDS * 1000))"

# Single-instance guard via flock in a user-owned runtime/config directory
LOCK_DIR=""
if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -d "$XDG_RUNTIME_DIR" ] && [ -O "$XDG_RUNTIME_DIR" ] && [ ! -L "$XDG_RUNTIME_DIR" ]; then
  LOCK_DIR="$XDG_RUNTIME_DIR"
else
  CFG_LOCK_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/wallcycle"
  if mkdir -p -m 700 "$CFG_LOCK_DIR" 2>/dev/null && [ -d "$CFG_LOCK_DIR" ] && [ -O "$CFG_LOCK_DIR" ] && [ ! -L "$CFG_LOCK_DIR" ]; then
    LOCK_DIR="$CFG_LOCK_DIR"
  fi
fi
LOCK_FILE="${LOCK_DIR:+$LOCK_DIR/wallcycle-screensaver-idle-$(id -u).lock}"
if [ -n "$LOCK_FILE" ] && command -v flock >/dev/null 2>&1; then
  if [ -L "$LOCK_FILE" ]; then
    echo "Refusing to open symlink lockfile: $LOCK_FILE" >&2
    exit 1
  fi
  umask 077
  exec 9>"$LOCK_FILE"
  if ! flock -n 9; then
    exit 0
  fi
fi

is_kde_plasma() {
  local de="${XDG_CURRENT_DESKTOP:-} ${DESKTOP_SESSION:-}"
  case "$de" in
    *KDE*|*kde*|*Plasma*|*plasma*) return 0 ;;
    *) return 1 ;;
  esac
}

is_screen_locked() {
  local out=""
  if command -v gdbus >/dev/null 2>&1; then
    out="$(gdbus call --session --dest org.freedesktop.ScreenSaver \
      --object-path /org/freedesktop/ScreenSaver \
      --method org.freedesktop.ScreenSaver.GetActive 2>/dev/null || true)"
    case "$out" in
      *true*|*True*) return 0 ;;
    esac

    out="$(gdbus call --session --dest org.gnome.ScreenSaver \
      --object-path /org/gnome/ScreenSaver \
      --method org.gnome.ScreenSaver.GetActive 2>/dev/null || true)"
    case "$out" in
      *true*|*True*) return 0 ;;
    esac
  fi

  if [ -n "${XDG_SESSION_ID:-}" ] && command -v loginctl >/dev/null 2>&1; then
    out="$(loginctl show-session "$XDG_SESSION_ID" -p LockedHint --value 2>/dev/null || true)"
    [ "$out" = "yes" ] && return 0
  fi

  return 1
}

get_idle_ms() {
  local out="" val=""

  # 1. GNOME / Mutter Wayland & X11 (returns milliseconds)
  if command -v gdbus >/dev/null 2>&1; then
    out="$(gdbus call --session --dest org.gnome.Mutter.IdleMonitor \
      --object-path /org/gnome/Mutter/IdleMonitor/Core \
      --method org.gnome.Mutter.IdleMonitor.GetIdletime 2>/dev/null || true)"
    val="$(printf '%s' "$out" | sed -E 's/\b(u?int(8|16|32|64))\b//g' | grep -oE '[0-9]+' | head -n1)"
    if [ -n "$val" ]; then
      printf '%s' "$val"
      return 0
    fi

    # 2. KDE Plasma / FreeDesktop ScreenSaver D-Bus
    out="$(gdbus call --session --dest org.freedesktop.ScreenSaver \
      --object-path /org/freedesktop/ScreenSaver \
      --method org.freedesktop.ScreenSaver.GetSessionIdleTime 2>/dev/null || true)"
    val="$(printf '%s' "$out" | sed -E 's/\b(u?int(8|16|32|64))\b//g' | grep -oE '[0-9]+' | head -n1)"
    if [ -n "$val" ]; then
      if is_kde_plasma; then
        printf '%s' "$val"
      else
        printf '%s' "$((val * 1000))"
      fi
      return 0
    fi
  fi

  # 3. qdbus6 / qdbus fallback (KDE Plasma)
  for qb in qdbus6 qdbus; do
    if command -v "$qb" >/dev/null 2>&1; then
      out="$("$qb" org.freedesktop.ScreenSaver /org/freedesktop/ScreenSaver \
        org.freedesktop.ScreenSaver.GetSessionIdleTime 2>/dev/null || true)"
      val="$(printf '%s' "$out" | grep -oE '[0-9]+' | head -n1)"
      if [ -n "$val" ]; then
        if is_kde_plasma; then
          printf '%s' "$val"
        else
          printf '%s' "$((val * 1000))"
        fi
        return 0
      fi
    fi
  done

  # 4. X11 fallback (xprintidle returns milliseconds)
  if command -v xprintidle >/dev/null 2>&1; then
    val="$(xprintidle 2>/dev/null | grep -oE '[0-9]+' | head -n1)"
    if [ -n "$val" ]; then
      printf '%s' "$val"
      return 0
    fi
  fi

  return 1
}

TRIGGERED=0
trap 'exit 0' INT TERM HUP

while true; do
  if is_screen_locked; then
    TRIGGERED=1
    sleep 2
    continue
  fi

  IDLE_MS="$(get_idle_ms || true)"
  if [ -n "$IDLE_MS" ]; then
    if [ "$IDLE_MS" -lt 2000 ] 2>/dev/null; then
      TRIGGERED=0
    elif [ "$TRIGGERED" -eq 0 ] && [ "$IDLE_MS" -ge "$THRESHOLD_MS" ] 2>/dev/null; then
      TRIGGERED=1
      "$WALLCYCLE_BIN" --screensaver 9>&-
    fi
  fi

  sleep 1
done
