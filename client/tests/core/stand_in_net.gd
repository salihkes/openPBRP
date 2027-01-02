# What another game puts at /root/Net: the server's pages, here the flag list alone.
extends Node

const FLAGS := "/api/flags"
const FLAG_FILE := "res://../server/assets/flags/%s.png"
const NOT_FOUND := {"code": 404, "data": {}, "retry_after": 0}

var flags := []
var calls := []


func api(path: String) -> Dictionary:
	calls.append(path)
	await get_tree().process_frame
	if path != FLAGS:
		return NOT_FOUND
	var rows := []
	for id: String in flags:
		if FileAccess.file_exists(FLAG_FILE % id):
			var sha := FileAccess.get_sha256(FLAG_FILE % id)
			rows.append({"id": id, "label": id.capitalize(), "sha256": sha})
	return {"code": 200, "data": {"flags": rows}, "retry_after": 0}
