# Test data: parts and changes as the server would send them.
extends RefCounted

const RADIUS := 637.494
const LIGHT_OFF := {
	"kind": "none", "range": 1.6, "brightness": 1.0, "color": [255, 255, 255], "angle": 90.0,
	"face": 0,
}


static func part(id: int, changes := {}) -> Dictionary:
	var described := {
		"id": id,
		"owner": "Maker",
		"shape": "block",
		"p": [0.0, 0.0, RADIUS + 2.0],
		"q": [0.0, 0.0, 0.0, 1.0],
		"size": [0.8, 0.2, 0.4],
		"color": [163, 162, 165],
		"material": "plastic",
		"transparency": 0.0,
		"reflectance": 0.0,
		"collide": true,
		"light": LIGHT_OFF,
		"group": 0,
	}
	described.merge(changes, true)
	return described.duplicate(true)


static func placement(id: int, height: float) -> Dictionary:
	return {"id": id, "p": [0.0, 0.0, RADIUS + height], "q": [0.0, 0.0, 0.0, 1.0],
			"size": [1.0, 1.0, 1.0]}


static func finish(id: int, color: Array) -> Dictionary:
	return {"id": id, "color": color, "material": "neon", "transparency": 0.5,
			"reflectance": 0.25, "collide": false, "group": 7}


static func lamp(id: int, kind: String) -> Dictionary:
	var light := LIGHT_OFF.duplicate(true)
	light["kind"] = kind
	return {"id": id, "light": light}
