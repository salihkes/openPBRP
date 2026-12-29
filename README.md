# OpenPBRP

Open Polandball Roleplay: a countryball hangout on a small round Earth, played in a browser.
Chatting is the point.

- **Client:** Godot 4.9 (built with 4.9-dev1), exported for the web only: GL Compatibility, no
  threads, WebXR for VR.
- **Server:** Python with aiohttp, one port, behind a reverse proxy that provides HTTPS.
- **Content:** the map, the countryball, wearables, sounds, fonts for other scripts, sky data and
  VR models are downloaded from the server when the game needs them. The client itself holds
  only code, interface art and one font.

## Layout

```
client/            Godot project
  src/<module>/    code: core, net, packs, plugins, world, planet, sky, water, weather, galaxy,
                   character, sound, ui, xr
  assets/          interface art and the font that ship inside the client
  content/<pack>/  downloaded content, one folder per pack: data only, no scripts
  plugins/<id>/    a plugin's client half, downloaded as a signed code pack
  addons/          the Planet dock for the editor
  data/            identity (personal, from identity.example.json) and the manifest's public key
  tools/           pack builder and bake scripts
  tests/<module>/  tests; tests/support/ holds what they share
server/            the game server; config/ and data/ are personal and stay out of git
  plugins/<id>/    a plugin's server half
protocol/          messages.json, the contract both sides are held to
web/shell/         the page around the game; web/play/ is the built client
tools/             run/ build/ bake/ deploy/ dev/
docs/              the coding style and the kernel style it applies
```

## Running it locally

```sh
uv venv --python 3.12 .venv
uv pip install --python .venv/bin/python -r server/requirements.txt
.venv/bin/python tools/bake/earth_tiles.py   # once: the Earth's tiles, from tools/bake/sources
tools/build/all.sh                           # content packs, their signature, the web client
tools/run/server.sh                          # http://127.0.0.1:2053
```

Open http://127.0.0.1:2053 and create an account. To run the client from the Godot editor instead,
start the server and press Play: the editor reads `client/content/` straight from disk.

Godot is taken from `$GODOT`, otherwise `/Applications/Godot 4.9 dev1.app`. The web export needs
the matching web export templates. The bakers and the browser checks also need `numpy`, `pillow`
and `playwright` in the environment.

## Editing the map

Open `client/content/earth/earth.tscn` in the editor. The Earth appears as a preview. Drop any
scene under `Placements`: it is seated on the ground and, with the metadata `curve` set, bent
around the planet. Scenes are always saved flat. `client/content/earth/README.txt` has the details.
`client/tests/planet/preview.tscn` flies around the map with no server.

Rebuild with `tools/build/packs.sh`; players download only the packs whose content changed.

A server can use another map: put it in `client/content/<name>/` with a scene `<name>.tscn`, build
the packs, and set `body` to that name, with a matching `spawn`, in `server/config/server.json`.

### Several servers on one site

Copy `server/config/servers.example.json` to `servers.json` to offer more than one server. Players
then choose one before they sign in. Accounts, bans and limits are shared; each server has its own
players, map, looks and positions. The first entry is the main server and is set up by
`server.json`. Every further one has:

| Key | What it says |
| --- | --- |
| `id` | lowercase letters, digits and underscores; it starts the server's addresses |
| `title`, `description` | what the list of servers shows |
| `settings` | its own `body`, `radius`, `spawn`, `locations`, `pads`, `capacity`, `default_flag` and `plugins` |
| `shared` | which packs besides its map it offers, `*` allowed; left out, all of them |
| `exclude` | files in its map's folder that stay out of the pack, `*` allowed |

Its own files go in `server/assets/worlds/<id>/`: `flags/`, optionally `loading.mp3`, a song
played from sign-in until the world is ready, and optionally `morphs.json`, which turns its flags
into drawn balls: `{"<flag>": {"label": "...", "shape": "ball", "eyes": true, "paper": false}}`.
The main server may have the same `loading.mp3` and `morphs.json` in `server/assets/`.

### Places to go to

`locations` lists places players may go to, each written like `spawn` with an `id` and a `title`.
The first one takes the place of `spawn`, the home button becomes a list of them, and `/home <id>`
goes to one. Left empty, the home button goes home.

`pads` act on whoever steps on them. Each has a `latitude`, `longitude`, `altitude` and `size`
(metres east to west and north to south), and either `to`, a place written like `spawn`, or
`opens`, which is `inventory` or `help`.

### Towns too heavy to send at once

A scene with millions of triangles does not belong under `Placements`: every player would download
all of it before seeing anything. Bake it into districts instead:

```sh
tools/bake/districts.sh tools/bake/sources/<map>/districts.json
```

The table names the Godot project that holds the scenes (`project`), the map they stand on (`map`)
and each scene with the transform it has on the planet. A `building` is split by sight lines into
what shows from outside and what does not; `open` ground (streets, gardens, a road) is cut into
square cells of `cell` metres. Each becomes a district with five kinds of piece, fetched as a player
comes within the `reach` of each (metres from the district's box, overridable in the table):

| Piece | What it holds | Reach |
| --- | --- | ---: |
| outline | a few thousand coloured triangles, kept in the map's own pack | 600 |
| mid | the outside, simplified, with colour textures only | 110 |
| solid | what the player stands on and walks into | 60 |
| near | the outside in full | 32 |
| rooms | the inside in full with its lights, room by room | 12 |

`"rooms": false` on a building leaves its inside out. `"loose": ["Tree"]` names words in mesh
names whose geometry (leaves, twigs) is thinned to an eighth in the mid piece rather than
simplified, which does little for it. The bake writes `districts.json` beside the
map's scene and one pack folder per group of pieces, named `<map>_...`; the map's scene needs a
node with `src/planet/districts.gd` to stream them. Baking again replaces what the last bake made.
The bake needs `numpy` and `meshoptimizer` in the environment and a C++ compiler.

A tunnel is a sixth kind of piece, `ground`, which no script here makes. Its scene holds the rock
as meshes in the planet's own coordinates, with the ground's colour in the vertex colours, and has
a `zone` in its metadata: the direction of its middle and the cosine of its angular radius. The
rock takes the place of the ground's tiles in that zone, on a planet with `has_volumes` set.

Packs hold these pieces uncompressed. `tools/build/packs.sh` writes a brotli copy beside every
pack (it needs `brotli` in the environment) and the server sends that copy to browsers, which is
about a third of the size.

## Flags, wearables and sounds

None of these are in the repository: each server supplies its own. Without them the game runs
with plain countryballs, no wearables and no sound.

- **Flags:** drop PNG files into `server/assets/flags/`. The server picks them up while running.
  Both the two-panel layout and plain rectangular flags work.
- Each **wearable** in `client/content/catalog.json` names its pack, scene, slot and fit.
  Items whose pack folder is missing are left out of the inventory.
  Use `wrap` for clothing that follows the skin and `seat` for rigid items. Hats with hanging
  ornaments can set `brim` to the name of the mesh that rests on the head.
- **Sounds:** put the files in `client/content/sounds/`. `sounds.json` there says which file
  each event plays and how loud.
  `client/tests/sound/audition.tscn` plays every event and its alternatives.

The wearable models are made by the scripts in `client/tools/`. To bake a collection and see it
fitted to every shape in `output/character/`, set `GODOT` to the editor executable and run the
commands below.
Omit `-- court_crowns` to process every collection.

```sh
"$GODOT" --headless --path client --script res://tools/bake_wearables.gd -- court_crowns
"$GODOT" --resolution 1800x900 --path client --script res://tests/character/render_fits.gd -- court_crowns
tools/build/packs.sh
```

## Plugins

A plugin has a server half in `server/plugins/<id>/` and may have a client half in
`client/plugins/<id>/`. None runs unless its id is listed under `plugins` in
`server/config/server.json`; `server/plugins/README.md` describes what a plugin may do. The
building tools (`build`) are the first one.

## Security in short

- Accounts only. Passwords are hashed with Argon2id; the session is an HttpOnly cookie the game
  code never sees.
- The page talks only to the site it was loaded from. The server checks the Origin of every
  state-changing request and socket.
- Every message and request body is validated against `protocol/messages.json` before use.
- The list of content packs is signed. The client checks the signature, each pack's SHA-256, and
  refuses any data pack that holds a script or a file outside its own folder.
- The signing key (`server/config/manifest_key.pem`) stays on the build machine.

## Moderation

```sh
.venv/bin/python -m server.admin role NAME mod      # or builder, admin, player
.venv/bin/python -m server.admin ban NAME --hours 24 --reason "..."
.venv/bin/python -m server.admin password NAME      # prints new recovery codes
```

In the game, mods and admins have `/kick`, `/mute`, `/ban`, `/unban`, `/tp` and `/announce`.

## Checks

```sh
tools/dev/lint.sh                          # gdlint, ruff and the style report: all must be empty
tools/dev/check.sh                         # server tests and client tests that need no window
.venv/bin/python tools/dev/web_check.py    # drives the built client in Chrome against the server
.venv/bin/python tools/dev/web_pair.py     # two players in two browsers
tools/dev/vr_check.sh                      # the web build with an emulated headset
```

Tests of wearables, flags and sounds are skipped, and say so, in a copy that has none.

The code follows [docs/CODING_STYLE.md](docs/CODING_STYLE.md).

## Deploying

`tools/deploy/bundle.sh` packs the server, its assets and the built client. `tools/deploy/windows/`
holds the scheduled tasks, the supervisor, the nightly database backup and a site block for
Caddy. On the server set `origins` to the public https address and `secure_cookies` to true in
`server/config/server.json`.

The Windows scripts run the server as SYSTEM from the folder they are installed in. Windows lets
every local user write to a new folder under `C:\`, and whoever can write there can run code as
SYSTEM, so use them only on a machine where you are the only user, or first restrict the folder
to Administrators and SYSTEM.

## Licence

Code: GNU Affero General Public License, version 3 or later ([LICENSE](LICENSE)). The project's
own art, models and sounds: Creative Commons Attribution-ShareAlike 4.0
([LICENSE-ASSETS](LICENSE-ASSETS)). Everything from other people is listed in
[CREDITS.md](CREDITS.md) with its own licence.
