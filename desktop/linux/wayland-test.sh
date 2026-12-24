#!/bin/sh
# Runs the input-method-v2 front end in a private headless sway session with
# synthetic pointer input and a stub recognizer. Needs sway, swaymsg, GTK 3,
# gtk-layer-shell and PyGObject (provided by `nix flake check` or the
# flake's dev shell). It does not touch the user's session.
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
RUNTIME=$(mktemp -d)
trap 'kill "$sway_pid" 2>/dev/null || true; rm -rf "$RUNTIME"' EXIT
chmod 700 "$RUNTIME"
export XDG_RUNTIME_DIR="$RUNTIME" WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
# Panel settings are written here, never to the user's configuration.
export XDG_CONFIG_HOME="$RUNTIME/config-home"
unset WAYLAND_DISPLAY DISPLAY SWAYSOCK
cat > "$RUNTIME/config" <<'CONFIG'
output * resolution 1280x800
default_border none
CONFIG
sway --config "$RUNTIME/config" >"$RUNTIME/sway.log" 2>&1 &
sway_pid=$!
for _ in $(seq 100); do
  socket=$(ls "$RUNTIME" | grep -E '^wayland-[0-9]+$' | head -n1 || true)
  swaysock=$(ls "$RUNTIME" | grep -E '^sway-ipc' | head -n1 || true)
  [ -n "$socket" ] && [ -n "$swaysock" ] && break
  sleep 0.1
done
[ -n "$socket" ] || { cat "$RUNTIME/sway.log"; echo "sway did not start" >&2; exit 1; }
export WAYLAND_DISPLAY="$socket" SWAYSOCK="$RUNTIME/$swaysock" GDK_BACKEND=wayland
status=0
"${PYTHON:-python3}" "$HERE/tests/wayland_driver.py" || status=$?
[ "$status" -eq 0 ] || tail -n 40 "$RUNTIME/sway.log" >&2
exit "$status"
