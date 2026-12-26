"""Which build of the page is being served, so a page left open across an update can be told."""

import json
import re

from server.core.file_stamp import file_stamp

FILE = "build.json"
FORM = re.compile(r"[0-9a-f]{1,32}")
NO_BUILD = ""


class PageBuild:
    def __init__(self, web):
        self.path = web / FILE
        self._stamp = None
        self._served = NO_BUILD

    def served(self):
        """The build named beside the page, or "" without one; read again when the file changes."""
        stamp = file_stamp(self.path)
        if stamp != self._stamp:
            self._stamp = stamp
            self._served = self._read()
        return self._served

    def is_stale(self, claimed):
        """Whether a client that names its build has another than the one served."""
        served = self.served()
        return claimed is not None and served != NO_BUILD and claimed != served

    def _read(self):
        try:
            build = json.loads(self.path.read_text(encoding="utf-8"))["build"]
        except (OSError, ValueError, KeyError, TypeError):
            return NO_BUILD
        return build if isinstance(build, str) and FORM.fullmatch(build) else NO_BUILD
