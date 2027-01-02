"""Files for the browser: the web build, the signed manifest, content blobs and flags."""

import re

from aiohttp import web

from server.core.state import STATE
from server.net import music

INDEX = "index.html"
MANIFEST_FILES = ("manifest.json", "manifest.sig")
BLOB_NAME = re.compile(r"[0-9a-f]{64}\.[a-z0-9]{1,8}")
FLAG_SUFFIX = ".png"
SAFE_SEGMENT = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]*")
SHORTEST_VERSION = 8
REVALIDATE = "no-cache"
FOREVER = "public, max-age=31536000, immutable"
BINARY = "application/octet-stream"
CONTENT_TYPES = {
    ".html": "text/html; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".json": "application/json",
    ".wasm": "application/wasm",
    ".pck": BINARY,
    ".png": "image/png",
    ".webp": "image/webp",
    ".jpg": "image/jpeg",
    ".svg": "image/svg+xml",
    ".ico": "image/x-icon",
    ".webmanifest": "application/manifest+json",
    ".sig": "text/plain; charset=utf-8",
    ".mp3": "audio/mpeg",
}


def content_routes():
    """What every server of the site offers the game: its manifest, content, flags and song."""
    return [
        web.get("/assets/blobs/{name}", blob),
        web.get("/assets/flags/{name}", flag),
        web.get(f"/assets/{music.FILE}", song),
        web.get("/assets/{name}", manifest),
    ]


def page_routes():
    return [
        web.get("/", index),
        web.get("/{path:.+}", web_file),
    ]


def _file(path, caching):
    """A file reply with our own content type; aiohttp adds the ETag and compressed siblings."""
    headers = {
        "Content-Type": CONTENT_TYPES.get(path.suffix.lower(), BINARY),
        "Cache-Control": caching,
    }
    return web.FileResponse(path, headers=headers)


def _inside(root, relative):
    """The real file `relative` names under `root`, or None; nothing outside can be named."""
    parts = relative.split("/")
    if not all(SAFE_SEGMENT.fullmatch(part) for part in parts):
        return None
    try:
        path = root.joinpath(*parts).resolve(strict=True)
        inside = path.is_relative_to(root.resolve(strict=True))
    except OSError:
        return None
    return path if inside and path.is_file() else None


async def to_front_page(_request):
    raise web.HTTPFound(location="/")


async def index(request):
    path = _inside(request.app[STATE].folders.web, INDEX)
    if path is None:
        return web.Response(status=503, text="The web build is not installed.")
    return _file(path, REVALIDATE)


async def web_file(request):
    path = _inside(request.app[STATE].folders.web, request.match_info["path"])
    if path is None:
        raise web.HTTPNotFound()
    return _file(path, REVALIDATE)


async def manifest(request):
    name = request.match_info["name"]
    path = _inside(request.app[STATE].folders.assets, name) if name in MANIFEST_FILES else None
    if path is None:
        raise web.HTTPNotFound()
    return _file(path, REVALIDATE)


async def blob(request):
    name = request.match_info["name"]
    if not BLOB_NAME.fullmatch(name):
        raise web.HTTPNotFound()
    state = request.app[STATE]
    path = _inside(state.blobs, name) or _inside(state.received.folder, name)
    if path is None:
        raise web.HTTPNotFound()
    return _file(path, FOREVER)


async def flag(request):
    name = request.match_info["name"]
    found = request.app[STATE].flags.file(name.removesuffix(FLAG_SUFFIX))
    if found is None or not name.endswith(FLAG_SUFFIX):
        raise web.HTTPNotFound()
    path, sha = found
    return _file(path, _caching_of(request, sha))


async def song(request):
    state = request.app[STATE]
    if not state.music:
        raise web.HTTPNotFound()
    return _file(state.folders.assets / music.FILE, _caching_of(request, state.music))


def _caching_of(request, sha):
    """A request that names the version it wants may keep the reply for good."""
    version = request.query.get("v", "")
    pinned = len(version) >= SHORTEST_VERSION and sha.startswith(version)
    return FOREVER if pinned else REVALIDATE
