"""What the "geometry" step prints while it works."""

import time


class Journal:
    """Prints messages, each with the time elapsed since the start."""

    def __init__(self):
        self.start = time.monotonic()

    def __call__(self, *words):
        print(f"[{time.monotonic() - self.start:5.1f} s]", *words, flush=True)
