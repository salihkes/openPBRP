# Everyone on the globe as the map marks them, read from the game session.
extends RefCounted

const MAX_NAME := 32
const OWN_NAME := "You"


# Each player's direction in the planet's own frame, name, and whether it is this player.
# you is where this player stands, marked even when the session does not list them.
static func listed(game: Node, you: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var me: Variant = game.get("me") if game != null else null
	var mine: Variant = me.get("id") if me is Dictionary else null
	var everyone: Variant = game.get("players") if game != null else null
	if not everyone is Dictionary:
		everyone = {}
	for id: Variant in everyone:
		var player: Variant = everyone[id]
		if player is Dictionary and player.get("p") is Vector3:
			out.append(_entry(player, mine != null and id == mine))
	if not out.any(_is_you) and you != Vector3.ZERO:
		out.append({"direction": you, "name": OWN_NAME, "you": true})
	return out


static func _entry(player: Dictionary, is_me: bool) -> Dictionary:
	return {
		"direction": (player["p"] as Vector3).normalized(),
		"name": str(player.get("name", "")).left(MAX_NAME),
		"you": is_me,
	}


static func _is_you(entry: Dictionary) -> bool:
	return entry["you"]
