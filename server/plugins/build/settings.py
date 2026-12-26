"""The plugin's limits: defaults here, overridden by settings.json in its data folder."""

import json

FILE = "settings.json"
DEFAULTS = {
    "max_parts": 2000,
    "max_parts_per_builder": 500,
    "change_burst": 2400,
    "changes_per_second": 240,
}
LARGEST = 1_000_000


def load(folder, log):
    """The limits; the file is written with the defaults the first time, for the owner to edit."""
    path = folder / FILE
    if not path.exists():
        path.write_text(json.dumps(DEFAULTS, indent="\t") + "\n", encoding="utf-8")
        return dict(DEFAULTS)
    try:
        written = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as problem:
        log.warning("%s is unreadable, using the defaults: %s", FILE, problem)
        return dict(DEFAULTS)
    return _merged(written if isinstance(written, dict) else {}, log)


def _merged(written, log):
    limits = dict(DEFAULTS)
    for key, value in written.items():
        if key in DEFAULTS and type(value) is int and 0 < value <= LARGEST:
            limits[key] = value
        else:
            log.warning("%s: %s is not a limit this plugin knows, or not a count", FILE, key)
    return limits


class Budget:
    """How many part changes each builder may still make: a bucket that refills steadily."""

    def __init__(self, burst, per_second, clock):
        self.burst = burst
        self.per_second = per_second
        self.clock = clock
        self._levels = {}

    def spend(self, name, cost):
        """Takes `cost` changes from the builder's bucket; False when it does not hold that many."""
        now = self.clock()
        level, since = self._levels.get(name, (self.burst, now))
        level = min(self.burst, level + (now - since) * self.per_second)
        if cost > level:
            self._levels[name] = (level, now)
            return False
        self._levels[name] = (level - cost, now)
        return True

    def prune(self):
        """Forgets builders whose buckets are full again."""
        now = self.clock()
        for name, (level, since) in list(self._levels.items()):
            if level + (now - since) * self.per_second >= self.burst:
                del self._levels[name]
