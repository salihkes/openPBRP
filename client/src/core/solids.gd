# Solid things the world did not build itself, given by whoever brings them: a plugin's ships.
extends RefCounted

const Services := preload("res://src/core/services.gd")
# All that is asked of decks: floors and walls that are a plan and not shapes, and what carries
# whoever stands on them. Every point given and returned is in the scene's space.
const DECKS := [
	"func carry(feet: Vector3) -> Variant  # asked once a frame, before the walker moves: where"
	+ " the decks have taken feet that stood there, or null while the walker is not on them",
	"func walk(from: Vector3, to: Vector3) -> Dictionary  # the feet, and where a step would"
	+ " take them: {} off the decks, else feet, where the step ends; floor, the point of the"
	+ " deck under them; up, the deck's unit normal; and ceiling, the point over them, if any",
]

# Another number each time what is solid has changed or moved: whoever keeps a picture of the
# solid things, as the weather keeps a map of roofs, makes it again then.
static var revision := 0

static var _given := {}


# Gives solid things under the giver's own name, in place of what that name gave before: the
# physics layers of what stops a walker, those of what only keeps rain off, and decks or null.
static func give(name: StringName, walls: int, cover := 0, decks: Object = null) -> void:
	_given[name] = {"walls": walls, "cover": cover, "decks": decks}
	revision += 1


static func take_away(name: StringName) -> void:
	if _given.erase(name):
		revision += 1


# Something given has moved, or opened, or closed.
static func mark_moved() -> void:
	revision += 1


# The physics layers of everything that stops someone walking.
static func walls() -> int:
	var layers: int = Services.world_layer
	for given: Dictionary in _given.values():
		layers |= int(given["walls"])
	return layers


# The physics layers of everything that keeps the weather off and stops a sight line.
static func cover() -> int:
	var layers := walls()
	for given: Dictionary in _given.values():
		layers |= int(given["cover"])
	return layers


# The decks given, each as DECKS describes.
static func decks() -> Array:
	var found := []
	for given: Dictionary in _given.values():
		var decks: Variant = given["decks"]
		if decks != null and is_instance_valid(decks):
			found.append(decks)
	return found
