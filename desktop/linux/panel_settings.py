"""Panel settings, kept between runs in the user's configuration directory."""
import json
import os
from pathlib import Path

from gi.repository import GLib

DEFAULTS = {"edge": "bottom", "width": 700, "height": 300,
            # As on macOS: recognize after a pause, and add a space after a
            # word inserted at the end of the text.
            "auto_recognize": True, "trailing_space": True}


def path():
    return Path(GLib.get_user_config_dir()) / "inkcommons-inputs" / "linux-panel.json"


def load():
    """Saved settings merged with the defaults; invalid values are ignored."""
    settings = dict(DEFAULTS)
    try:
        saved = json.loads(path().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return settings
    if not isinstance(saved, dict):
        return settings
    if saved.get("edge") in ("top", "bottom"):
        settings["edge"] = saved["edge"]
    for key in ("auto_recognize", "trailing_space"):
        if isinstance(saved.get(key), bool):
            settings[key] = saved[key]
    for key in ("width", "height"):
        value = saved.get(key)
        if isinstance(value, int) and not isinstance(value, bool) and 100 <= value <= 10000:
            settings[key] = value
    return settings


def save(settings):
    """Write the settings atomically. Returns False if they could not be saved."""
    target = path()
    temporary = target.with_suffix(".tmp")
    try:
        target.parent.mkdir(parents=True, exist_ok=True)
        temporary.write_text(json.dumps({key: settings[key] for key in DEFAULTS}), encoding="utf-8")
        os.replace(temporary, target)
    except OSError:
        return False
    return True


def drag_size(start_size, start_pointer, pointer, bottom, minimum, maximum):
    """Panel size while its resize handle is dragged.

    The panel stays centered on its edge, so dragging away from the center
    widens it on both sides, and dragging away from the anchored edge makes it
    taller. Pointer positions are ``(x, y)`` with x relative to the panel's
    center and y relative to its anchored edge, which do not move while the
    panel is resized.
    """
    width = start_size[0] + 2 * (abs(pointer[0]) - abs(start_pointer[0]))
    dy = pointer[1] - start_pointer[1]
    height = start_size[1] + (-dy if bottom else dy)
    return (int(round(min(max(width, minimum[0]), maximum[0]))),
            int(round(min(max(height, minimum[1]), maximum[1]))))
