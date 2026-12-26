# One tile's two files on their way from the server.
extends RefCounted

# Holds every download until it ends, so one outlives a planet freed in the middle of it.
static var _running := {}


# Fetches both files, then hands them to the store's receive() if the store still exists.
func run(packs: Node, shas: Array, extensions: Array, store: Node, tile_key: int) -> void:
	_running[self] = true
	var receiver: WeakRef = weakref(store)
	var height_bytes: PackedByteArray = await packs.blob(shas[0], extensions[0])
	var colour_bytes: PackedByteArray = await packs.blob(shas[1], extensions[1])
	_running.erase(self)
	var alive: Node = receiver.get_ref()
	if alive != null:
		alive.receive(tile_key, height_bytes, colour_bytes)
