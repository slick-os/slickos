export PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
export XDG_DATA_DIRS="$HOME/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share"
export XDG_CURRENT_DESKTOP=wayfire
export WLR_NO_HARDWARE_CURSORS=1
export GTK_A11Y=none

if [ -z "${XDG_RUNTIME_DIR:-}" ]; then
    export XDG_RUNTIME_DIR="/run/user/$(id -u)"
fi

if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -S "$XDG_RUNTIME_DIR/bus" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
fi

if [ "$(tty 2>/dev/null)" = "/dev/tty1" ] && [ -z "${WAYLAND_DISPLAY:-}" ] && [ -x /usr/bin/wayfire ] && [ ! -e /tmp/.wayfire-started ]; then
    touch /tmp/.wayfire-started
    if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
        wayfire >/tmp/wayfire.log 2>&1 || true
    elif [ -x /usr/bin/dbus-run-session ]; then
        dbus-run-session -- wayfire >/tmp/wayfire.log 2>&1 || true
    else
        wayfire >/tmp/wayfire.log 2>&1 || true
    fi
fi
