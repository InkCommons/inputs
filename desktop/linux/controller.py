"""Recognition and session logic shared by the IBus and Wayland front ends.

A front end mixes ``InkController`` into its class, calls ``init_controller``
and implements ``commit(text)``, which must insert text only into the client
that is focused now, and ``delete_previous()``, which deletes the selection or
the character before the cursor in that client. ``cursor_at_end()`` tells
whether the cursor is known to be at the end of the text. Focus changes call
``focus_in``/``focus_out`` and content type changes call
``set_content_sensitive``.
"""
import json

from panel import WritingPanel  # Selects the GTK and WebKitGTK versions first.
from gi.repository import GLib, WebKit2  # noqa: E402

from asset_server import AssetServer  # noqa: E402
from editing import is_word  # noqa: E402
from session import Session  # noqa: E402


class InkController:
    def init_controller(self):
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

    def close_controller(self):
        self.cancel()
        if self.poll_source is not None:
            GLib.source_remove(self.poll_source); self.poll_source = None
        self.server.close()
        self.panel.destroy()

    def commit(self, text):
        raise NotImplementedError

    def delete_previous(self):
        raise NotImplementedError

    def cursor_at_end(self):
        return False

    def settings_changed(self):
        if self.panel.settings["auto_recognize"]:
            self.schedule()
        else:
            self.cancel()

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

    def focus_in(self):
        self.session.activate(); self.session.set_sensitive(self.content_sensitive)
        self.invalidate_candidates(); self.panel.cancel_gesture()
        if not self.content_sensitive:
            self.panel.reveal()

    def focus_out(self):
        self.session.deactivate(); self.cancel(); self.invalidate_candidates()
        self.panel.cancel_gesture(); self.panel.hide()

    def set_content_sensitive(self, sensitive):
        self.content_sensitive = sensitive
        self.session.set_sensitive(sensitive); self.invalidate_candidates()
        self.panel.cancel_gesture()
        if sensitive:
            self.panel.hide()
        elif self.session.active:
            self.panel.reveal()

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
        if self.pending is None and self.panel.settings["auto_recognize"] and self.session.active and not self.session.sensitive and self.session.strokes and not self.panel.current and self.panel.erase_previous is None:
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
            if self.panel.settings["trailing_space"] and is_word(text) and self.cursor_at_end():
                text += " "
            self.commit(text); self.clear()

    def insert_space(self):
        self.insert_separator(" ")

    def insert_line_break(self):
        # A literal line feed: a simulated Return key could submit a form.
        self.insert_separator("\n")

    def insert_separator(self, text):
        # Pending ink and suggestions stay: the writer may still choose one.
        if self.session.active and not self.session.sensitive:
            self.commit(text)

    def backspace(self):
        if self.session.active and not self.session.sensitive:
            self.delete_previous()
