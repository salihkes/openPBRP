# Shows the text of Label3D nodes as the web shows it, where light stays linear.
extends RefCounted

const WebFrame := preload("res://src/sky/web_frame.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")

# The labels kept, as weak references, and the shader for each way a label can be drawn.
static var _labels: Array[WeakRef] = []
static var _is_watching := false


# A label draws with standard materials of its own, which it makes anew whenever its text or
# colour changes. From now on each is given the shader web_surface.gd makes for its like.
static func dress(label: Label3D) -> void:
	if not WebFrame.is_needed():
		return
	_labels.append(weakref(label))
	if not _is_watching:
		_is_watching = true
		RenderingServer.frame_pre_draw.connect(_dress_all)


# Before each frame is drawn, once every label has made the materials it will be drawn with.
static func _dress_all() -> void:
	var kept: Array[WeakRef] = []
	for entry in _labels:
		var label := entry.get_ref() as Label3D
		if label == null:
			continue
		kept.append(entry)
		if label.is_visible_in_tree():
			_dress_surfaces(label)
	_labels = kept


static func _dress_surfaces(label: Label3D) -> void:
	var mesh := label.get_base()
	var shader: Shader = null
	for surface in RenderingServer.mesh_get_surface_count(mesh):
		var material := RenderingServer.mesh_surface_get_material(mesh, surface)
		if RenderingServer.material_get_param(material, WebFrame.PARAMETER) != null:
			continue
		if shader == null:
			shader = WebSurface.shader_of(_like(label))
		if shader == null:
			return
		RenderingServer.material_set_shader(material, shader.get_rid())
		RenderingServer.material_set_param(
			material, WebFrame.PARAMETER, WebFrame.texture().get_rid())


# The standard material a label draws its text with, as the engine sets one up.
static func _like(label: Label3D) -> StandardMaterial3D:
	var like := StandardMaterial3D.new()
	like.shading_mode = (BaseMaterial3D.SHADING_MODE_PER_PIXEL if label.shaded
		else BaseMaterial3D.SHADING_MODE_UNSHADED)
	like.transparency = [
		BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,
		BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS,
		BaseMaterial3D.TRANSPARENCY_ALPHA_HASH][label.alpha_cut]
	like.cull_mode = (BaseMaterial3D.CULL_DISABLED if label.double_sided
		else BaseMaterial3D.CULL_BACK)
	like.vertex_color_use_as_albedo = true
	like.no_depth_test = label.no_depth_test
	like.fixed_size = label.fixed_size
	like.alpha_antialiasing_mode = label.alpha_antialiasing_mode
	like.texture_filter = label.texture_filter
	like.texture_repeat = false
	like.billboard_mode = label.billboard
	like.billboard_keep_scale = label.billboard != BaseMaterial3D.BILLBOARD_DISABLED
	return like
