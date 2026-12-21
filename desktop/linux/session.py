"""Focus and revision guard shared by the Linux input method and its tests."""

class Session:
    def __init__(self):
        self.generation = 0
        self.active = False
        self.sensitive = False
        self.strokes = []

    def activate(self):
        self.generation += 1
        self.active = True
        self.sensitive = False
        self.strokes = []

    def deactivate(self):
        self.generation += 1
        self.active = False
        self.strokes = []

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
        self.generation += 1

    def undo(self):
        if self.strokes:
            self.strokes.pop()
            self.generation += 1

    def may_commit(self, generation, text):
        return self.active and not self.sensitive and bool(self.strokes) and self.generation == generation and bool(text)
