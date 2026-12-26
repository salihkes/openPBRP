"""What the tests share: a server on temporary folders and clients that hold it to the contract."""

import asyncio
import io
import json
import logging
import shutil
import tempfile
import unittest
from pathlib import Path

from aiohttp import WSMsgType
from aiohttp.test_utils import TestClient, TestServer
from PIL import Image

from server.accounts import session
from server.core import config, contract
from server.core.paths import Folders
from server.core.state import STATE
from server.main import build
from server.net.flags import RESCAN_SECONDS

logging.getLogger("flags").setLevel(logging.ERROR)
logging.getLogger("plugin").setLevel(logging.CRITICAL)

ORIGIN = "http://game.test"
PASSWORD = "correct horse battery"
OTHER_PASSWORD = "another fine passphrase"
CHEAP_HASH = {"time_cost": 1, "memory_kib": 8, "parallelism": 1}
MANY_REGISTRATIONS = [1000, 86400]
WAIT_SECONDS = 3.0
QUIET_SECONDS = 0.35


def png_bytes(width=4, height=4):
    """Test data: a plain PNG made in memory."""
    data = io.BytesIO()
    Image.new("RGB", (width, height), (200, 30, 60)).save(data, format="PNG")
    return data.getvalue()


def temporary_folders(root, plugins=None):
    """Empty folders under `root`, with the shipped settings template and the real contract."""
    folders = Folders(
        config=root / "config",
        data=root / "data",
        assets=root / "assets",
        plugins=plugins or root / "plugins",
        web=root / "web",
    )
    made = (folders.config, folders.data, folders.assets / "flags", folders.plugins, folders.web)
    for folder in made:
        folder.mkdir(parents=True, exist_ok=True)
    shutil.copy(Folders().config / config.TEMPLATE, folders.config / config.TEMPLATE)
    return folders


class PlainServer(TestServer):
    """A test server that, like the real one, lets handlers finish when a client vanishes."""

    async def _make_runner(self, **settings):
        settings["handler_cancellation"] = False
        return await super()._make_runner(**settings)


class Wire:
    """A test's end of a socket; every frame it reads must match the contract."""

    def __init__(self, socket, rules):
        self.socket = socket
        self.rules = rules

    async def send(self, name, /, **fields):
        await self.socket.send_str(contract.encode(name, fields))

    async def read(self, seconds=WAIT_SECONDS):
        """The next frame, or None when the socket closed or stayed silent."""
        try:
            message = await self.socket.receive(timeout=seconds)
        except asyncio.TimeoutError:
            return None
        if message.type is not WSMsgType.TEXT:
            return None
        frame = json.loads(message.data)
        self.rules.check_message(frame, contract.FROM_SERVER)
        return frame

    async def expect(self, name):
        """The next frame with this name; frames of other kinds before it are passed over."""
        while (frame := await self.read()) is not None:
            if frame["t"] == name:
                return frame
        raise AssertionError(f"no {name} frame arrived")

    async def heard(self, name, seconds=QUIET_SECONDS):
        """Whether a frame with this name arrives within a short while."""
        loop = asyncio.get_running_loop()
        end = loop.time() + seconds
        while (left := end - loop.time()) > 0:
            frame = await self.read(left)
            if frame is None:
                return False
            if frame["t"] == name:
                return True
        return False

    async def is_closed(self):
        while await self.read() is not None:
            pass
        return self.socket.closed


class ServerCase(unittest.IsolatedAsyncioTestCase):
    """A running server for each test; SETTINGS overrides the shipped template."""

    SETTINGS = {}
    PLUGINS = None

    async def asyncSetUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.folders = temporary_folders(Path(self.temp.name), self.PLUGINS)
        self.prepare_files()
        self.app = build(self.settings(), self.folders)
        self.state = self.app[STATE]
        self.rules = self.state.contract
        self.server = PlainServer(self.app)
        await self.server.start_server()
        self.clients = []

    async def asyncTearDown(self):
        for client in self.clients:
            await client.close()
        await self.server.close()
        self.temp.cleanup()

    def prepare_files(self):
        """Tests put files into the temporary folders here, before the server starts."""

    def settings(self):
        settings = config.load(self.folders.config)
        settings.update(origins=[ORIGIN], argon2=CHEAP_HASH)
        settings["rate_limits"]["registrations_per_ip"] = MANY_REGISTRATIONS
        settings.update(self.SETTINGS)
        return settings

    def client(self, **headers):
        client = TestClient(self.server, headers={"Origin": ORIGIN, **headers})
        self.clients.append(client)
        return client

    async def post(self, client, path, body, status=200):
        """Posts JSON and returns the reply's data; a 200 must match the contract."""
        response = await client.post(path, json=body)
        self.assertEqual(response.status, status, await response.text())
        data = await response.json()
        if status == 200:
            self.rules.check_reply(f"POST {path}", data)
        return data

    async def get(self, client, path, status=200):
        response = await client.get(path)
        self.assertEqual(response.status, status, await response.text())
        data = await response.json()
        if status == 200:
            self.rules.check_reply(f"GET {path}", data)
        return data

    def carrying(self, token, **headers):
        """A client that presents this session token."""
        return self.client(Cookie=f"{session.COOKIE}={token}", **headers)

    def holder(self, name):
        """A client holding a session the server started for the named account without a sign-in."""
        account = self.state.accounts.by_name(name)
        return self.carrying(self.state.sessions.start(account["id"]))

    def token_of(self, client):
        """The session token a signed-in client holds."""
        cookies = client.session.cookie_jar.filter_cookies(client.make_url("/"))
        return cookies[session.COOKIE].value

    def rescan_flags(self):
        """Moves the flag index's clock past its wait, so its next use looks at the folder."""
        flags = self.state.flags
        later = flags.clock() + RESCAN_SECONDS
        flags.clock = lambda: later

    async def register(self, name, **headers):
        """A signed-in client for a new account, with its recovery codes."""
        client = self.client(**headers)
        data = await self.post(client, "/api/register", {"name": name, "password": PASSWORD})
        return client, data["recovery_codes"]

    async def connect(self, client, path="/ws"):
        return Wire(await client.ws_connect(path), self.rules)

    async def join(self, name, role="player"):
        """A new account already in the world: its wire and its welcome frame."""
        client, _ = await self.register(name)
        if role != "player":
            account = self.state.accounts.by_name(name)
            self.state.accounts.set_role(account["id"], role)
        wire = await self.connect(client)
        return wire, await wire.expect("welcome")

    async def notice(self, wire):
        return (await wire.expect("notice"))["text"]

    async def command(self, wire, text):
        """Sends a chat command and returns the notice that answers it."""
        await wire.send("chat", text=text)
        return await self.notice(wire)

    async def raw_status(self, target, method="GET"):
        """The status of a request whose path is sent exactly as written."""
        reader, writer = await asyncio.open_connection(self.server.host, self.server.port)
        writer.write(f"{method} {target} HTTP/1.1\r\nHost: game.test\r\n"
                     f"Connection: close\r\n\r\n".encode())
        await writer.drain()
        status_line = await reader.readline()
        writer.close()
        return int(status_line.split()[1])
