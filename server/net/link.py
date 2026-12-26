"""One socket's outgoing side: a bounded queue, so a slow client never holds anyone else up."""

import asyncio

from aiohttp import WSCloseCode


class Link:
    def __init__(self, request, socket, size):
        self.socket = socket
        self._transport = request.transport
        self._queue = asyncio.Queue(size)
        self._closing = False
        self._writer = asyncio.create_task(self._write())

    def send(self, text):
        """Queues a frame without waiting; a client too far behind is cut off."""
        if self._closing:
            return
        try:
            self._queue.put_nowait(text)
        except asyncio.QueueFull:
            self.drop()

    def close(self):
        """Closes after what is already queued has been sent."""
        if self._closing:
            return
        self._closing = True
        try:
            self._queue.put_nowait(None)
        except asyncio.QueueFull:
            self.drop()

    def drop(self):
        """Cuts the connection at once."""
        self._closing = True
        self._writer.cancel()
        if self._transport is not None:
            self._transport.abort()

    async def wait_closed(self, seconds):
        """Gives the queued frames and the close this long to go out, then cuts the connection."""
        _, late = await asyncio.wait({self._writer}, timeout=seconds)
        if late:
            self.drop()

    async def _write(self):
        try:
            while (text := await self._queue.get()) is not None:
                await self.socket.send_str(text)
            await self.socket.close(code=WSCloseCode.OK)
        except (ConnectionError, RuntimeError):
            self.drop()
