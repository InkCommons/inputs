#!/usr/bin/python3
"""Experimental IBus input method. Run manually on an IBus desktop only."""
import json
import math
import sys
import time

import gi
gi.require_version("IBus", "1.0")
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("WebKit2", "4.1")
from gi.repository import Gdk, GLib, GObject, Gtk, IBus, WebKit2  # noqa: E402
from asset_server import AssetServer  # noqa: E402
from session import Session  # noqa: E402


class WritingPanel(Gtk.Window):
    def __init__(self, owner):
        super().__init__(title="InkCommons handwriting")
        self.owner = owner
        self.current = []
        self.erase_previous = None
        self.set_default_size(700, 300)
        self.set_type_hint(Gdk.WindowTypeHint.UTILITY)
        self.set_keep_above(True)
        self.set_accept_focus(False)
        self.set_focus_on_map(False)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        box.set_border_width(8)
        self.add(box)
        self.candidates = Gtk.Box(spacing=4)
        candidate_scroll = Gtk.ScrolledWindow()
        candidate_scroll.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.NEVER)
        candidate_scroll.add(self.candidates)
        box.pack_start(candidate_scroll, False, False, 0)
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
        space = Gtk.Button(label="Space")
        space.set_can_focus(False); space.set_size_request(180, -1)
        space.connect("clicked", lambda _button: owner.insert_space())
        controls.set_center_widget(space)
        recognize = Gtk.Button(label="Recognize")
        recognize.set_can_focus(False); recognize.connect("clicked", lambda _button: owner.recognize())
        controls.pack_end(recognize, False, False, 0)
        self.status = Gtk.Label(label="Loading recognition…")
        box.pack_start(self.status, False, False, 0)
        box.pack_start(controls, False, False, 0)
        # WebKit is an internal worker host; it never receives native methods.
        self.web = WebKit2.WebView()
        self.web.set_size_request(1, 1)
        self.web.set_opacity(0.0)
        box.pack_start(self.web, False, False, 0)
        self.connect("delete-event", lambda *_: (self.hide(), True)[1])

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
        success, pressure = event.get_axis(Gdk.AxisUse.PRESSURE)
        if success:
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


class InkEngine(IBus.Engine):
    __gtype_name__ = "InkCommonsIBusEngine"

    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.session = Session()
        self.content_sensitive = False
        self.panel = WritingPanel(self)
        self.server = AssetServer()
        self.panel.web.connect("decide-policy", self.policy)
        self.panel.web.load_uri(self.server.origin + "/engine.html")
        self.ready = False
        self.busy = False
        self.candidates = []
        self.candidate_generation = None
        self.pending = None
        self.poll_source = GLib.timeout_add(250, self.poll)

    def do_destroy(self):
        self.cancel()
        if self.poll_source is not None:
            GLib.source_remove(self.poll_source); self.poll_source = None
        self.server.close()
        self.panel.destroy()
        IBus.Engine.do_destroy(self)

    def policy(self, _web, decision, kind):
        if kind == WebKit2.PolicyDecisionType.NAVIGATION_ACTION:
            uri = decision.get_navigation_action().get_request().get_uri()
            if uri != self.server.origin + "/engine.html":
                decision.ignore(); return True
        return False

    def evaluate(self, script, callback):
        def finished(web, result, _data):
            try:
                value = web.run_javascript_finish(result).get_js_value()
                callback(json.loads(value.to_json(0)) if value and not value.is_null() and not value.is_undefined() else None)
            except Exception as error:
                self.panel.status.set_text("Recognition error: " + str(error))
                callback(None)
        self.panel.web.run_javascript(script, None, finished, None)

    def poll(self):
        def consume(state):
            if not isinstance(state, dict):
                return
            was_ready = self.ready
            self.ready = bool(state.get("ready"))
            error = state.get("error")
            if error:
                self.panel.status.set_text(error)
            elif self.ready and not was_ready:
                self.panel.status.set_text("")
            result = state.get("result")
            if isinstance(result, dict):
                self.busy = False
                generation = result.get("revision")
                if self.session.active and generation == self.session.generation:
                    self.candidates = list(dict.fromkeys(v for v in result.get("candidates", []) if isinstance(v, str) and v))[:16]
                    self.candidate_generation = generation
                    if self.candidates:
                        self.panel.show_candidates(self.candidates)
                    else:
                        self.panel.mark_candidates_stale()
                    self.panel.status.set_text(result.get("message", "" if self.candidates else "No reading found"))
            if self.ready and self.session.strokes and self.candidate_generation != self.session.generation and not self.busy and not self.panel.current and self.panel.erase_previous is None:
                self.schedule()
        self.evaluate("window.inkEngine ? window.inkEngine.poll() : null", consume)
        return True

    def do_focus_in(self):
        self.session.activate(); self.session.set_sensitive(self.content_sensitive)
        self.invalidate_candidates(); self.panel.cancel_gesture()
        if not self.content_sensitive:
            self.panel.show_all()

    def do_focus_out(self):
        self.session.deactivate(); self.cancel(); self.invalidate_candidates()
        self.panel.cancel_gesture(); self.panel.hide()

    def do_set_content_type(self, purpose, _hints):
        sensitive = purpose in (IBus.InputPurpose.PASSWORD, IBus.InputPurpose.PIN)
        self.content_sensitive = sensitive
        self.session.set_sensitive(sensitive); self.invalidate_candidates()
        self.panel.cancel_gesture()
        if sensitive:
            self.panel.hide()
        elif self.session.active:
            self.panel.show_all()

    def do_process_key_event(self, _keyval, _keycode, _state):
        return False

    def cancel(self):
        if self.pending is not None:
            GLib.source_remove(self.pending); self.pending = None

    def invalidate_candidates(self):
        self.candidates = []; self.candidate_generation = None
        self.panel.show_candidates([])

    def mark_candidates_stale(self):
        self.candidates = []; self.candidate_generation = None
        if self.panel.candidates.get_children():
            self.panel.status.set_text("Updating reading…")
        self.panel.mark_candidates_stale()

    def stroke_finished(self, stroke):
        self.session.append(stroke); self.schedule()

    def schedule(self):
        if self.pending is None and self.session.active and not self.session.sensitive and self.session.strokes and not self.panel.current and self.panel.erase_previous is None:
            self.pending = GLib.timeout_add(1200, self.recognize)

    def recognize(self):
        self.pending = None
        if not self.ready or self.busy or not self.session.active or self.session.sensitive or not self.session.strokes or self.panel.current or self.panel.erase_previous is not None:
            return False
        self.busy = True
        generation = self.session.generation
        script = "window.inkEngine.submit(%s,%d)" % (json.dumps(self.session.strokes), generation)
        def submitted(result):
            if result is not True:
                self.busy = False; self.panel.status.set_text("Recognition could not start")
        self.evaluate(script, submitted)
        return False

    def undo(self):
        self.session.undo()
        if self.session.strokes: self.mark_candidates_stale()
        else: self.invalidate_candidates()
        self.panel.canvas.queue_draw(); self.schedule()

    def clear(self):
        self.cancel(); self.session.clear(); self.invalidate_candidates(); self.panel.cancel_gesture()

    def insert(self, text):
        if not self.panel.current and self.panel.erase_previous is None and text in self.candidates and self.session.may_commit(self.candidate_generation, text):
            self.commit_text(IBus.Text.new_from_string(text)); self.clear()

    def insert_space(self):
        if self.session.active and not self.session.sensitive:
            self.commit_text(IBus.Text.new_from_string(" "))


def main():
    IBus.init()
    bus = IBus.Bus()
    if not bus.is_connected():
        sys.exit("No IBus session is running")
    factory = IBus.Factory.new(bus.get_connection())
    factory.add_engine("inkcommons-handwriting", InkEngine.__gtype__)
    component = IBus.Component.new("org.inkcommons.IBus.Handwriting", "InkCommons handwriting", "0.1", "Unspecified", "InkCommons", "https://inkcommons.github.io", "", "")
    descriptor = IBus.EngineDesc.new("inkcommons-handwriting", "InkCommons handwriting", "Experimental handwriting", "fr", "Unspecified", "InkCommons", "", "default")
    component.add_engine(descriptor)
    if not bus.register_component(component):
        sys.exit("Could not register the IBus component")
    bus.connect("disconnected", lambda *_: Gtk.main_quit())
    Gtk.main()


if __name__ == "__main__":
    main()
