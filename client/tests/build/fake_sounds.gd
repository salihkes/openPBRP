# Stands in for the game's sound module in tests: it records what it is asked to play.
extends Node

# Every call, as [event, at].
var played := []


func play(event: String, at: Variant = null) -> void:
	played.append([event, at])


# How often an event was asked for.
func count(event: String) -> int:
	return played.filter(func(call): return call[0] == event).size()
