# Plugins

A plugin's server half is a package here, `server/plugins/<id>/`, switched on by listing its id
under `plugins` in `server/config/server.json`. The id is lowercase letters, digits and
underscores, at most 32. A plugin that is listed but cannot be loaded stops the server at start.

A plugin may also have a client half: a signed code pack with the same id. Only plugins that
have one are named in `welcome.plugins`.

## messages.json

```json
{
  "types": {"note": {"str": 64, "min": 1}},
  "client": {"say": {"fields": {"text": "note"}}},
  "server": {"said": {"fields": {"by": "name", "text": "note"}}}
}
```

The notation is that of `protocol/messages.json`, whose named types may be used. `client` lists
what a player may send, `server` what the plugin sends. On the wire each is a `plugin` frame:
`{"t": "plugin", "id": "<id>", "name": "say", "data": {"text": "hi"}}`. A frame from a player
that fits no `client` message closes that player's socket.

## __init__.py

`def create(host)` returns an object with any of these members:

| Member | Called |
|---|---|
| `async def start()` | once, before anyone can join; failing here stops the server |
| `async def stop()` | once at shutdown, while the database is still open |
| `async def on_join(player)` | after the player has received `welcome` |
| `async def on_leave(player)` | when the player leaves |
| `async def on_message(player, name, data)` | for each checked `client` message |
| `def routes()` | once; returns `[(method, path, handler)]` |

One plugin's hooks and commands run one at a time, in the order things happened. A hook that
raises is logged under `plugin.<id>` and nothing else is disturbed.

A `player` offers `id`, `name`, `role` and `position` (x, y, z), to read only.

## host

| Member | Meaning |
|---|---|
| `host.id`, `host.radius` | the plugin's id; the body's radius in metres |
| `host.folder` | `server/data/plugins/<id>/`, a `pathlib` folder for the plugin's own files |
| `host.log` | a logger named `plugin.<id>` |
| `await host.send(player, name, data)` | one `server` message to one player |
| `await host.broadcast(name, data, skip=None)` | to every player but `skip`; never to observers |
| `host.players()` | the players present |
| `host.allows(player, role)` | whether the player is `role` or higher: player, builder, mod, admin |
| `host.audit(actor_name, action, detail)` | a line in the audit log, as `<id>.<action>` |
| `host.command(name, minimum_role, handler, usage)` | adds the chat command `/name` |

`send` and `broadcast` raise a `ValueError` when the data does not fit the plugin's own `server`
message or the frame would exceed `limits.plugin_frame_bytes`. A command's handler is
`async def handler(player, arguments) -> str`; the text it returns reaches the caller as a notice.

## Pages

A route `("GET", "/notes", handler)` is served at `/api/plugin/<id>/notes` to signed-in accounts
only; `POST` also needs the site's own Origin and a JSON object as its body. The handler is
`async def handler(call)` where `call` has `name`, `role`, `method`, `path`, `query` and `body`.
It returns a JSON object, or `(status, object)`.
