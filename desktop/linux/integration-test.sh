#!/bin/sh
# Requires IBus, GTK 3, PyGObject, pycairo, WebKitGTK 4.1, Xvfb and network.
# Runs against a private D-Bus/IBus session and uses synthetic ink only.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
export INKCOMMONS_TEST_ROOT="$ROOT"
export INKCOMMONS_PYTHON="${PYTHON:-/usr/bin/python3}"
cd "$ROOT"
dbus-run-session -- xvfb-run -a sh -c '
  set -eu
  ibus-daemon -ds
  "$INKCOMMONS_PYTHON" "$INKCOMMONS_TEST_ROOT/desktop/linux/tests/ibus_driver.py" &
  worker=$!
  trap '\''kill "$worker" 2>/dev/null || true; ibus exit >/dev/null 2>&1 || true'\'' EXIT
  sleep 2
  "$INKCOMMONS_PYTHON" "$INKCOMMONS_TEST_ROOT/desktop/linux/tests/ibus_client.py"
'
