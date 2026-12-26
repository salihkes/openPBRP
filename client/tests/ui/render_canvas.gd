# A viewport of a given size to draw a screen into and save as a picture under output/ui.
extends SubViewport

const OUTPUT := "res://../output/ui/%s.png"
const BACKDROP := Color("6c9fd6")


func _init(wanted: Vector2i) -> void:
	size = wanted
	render_target_update_mode = UPDATE_ALWAYS
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)


# Lets what is shown settle for some frames, then saves it as output/ui/<picture>.png.
func save(picture: String, frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUTPUT % picture)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	get_texture().get_image().save_png(path)
