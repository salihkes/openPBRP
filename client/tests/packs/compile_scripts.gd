# Loads every script under res://src and res://plugins and fails when one does not compile.
extends SceneTree

const FOLDERS := ["res://src", "res://plugins"]
const SCRIPT := "gd"


func _initialize() -> void:
	_compile.call_deferred()


func _compile() -> void:
	await process_frame
	var broken := _scripts().filter(func(path: String) -> bool:
		var script := load(path) as GDScript
		return script == null or not script.can_instantiate())
	print("%d scripts, broken: %s" % [_scripts().size(), broken])
	quit(0 if broken.is_empty() else 1)


func _scripts() -> Array:
	var found := []
	for folder: String in FOLDERS:
		found.append_array(_walk(folder))
	return found


func _walk(folder: String) -> Array:
	var found := []
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() == SCRIPT:
			found.append(folder.path_join(file))
	for inner in DirAccess.get_directories_at(folder):
		found.append_array(_walk(folder.path_join(inner)))
	return found
