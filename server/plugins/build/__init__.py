"""Building tools, server half: keeps the parts builders place and tells everyone of each change."""

from .plugin import Plugin


def create(host):
    return Plugin(host)
