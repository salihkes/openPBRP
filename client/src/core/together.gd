# Runs waiting calls side by side.
extends RefCounted


# What each call returned, in the order given, once the last of them has finished.
static func results(tree: SceneTree, calls: Array[Callable]) -> Array:
	var found := {}
	for place in calls.size():
		_keep(calls[place], place, found)
	while found.size() < calls.size():
		await tree.process_frame
	return range(calls.size()).map(func(place: int) -> Variant: return found[place])


static func _keep(waiting: Callable, place: int, found: Dictionary) -> void:
	found[place] = await waiting.call()
