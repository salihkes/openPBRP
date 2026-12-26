"""A plugin only the tests use: it answers, shouts, registers commands and pages, and can fail."""

FILLER_BYTES = 70000


def create(host):
    return Echo(host)


class Echo:
    def __init__(self, host):
        self.host = host
        self.events = []
        host.command("echo", "player", self.echo, "/echo text")
        host.command("stamp", "builder", self.stamp, "/stamp note")
        host.command("boom", "player", self.boom, "/boom")

    async def start(self):
        self.events.append("start")
        (self.host.folder / "started").write_text(self.host.id)

    async def stop(self):
        self.events.append("stop")
        self.host.audit("echo", "stop", f"{len(self.host.players())} present")
        (self.host.folder / "stopped").write_text(self.host.id)

    async def on_join(self, player):
        self.events.append(f"join {player.name}")
        present = [other.name for other in self.host.players()]
        await self.host.send(player, "hello", {"present": present})

    async def on_leave(self, player):
        self.events.append(f"leave {player.name}")
        await self.host.broadcast("left", {"name": player.name})

    async def on_message(self, player, name, data):
        await getattr(self, f"heard_{name}")(player, data)

    async def heard_say(self, player, data):
        await self.host.send(player, "said", {"by": player.name, "text": data["text"]})

    async def heard_shout(self, player, data):
        skip = None if data["to_me_too"] else player
        await self.host.broadcast("said", {"by": player.name, "text": data["text"]}, skip=skip)

    async def heard_where(self, player, _data):
        builder = self.host.allows(player, "builder")
        spot = {"p": list(player.position), "role": player.role, "builder": builder}
        await self.host.send(player, "spot", spot)

    async def heard_fail(self, _player, _data):
        raise RuntimeError("deliberate failure")

    async def heard_misuse(self, player, data):
        """Tries a send the host must refuse, then says what the refusal was."""
        attempts = {
            "wrong_type": ("said", {"by": player.name, "text": 5}),
            "extra_field": ("said", {"by": player.name, "text": "x", "more": 1}),
            "unknown_name": ("nothing", {}),
            "client_name": ("say", {"text": "x"}),
            "not_finite": ("blob", {"data": {"deep": [float("nan")]}}),
            "too_large": ("blob", {"data": {"filler": "x" * FILLER_BYTES}}),
        }
        try:
            await self.host.broadcast(*attempts[data["how"]])
            outcome = "sent"
        except ValueError as error:
            outcome = type(error).__name__
        await self.host.send(player, "said", {"by": player.name, "text": outcome})

    async def echo(self, _player, arguments):
        return arguments

    async def stamp(self, player, arguments):
        self.host.audit(player.name, "stamp", arguments)
        return "Stamped."

    async def boom(self, _player, _arguments):
        raise RuntimeError("deliberate failure")

    def routes(self):
        return [
            ("GET", "/notes", self.read_notes),
            ("POST", "/notes", self.write_note),
            ("GET", "/staff/only", self.staff_only),
            ("GET", "/boom", self.broken_page),
            ("GET", "/text", self.text_page),
        ]

    async def read_notes(self, call):
        return {"name": call.name, "role": call.role, "query": call.query, "body": call.body}

    async def write_note(self, call):
        return 201, {"saved": call.body, "by": call.name}

    async def staff_only(self, call):
        if call.role not in ("mod", "admin"):
            return 403, {"error": "Staff only."}
        return {"welcome": call.name}

    async def broken_page(self, _call):
        raise RuntimeError("deliberate failure")

    async def text_page(self, _call):
        return "not an object"
