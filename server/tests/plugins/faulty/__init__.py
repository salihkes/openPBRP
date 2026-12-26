"""A plugin only the tests use: every hook it has raises."""


def create(_host):
    return Faulty()


class Faulty:
    async def on_join(self, _player):
        raise RuntimeError("deliberate failure")

    async def on_leave(self, _player):
        raise RuntimeError("deliberate failure")

    async def on_message(self, _player, _name, _data):
        raise RuntimeError("deliberate failure")

    async def stop(self):
        raise RuntimeError("deliberate failure")
