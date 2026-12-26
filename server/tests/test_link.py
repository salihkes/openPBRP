"""Tests one socket's outgoing queue with stand-ins for the socket and its transport."""

import asyncio
import unittest

from server.net.link import Link


class FakeTransport:
    def __init__(self):
        self.aborted = False

    def abort(self):
        self.aborted = True


class FakeRequest:
    def __init__(self):
        self.transport = FakeTransport()


class FakeSocket:
    def __init__(self):
        self.sent = []
        self.closed = False

    async def send_str(self, text):
        self.sent.append(text)

    async def close(self, code):
        self.closed = True


class LinkTest(unittest.IsolatedAsyncioTestCase):
    async def test_frames_are_sent_in_order_then_closed(self):
        request, socket = FakeRequest(), FakeSocket()
        link = Link(request, socket, 4)
        for text in ("a", "b", "c"):
            link.send(text)
        link.close()
        link.send("after close")
        await link.wait_closed(1.0)
        self.assertEqual(socket.sent, ["a", "b", "c"])
        self.assertTrue(socket.closed)
        self.assertFalse(request.transport.aborted)

    async def test_full_queue_cuts_the_connection(self):
        request, socket = FakeRequest(), FakeSocket()
        link = Link(request, socket, 2)
        for text in ("a", "b", "c", "d"):
            link.send(text)
        self.assertTrue(request.transport.aborted)
        await link.wait_closed(1.0)
        self.assertEqual(socket.sent, [])

    async def test_broken_connection_ends_the_writer(self):
        request, socket = FakeRequest(), FakeSocket()

        async def broken(_text):
            raise ConnectionResetError

        socket.send_str = broken
        link = Link(request, socket, 2)
        link.send("a")
        await link.wait_closed(1.0)
        self.assertTrue(request.transport.aborted)

    async def test_close_that_never_finishes_is_cut(self):
        request, socket = FakeRequest(), FakeSocket()

        async def stuck(_text):
            await asyncio.Event().wait()

        socket.send_str = stuck
        link = Link(request, socket, 2)
        link.send("a")
        link.close()
        await link.wait_closed(0.05)
        self.assertTrue(request.transport.aborted)

if __name__ == "__main__":
    unittest.main()
