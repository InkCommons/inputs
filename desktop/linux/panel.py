"""GTK writing panel shared by the Linux input method front ends."""
import math
import os

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("WebKit2", "4.1")
from gi.repository import Gdk, Gtk, WebKit2  # noqa: E402

import panel_settings  # noqa: E402

MARGIN = 12  # Distance between the panel and its screen edge.


def layer_shell():
    """Return the GtkLayerShell module when the Wayland compositor supports it."""
    if os.environ.get("INKCOMMONS_LAYER_SHELL") == "0":
        return None
    display = Gdk.Display.get_default()
    if display is None or "Wayland" not in type(display).__name__:
        return None
    try:
        gi.require_version("GtkLayerShell", "0.1")
        from gi.repository import GtkLayerShell
    except (ImportError, ValueError):
        return None
    return GtkLayerShell if GtkLayerShell.is_supported() else None


def pressure_of(event):
    """Normalized pen pressure, or None for a mouse or touchpad.

    PyGObject returns ``(found, value)`` for gdk_event_get_axis, but recent
    versions return None instead when the axis is missing.
    """
    result = event.get_axis(Gdk.AxisUse.PRESSURE)
    if isinstance(result, tuple):
        found, value = result
        return value if found else None
    return None if result is None or isinstance(result, bool) else result


class WritingPanel(Gtk.Window):
    def __init__(self, owner):
        super().__init__(title="InkCommons handwriting")
        self.owner = owner
        self.current = []
        self.erase_previous = None
        self.resize_start = None
        self.minimized = False
        self.layer = layer_shell()
        self.settings = panel_settings.load()
        self.set_default_size(panel_settings.DEFAULTS["width"], panel_settings.DEFAULTS["height"])
        if self.layer is not None:
            # A layer surface without keyboard interactivity receives pointer
            # and tablet input but never takes keyboard focus from the client.
            self.layer.init_for_window(self)
            self.layer.set_namespace(self, "inkcommons-handwriting")
            self.layer.set_layer(self, self.layer.Layer.TOP)
            self.layer.set_keyboard_mode(self, self.layer.KeyboardMode.NONE)
            bottom = self.settings["edge"] == "bottom"
            self.layer.set_anchor(self, self.layer.Edge.BOTTOM, bottom)
            self.layer.set_anchor(self, self.layer.Edge.TOP, not bottom)
            self.layer.set_margin(self, self.layer.Edge.BOTTOM, MARGIN)
            self.layer.set_margin(self, self.layer.Edge.TOP, MARGIN)
        else:
            self.set_type_hint(Gdk.WindowTypeHint.UTILITY)
            self.set_keep_above(True)
            self.set_accept_focus(False)
            self.set_focus_on_map(False)
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.add(outer)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        box.set_border_width(8)
        outer.pack_start(box, True, True, 0)
        self.box = box
        # A minimized panel is only this button; it keeps the ink.
        self.restore = Gtk.Button(label="✎")
        self.restore.set_can_focus(False)
        self.restore.set_size_request(56, 40)
        self.restore.set_tooltip_text("Show the handwriting panel")
        self.restore.get_accessible().set_name("Show handwriting panel")
        self.restore.connect("clicked", lambda _button: self.set_minimized(False))
        self.restore.set_no_show_all(True)
        outer.pack_start(self.restore, False, False, 0)
        if self.layer is not None:
            # Layer surfaces have no window frame: this handle on the free edge
            # resizes the panel and remembers its size.
            self.grip = Gtk.EventBox()
            self.grip.set_tooltip_text("Drag to resize the panel")
            self.grip.get_accessible().set_name("Resize panel")
            self.grip.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.BUTTON_RELEASE_MASK
                                 | Gdk.EventMask.POINTER_MOTION_MASK)
            handle = Gtk.DrawingArea()
            handle.set_size_request(-1, 12)
            handle.connect("draw", self.draw_grip)
            self.grip.add(handle)
            self.grip.connect("realize", lambda widget: widget.get_window().set_cursor(
                Gdk.Cursor.new_from_name(widget.get_display(), "all-scroll")))
            self.grip.connect("button-press-event", self.grip_down)
            self.grip.connect("motion-notify-event", self.grip_move)
            self.grip.connect("button-release-event", self.grip_up)
            box.pack_start(self.grip, False, False, 0)
            self.connect("map", lambda _window: self.fit_to_monitor())
        top = Gtk.Box(spacing=5)
        self.candidates = Gtk.Box(spacing=4)
        candidate_scroll = Gtk.ScrolledWindow()
        candidate_scroll.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.NEVER)
        candidate_scroll.add(self.candidates)
        top.pack_start(candidate_scroll, True, True, 0)
        self.backspace = self.key("⌫", "Delete", "Delete the selection or the character before the cursor",
                                  owner.backspace)
        top.pack_end(self.backspace, False, False, 0)
        box.pack_start(top, False, False, 0)
        self.canvas = Gtk.DrawingArea()
        self.canvas.set_size_request(500, 180)
        self.canvas.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.BUTTON_RELEASE_MASK | Gdk.EventMask.POINTER_MOTION_MASK)
        self.canvas.connect("draw", self.draw)
        self.canvas.connect("button-press-event", self.down)
        self.canvas.connect("motion-notify-event", self.move)
        self.canvas.connect("button-release-event", self.up)
        box.pack_start(self.canvas, True, True, 0)
        controls = Gtk.Box(spacing=5)
        left = Gtk.Box(spacing=5)
        for label, callback in [("Undo stroke", owner.undo), ("Clear ink", owner.clear)]:
            button = Gtk.Button(label=label)
            button.set_can_focus(False)
            button.connect("clicked", lambda _button, action=callback: action())
            left.pack_start(button, False, False, 0)
        controls.pack_start(left, False, False, 0)
        self.pen = Gtk.ToggleButton(label="✎")
        self.pen.set_tooltip_text("Pen")
        self.pen.get_accessible().set_name("Pen")
        self.pen.set_can_focus(False)
        self.pen.set_active(True)
        controls.pack_start(self.pen, False, False, 0)
        self.eraser = Gtk.ToggleButton()
        eraser_icon = Gtk.DrawingArea()
        eraser_icon.set_size_request(18, 18)
        def draw_eraser(widget, cr):
            color = widget.get_style_context().get_color(widget.get_state_flags())
            cr.set_source_rgba(color.red, color.green, color.blue, color.alpha)
            cr.set_line_width(1.7); cr.set_line_join(1)
            cr.move_to(2, 11); cr.line_to(10, 3); cr.line_to(16, 9); cr.line_to(10, 15); cr.line_to(6, 15); cr.close_path(); cr.stroke()
            cr.move_to(7, 6); cr.line_to(13, 12); cr.stroke()
            cr.move_to(10, 16); cr.line_to(17, 16); cr.stroke()
            return False
        eraser_icon.connect("draw", draw_eraser)
        self.eraser.set_image(eraser_icon)
        self.eraser.get_accessible().set_name("Eraser")
        self.eraser.set_tooltip_text("Touch a stroke to remove it")
        self.eraser.set_can_focus(False)
        controls.pack_start(self.eraser, False, False, 0)
        self.eraser.connect("toggled", lambda button: self.pen.set_active(not button.get_active()))
        self.pen.connect("toggled", self.toggle_pen)
        self.eraser_once = Gtk.CheckButton(label="Once")
        self.eraser_once.set_tooltip_text("Turn the eraser off after one gesture")
        self.eraser_once.set_can_focus(False)
        controls.pack_start(self.eraser_once, False, False, 0)
        self.eraser_hold = Gtk.GestureLongPress.new(self.eraser)
        self.eraser_hold.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
        self.eraser_hold.connect("pressed", self.show_eraser_menu)
        separators = Gtk.Box(spacing=4)
        self.space = self.key("Space", "Space", "Insert a space", owner.insert_space)
        self.space.set_size_request(180, -1)
        separators.pack_start(self.space, False, False, 0)
        self.line_break = self.key("↵", "Insert line break", "Insert a line break in the active text field",
                                   owner.insert_line_break)
        self.line_break.set_size_request(44, -1)
        separators.pack_start(self.line_break, False, False, 0)
        controls.set_center_widget(separators)
        recognize = Gtk.Button(label="Recognize")
        recognize.set_can_focus(False); recognize.connect("clicked", lambda _button: owner.recognize())
        controls.pack_end(recognize, False, False, 0)
        self.minimize = Gtk.Button(label="⌄")
        self.minimize.set_can_focus(False)
        self.minimize.set_tooltip_text("Minimize the panel; the ink is kept")
        self.minimize.get_accessible().set_name("Minimize panel")
        self.minimize.connect("clicked", lambda _button: self.set_minimized(True))
        controls.pack_end(self.minimize, False, False, 0)
        self.show_settings = Gtk.ToggleButton(label="⚙")
        self.show_settings.set_can_focus(False)
        self.show_settings.set_tooltip_text("Settings")
        self.show_settings.get_accessible().set_name("Settings")
        controls.pack_end(self.show_settings, False, False, 0)
        # An inline row rather than a popup menu, whose grab could take the
        # keyboard focus from the text field.
        self.settings_row = Gtk.Box(spacing=12)
        self.settings_row.set_no_show_all(True)
        self.setting_checks = {}
        for key, label, tooltip in (
                ("auto_recognize", "Recognize automatically", "Recognize after a pause in writing; otherwise press Recognize"),
                ("trailing_space", "Space after a word",
                 "Add a space after a word inserted at the end of the text")):
            check = Gtk.CheckButton(label=label)
            check.set_can_focus(False)
            check.set_tooltip_text(tooltip)
            check.set_active(self.settings[key])
            check.connect("toggled", self.setting_toggled, key)
            check.show()
            self.settings_row.pack_start(check, False, False, 0)
            self.setting_checks[key] = check
        self.show_settings.connect("toggled", lambda button: self.settings_row.set_visible(button.get_active()))
        if self.layer is not None:
            # Layer surfaces cannot be dragged; move the panel to the other edge.
            self.move_edge = Gtk.Button(label="⇅")
            self.move_edge.set_tooltip_text("Move the panel to the other screen edge")
            self.move_edge.get_accessible().set_name("Move panel")
            self.move_edge.set_can_focus(False)
            self.move_edge.connect("clicked", lambda _button: self.toggle_edge())
            controls.pack_end(self.move_edge, False, False, 0)
        self.status = Gtk.Label(label="Loading recognition…")
        box.pack_start(self.status, False, False, 0)
        box.pack_start(self.settings_row, False, False, 0)
        box.pack_start(controls, False, False, 0)
        # WebKit is an internal worker host; it never receives native methods.
        self.web = WebKit2.WebView()
        self.web.set_size_request(1, 1)
        self.web.set_opacity(0.0)
        # Outside the sheet, so that a minimized panel keeps its worker mapped.
        outer.pack_start(self.web, False, False, 0)
        self.connect("delete-event", lambda *_: (self.hide(), True)[1])
        if self.layer is not None:
            self.place_grip()
            self.apply_size(self.settings["width"], self.settings["height"])

    @staticmethod
    def key(label, name, tooltip, action):
        """A button that acts on the text field and never takes the focus."""
        button = Gtk.Button(label=label)
        button.set_can_focus(False)
        button.set_tooltip_text(tooltip)
        button.get_accessible().set_name(name)
        button.connect("clicked", lambda _button: action())
        return button

    def setting_toggled(self, check, key):
        self.settings[key] = check.get_active()
        panel_settings.save(self.settings)
        self.owner.settings_changed()

    def anchored_bottom(self):
        return self.layer.get_anchor(self, self.layer.Edge.BOTTOM)

    def toggle_edge(self):
        bottom = self.anchored_bottom()
        self.layer.set_anchor(self, self.layer.Edge.BOTTOM, not bottom)
        self.layer.set_anchor(self, self.layer.Edge.TOP, bottom)
        self.settings["edge"] = "top" if bottom else "bottom"
        self.place_grip()
        panel_settings.save(self.settings)

    def place_grip(self):
        """Keep the resize handle on the edge away from the screen edge."""
        self.box.reorder_child(self.grip, 0 if self.anchored_bottom() else len(self.box.get_children()) - 1)

    def reveal(self):
        """Show the panel for a text field, minimized if the writer chose so."""
        self.show_all()
        self.box.set_visible(not self.minimized)
        self.restore.set_visible(self.minimized)

    def set_minimized(self, minimized):
        if minimized:
            self.cancel_gesture()
        self.minimized = minimized
        self.box.set_visible(not minimized)
        self.restore.set_visible(minimized)
        self.resize(1, 1)  # Shrink to the visible contents.

    def apply_size(self, width, height):
        # A layer surface follows its contents' size request, not resize().
        self.box.set_size_request(width, height)
        self.resize(1, 1)

    def size_limits(self):
        request = self.box.get_size_request()
        self.box.set_size_request(-1, -1)
        minimum, _natural = self.get_preferred_size()
        self.box.set_size_request(*request)
        maximum = (10000, 10000)
        window = self.get_window()
        if window is not None:
            monitor = self.get_display().get_monitor_at_window(window)
            if monitor is not None:
                area = monitor.get_geometry()
                maximum = (area.width, area.height - 2 * MARGIN)
        return (minimum.width, minimum.height), (max(maximum[0], minimum.width), max(maximum[1], minimum.height))

    def fit_to_monitor(self):
        minimum, maximum = self.size_limits()
        width, height = self.box.get_size_request()
        fitted = (min(max(width, minimum[0]), maximum[0]), min(max(height, minimum[1]), maximum[1]))
        if fitted != (width, height):
            self.apply_size(*fitted)

    def edge_point(self, widget, event):
        """Pointer position relative to the panel's center and anchored edge."""
        x, y = widget.translate_coordinates(self, event.x, event.y)
        width, height = self.get_allocated_width(), self.get_allocated_height()
        return x - width / 2, (y - height) if self.anchored_bottom() else y

    def grip_down(self, widget, event):
        if event.button != 1:
            return False
        self.resize_start = ((self.get_allocated_width(), self.get_allocated_height()),
                             self.edge_point(widget, event), self.size_limits())
        return True

    def grip_move(self, widget, event):
        if self.resize_start is None:
            return False
        size, pointer, (minimum, maximum) = self.resize_start
        width, height = panel_settings.drag_size(size, pointer, self.edge_point(widget, event),
                                                 self.anchored_bottom(), minimum, maximum)
        self.apply_size(width, height)
        return True

    def grip_up(self, widget, event):
        if event.button != 1 or self.resize_start is None:
            return False
        self.grip_move(widget, event)
        self.resize_start = None
        width, height = self.box.get_size_request()
        self.settings.update(width=width, height=height)
        panel_settings.save(self.settings)
        return True

    @staticmethod
    def draw_grip(widget, cr):
        color = widget.get_style_context().get_color(widget.get_state_flags())
        cr.set_source_rgba(color.red, color.green, color.blue, 0.5 * color.alpha)
        width, height = widget.get_allocated_width(), widget.get_allocated_height()
        cr.set_line_width(4); cr.set_line_cap(1)
        cr.move_to(width / 2 - 24, height / 2); cr.line_to(width / 2 + 24, height / 2); cr.stroke()
        return False

    def draw(self, widget, cr):
        area = widget.get_allocation()
        cr.set_source_rgb(.14, .15, .16); cr.paint()
        cr.set_source_rgb(.35, .43, .6); cr.set_line_width(1)
        for y in (area.height * .33, area.height * .67):
            cr.move_to(0, y); cr.line_to(area.width, y)
        cr.stroke()
        cr.set_source_rgb(.97, .94, .9); cr.set_line_width(3.5)
        cr.set_line_cap(1); cr.set_line_join(1)
        for stroke in self.owner.session.strokes + ([self.current] if self.current else []):
            if not stroke:
                continue
            first = stroke[0]
            cr.move_to(first["x"], first["y"])
            for point in stroke[1:]:
                cr.line_to(point["x"], point["y"])
            cr.stroke()
            if all(p["x"] == first["x"] and p["y"] == first["y"] for p in stroke):
                cr.arc(first["x"], first["y"], 1.75, 0, 6.283185307); cr.fill()
        return False

    def cancel_gesture(self):
        self.current = []
        if self.erase_previous is not None:
            self.owner.session.end_erase()
            self.erase_previous = None
            if self.eraser_once.get_active():
                self.eraser.set_active(False)
        self.canvas.queue_draw()

    def toggle_pen(self, button):
        if button.get_active():
            self.eraser.set_active(False)
        elif not self.eraser.get_active():
            button.set_active(True)

    def show_eraser_menu(self, gesture, _x, _y):
        gesture.set_state(Gtk.EventSequenceState.CLAIMED)
        menu = Gtk.Menu()
        for label, once in (("One gesture", True), ("Stay active", False)):
            item = Gtk.CheckMenuItem(label=label)
            item.set_active(self.eraser_once.get_active() == once)
            def choose(_item, value=once):
                self.eraser_once.set_active(value); self.eraser.set_active(True)
            item.connect("activate", choose)
            menu.append(item)
        menu.show_all()
        menu.popup_at_widget(self.eraser, Gdk.Gravity.NORTH_WEST, Gdk.Gravity.SOUTH_WEST, None)

    @staticmethod
    def point(event):
        point = {"x": event.x, "y": event.y, "t": float(event.time)}
        pressure = pressure_of(event)
        if pressure is not None:
            point["pressure"] = pressure
        return point

    def down(self, _widget, event):
        if event.button != 1 or not self.owner.session.active or self.owner.session.sensitive:
            return False
        if self.current or self.erase_previous is not None:
            return False
        self.owner.cancel()
        self.owner.session.begin_stroke()
        self.owner.mark_candidates_stale()
        if self.eraser.get_active():
            self.owner.session.begin_erase()
            self.erase_previous = self.point(event)
            self.erase_to(self.erase_previous)
            return True
        self.current = [self.point(event)]
        self.canvas.queue_draw()
        return True

    def move(self, _widget, event):
        if self.erase_previous is not None:
            self.erase_to(self.point(event)); return True
        if self.current:
            self.current.append(self.point(event)); self.canvas.queue_draw()
        return bool(self.current)

    def up(self, _widget, event):
        if event.button == 1 and self.erase_previous is not None:
            self.erase_to(self.point(event))
            self.cancel_gesture()
            self.owner.schedule(); return True
        if event.button != 1 or not self.current:
            return False
        self.current.append(self.point(event))
        stroke, self.current = self.current, []
        self.owner.stroke_finished(stroke); self.canvas.queue_draw()
        return True

    def erase_to(self, point):
        previous = self.erase_previous or point
        steps = max(1, math.ceil(math.hypot(point['x']-previous['x'], point['y']-previous['y']) / 6))
        for i in range(steps + 1):
            t = i / steps
            if self.owner.session.erase(previous['x'] + (point['x']-previous['x'])*t,
                                        previous['y'] + (point['y']-previous['y'])*t):
                if self.owner.session.strokes: self.owner.mark_candidates_stale()
                else: self.owner.invalidate_candidates()
        self.erase_previous = point
        self.canvas.queue_draw()

    def show_candidates(self, values):
        for child in self.candidates.get_children():
            self.candidates.remove(child)
        for value in values:
            button = Gtk.Button(label=value); button.set_can_focus(False)
            button.connect("clicked", lambda _button, text=value: self.owner.insert(text))
            self.candidates.pack_start(button, False, False, 0)
            button.show()

    def mark_candidates_stale(self):
        for button in self.candidates.get_children():
            button.set_sensitive(False)
            button.set_tooltip_text("Previous reading; recognize again before inserting")
