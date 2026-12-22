"""Focus and revision guard shared by the Linux input method and its tests."""
from collections import deque


class Session:
    def __init__(self):
        self.generation = 0
        self.active = False
        self.sensitive = False
        self.strokes = []
        self._erasures = deque(maxlen=128)
        self._before_erase = None

    def activate(self):
        self.clear()
        self.active = True
        self.sensitive = False

    def deactivate(self):
        self.clear()
        self.active = False

    def set_sensitive(self, value):
        if self.sensitive != value:
            self.sensitive = value
            self.clear()

    def append(self, stroke):
        if self.active and not self.sensitive and stroke:
            self.strokes.append(stroke)
            self.generation += 1

    def begin_stroke(self):
        if self.active and not self.sensitive:
            self.generation += 1

    def clear(self):
        self.strokes = []
        self._erasures.clear()
        self._before_erase = None
        self.generation += 1

    def undo(self):
        if self._before_erase is not None:
            return
        # Undo any subsequent pen strokes before restoring the erasure.
        if self._erasures and self._erasures[-1][0] == len(self.strokes):
            _, self.strokes = self._erasures.pop()
            self.generation += 1
        elif self.strokes:
            self.strokes.pop()
            self.generation += 1

    def begin_erase(self):
        if self.active and not self.sensitive and self._before_erase is None:
            # Completed strokes are immutable. Only copy the list of references.
            self._before_erase = self.strokes.copy()

    def end_erase(self):
        before, self._before_erase = self._before_erase, None
        if before is not None and len(before) > len(self.strokes):
            self._erasures.append((len(self.strokes), before))

    def erase(self, x, y, radius=12):
        if not self.active or self.sensitive:
            return False
        def close(a, b):
            dx, dy = b['x'] - a['x'], b['y'] - a['y']
            length = dx * dx + dy * dy
            t = max(0, min(1, ((x-a['x'])*dx + (y-a['y'])*dy) / length)) if length else 0
            return (x-a['x']-t*dx)**2 + (y-a['y']-t*dy)**2 <= radius**2
        def hit(stroke):
            return bool(stroke) and (close(stroke[0], stroke[0]) if len(stroke) == 1 else
                                     any(close(a, b) for a, b in zip(stroke, stroke[1:])))
        remaining = [stroke for stroke in self.strokes if not hit(stroke)]
        if len(remaining) == len(self.strokes):
            return False
        self.strokes = remaining
        self.generation += 1
        return True

    def may_commit(self, generation, text):
        return self.active and not self.sensitive and bool(self.strokes) and self.generation == generation and bool(text)
