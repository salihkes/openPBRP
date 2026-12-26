# Reads a JSON file that holds one object.
extends RefCounted


# The object in the file, or an empty one when the file is missing or holds something else.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
