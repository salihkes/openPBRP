"""The message contract: protocol/messages.json, and the frames and bodies that must fit it."""

import json

from server.core.checker import Checker, Invalid

FROM_CLIENT = "client"
FROM_SERVER = "server"
FROM_BOTH = "both"
NAME_FIELD = "t"


def _refuse_constant(name):
    raise Invalid(f"{name} is not a number")


def parse(text):
    """The value of one JSON text; malformed text, NaN and Infinity raise Invalid."""
    try:
        return json.loads(text, parse_constant=_refuse_constant)
    except (ValueError, RecursionError) as error:
        raise Invalid("not JSON") from error


def encode(name, fields):
    frame = {NAME_FIELD: name, **fields}
    return json.dumps(frame, separators=(",", ":"), allow_nan=False)


class Contract(Checker):
    def __init__(self, path):
        spec = json.loads(path.read_text(encoding="utf-8"))
        super().__init__(spec["types"])
        self.limits = spec["limits"]
        self.http = spec["http"]
        self.messages = spec["messages"]
        for name, message in self.messages.items():
            self._lint_fields(message["fields"], name, ())
        for route, call in self.http.items():
            for part in call.keys() & {"body", "reply"}:
                self.lint(call[part], f"{route} {part}")

    def frame(self, text, sender):
        """The checked message in one socket frame."""
        frame = parse(text)
        self.check_message(frame, sender)
        return frame

    def check_message(self, frame, sender):
        if not isinstance(frame, dict) or not isinstance(frame.get(NAME_FIELD), str):
            raise Invalid("frame: no message name")
        message = self.messages.get(frame[NAME_FIELD])
        if message is None or message["from"] not in (sender, FROM_BOTH):
            raise Invalid("frame: unknown message")
        fields = {key: value for key, value in frame.items() if key != NAME_FIELD}
        self.check_fields(message["fields"], fields, frame[NAME_FIELD])

    def check_body(self, route, value):
        self.check(self.http[route]["body"], value, route)

    def check_reply(self, route, value):
        self.check(self.http[route]["reply"], value, route)
