"""Rate limits kept in memory: at most a number of events in a span of seconds."""

import time
from collections import deque


class Window:
    """One caller's recent events."""

    def __init__(self, count, seconds):
        self.count = count
        self.seconds = seconds
        self.times = deque()

    def wait(self, now):
        """Seconds until another event is allowed; 0 means this one is, and it is counted."""
        while self.times and self.times[0] <= now - self.seconds:
            self.times.popleft()
        if len(self.times) >= self.count:
            return self.times[0] + self.seconds - now
        self.times.append(now)
        return 0.0

    def allow(self, now):
        return self.wait(now) == 0.0

    def is_idle(self, now):
        return not self.times or self.times[-1] <= now - self.seconds


class Limiter:
    """A window for every key, such as a client address or an account name."""

    def __init__(self, count, seconds, clock=time.monotonic):
        self.count = count
        self.seconds = seconds
        self.clock = clock
        self.windows = {}

    def wait(self, key):
        """Seconds until `key` may act again; 0 means it may now, and the act is counted."""
        window = self.windows.get(key)
        if window is None:
            window = self.windows[key] = Window(self.count, self.seconds)
        return window.wait(self.clock())

    def prune(self):
        now = self.clock()
        for key in [key for key, window in self.windows.items() if window.is_idle(now)]:
            del self.windows[key]
