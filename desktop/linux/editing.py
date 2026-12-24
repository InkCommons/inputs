"""Text editing rules shared by the Linux front ends and their tests."""
from gi.repository import GLib

# PCRE2's \X matches one extended grapheme cluster (a user-perceived character).
# Splitting copies the pieces: a GLib.MatchInfo would refer to a temporary copy
# of the Python string.
_CLUSTER = GLib.Regex.new(r"(\X)", GLib.RegexCompileFlags.OPTIMIZE, 0)


# Letters, marks and digits, joined by apostrophes or hyphens, as on macOS.
_WORD = GLib.Regex.new(r"^[\p{L}\p{M}\p{N}]+(?:['’\-][\p{L}\p{M}\p{N}]+)*$", 0, 0)


def is_word(text):
    """True for a candidate that a trailing space may follow, such as "l’été"."""
    return bool(text) and _WORD.match(text, 0)[0]


def at_end(surrounding, cursor, anchor):
    """True when the cursor is at the end of the reported text, with no selection."""
    return cursor == anchor == len(surrounding)


def last_cluster_length(text):
    """UTF-8 length in bytes of the last user-perceived character of ``text``."""
    clusters = [piece for piece in _CLUSTER.split(text, 0) if piece] if text else []
    return len(clusters[-1].encode("utf-8")) if clusters else 0


def backspace_span(surrounding, cursor, anchor):
    """Bytes to delete before and after the cursor for a backspace key.

    ``surrounding`` is the UTF-8 text around the cursor as reported by the
    client, ``cursor`` and ``anchor`` are byte offsets into it. A selection is
    deleted as a whole; otherwise the character before the cursor is deleted.
    Returns None when the reported state is inconsistent, and (0, 0) when there
    is nothing to delete.
    """
    if not 0 <= cursor <= len(surrounding) or not 0 <= anchor <= len(surrounding):
        return None
    try:
        before = surrounding[:cursor].decode("utf-8")
        surrounding[min(cursor, anchor):max(cursor, anchor)].decode("utf-8")
    except UnicodeDecodeError:
        return None
    if anchor != cursor:
        return cursor - min(cursor, anchor), max(cursor, anchor) - cursor
    return last_cluster_length(before), 0
