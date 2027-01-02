# Every lamp of the loaded map in one texture, for the surfaces' own shaders to light by.
extends RefCounted

# The engine lights a mesh with a few of the lamps in reach of its whole box, and a view with a
# few of those in sight. Here a point is lit by every lamp in reach of it: lamps.gdshaderinc.
const Services := preload("res://src/core/services.gd")
const Budget := preload("res://src/core/frame_budget.gd")
const Pool := preload("res://src/planet/lamp_pool.gd")
const WebGuest := preload("res://src/sky/web_guest.gd")
const PARAMETER := &"lamp_data"
# The scene to the planet's frame, for every shader at once: a planet may move each frame.
const PLACE := &"lamps_from_scene"
# How many lamps the texture holds, the side of a cell in metres, and whether lamps fade.
const ABOUT := &"lamps_about"
const DEFINE := "#define PLANET_LAMPS_ON\n"
const SHADER_TYPE := "shader_type spatial;"
# What a server's lighting says of its lamps: "every" when each is to light all it reaches from
# however far it is seen, "near" when each fades out far from the viewer as the map has it.
const LIGHTING := "lighting"
const ASKED := "lamps"
const OFF := 0
const EVERY := 1
const NEAR := 2
const MODES := {"every": EVERY, "near": NEAR}
# The player's setting that lights lamps only near them, where every lamp is asked for.
const PLAYERS_CHOICE := "lamps_near"
# The texture: rows of lamps, then the cells of space, then each cell's list of lamps.
const WIDTH := 256
const LAMP_ROWS := 128
const CELL_ROWS := 256
const LIST_ROWS := 512
const ROWS := LAMP_ROWS + CELL_ROWS + LIST_ROWS
const FIRST_LAMP := WIDTH
const LAMP_TEXELS := 3
const MOST_LAMPS := (LAMP_ROWS * WIDTH - FIRST_LAMP) / LAMP_TEXELS
const CELL := 8.0
const BIAS := 512
const SLOTS := CELL_ROWS * WIDTH
const MOST_PROBES := 32
const SMALLEST_LIST := 4
const LIST_ROOM := LIST_ROWS * WIDTH * 4
# Lists keep their lamps in one order whatever order the pieces came in.
const ORDER := Vector3(0.7548776662, 0.5698402910, 0.3247179572)
const LATEST_UPLOAD_MSEC := 250
const ALL_LAYERS := 0xFFFFF
const FOREVER := 1.0e30

## For tests and tools: EVERY or NEAR lights by the texture so, -1 leaves the lamps to the
## engine, and 0 asks the server's own data.
static var forced := 0

static var _data := PackedFloat32Array()
static var _image: Image
static var _texture: ImageTexture
static var _count := 0
static var _order := PackedFloat32Array()
static var _reach := PackedFloat32Array()
# Cell -> its slot; cell -> its lamps in order; cell -> [first entry, room].
static var _slots := {}
static var _lists := {}
static var _blocks := {}
static var _taken_slots := {}
static var _spare := {}
static var _list_end := 0
# A piece's instance id -> its lamps.
static var _pieces := {}
static var _lit := {}
# Every lamp as it was made: [colour, energy, attenuation, specular, whether it fades, where
# the fade begins, how long it is].
static var _made := []
static var _pool := Pool.new()
static var _taking := 0
# Counts the worlds: a lamp still on its way into the cells of a world left is dropped.
static var _world := 0
static var _dirty_since := -1
static var _fades := false


# Whether the lamps light by the texture here: a server's own data says so, and one that says
# nothing leaves its lamps to the engine.
static func is_on() -> bool:
	return mode() != OFF


# Whether the server itself asks for every lamp, whatever the player has chosen.
static func asks_every() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var packs := tree.root.get_node_or_null(Services.PACKS) if tree != null else null
	if forced != 0 or packs == null or not packs.has_method("catalog"):
		return forced == EVERY
	var lighting: Variant = packs.catalog().get(LIGHTING)
	return lighting is Dictionary and lighting.get(ASKED) == "every"


static func mode() -> int:
	if forced != 0:
		return maxi(forced, OFF)
	var tree := Engine.get_main_loop() as SceneTree
	var packs := tree.root.get_node_or_null(Services.PACKS) if tree != null else null
	if packs == null or not packs.has_method("catalog"):
		return OFF
	var lighting: Variant = packs.catalog().get(LIGHTING)
	var asked: int = MODES.get(lighting.get(ASKED), OFF) if lighting is Dictionary else OFF
	# The player's own relief for a weak device: lamps far from them fade as the map has it.
	var settings := tree.root.get_node_or_null(Services.SETTINGS)
	if asked == EVERY and settings != null and settings.value(PLAYERS_CHOICE) == true:
		return NEAR
	return asked


# The shader a lit surface uses: itself, or with the lamps' light where every lamp is asked for.
static func lit(shader: Shader) -> Shader:
	if not is_on():
		return shader
	if not _lit.has(shader):
		texture()
		var made := Shader.new()
		made.code = shader.code.replace(SHADER_TYPE, SHADER_TYPE + "\n" + DEFINE)
		_lit[shader] = made
	return _lit[shader]


static func tell(material: ShaderMaterial) -> void:
	if is_on():
		material.set_shader_parameter(PARAMETER, texture())


# The texture, made with the value every lamp-lit shader reads beside it.
static func texture() -> ImageTexture:
	if _texture == null:
		_data.resize(WIDTH * ROWS * 4)
		_image = Image.create_from_data(WIDTH, ROWS, false, Image.FORMAT_RGBAF,
			_data.to_byte_array())
		_texture = ImageTexture.create_from_image(_image)
		RenderingServer.global_shader_parameter_add(PLACE,
			RenderingServer.GLOBAL_VAR_TYPE_TRANSFORM, Transform3D.IDENTITY)
		RenderingServer.global_shader_parameter_add(ABOUT,
			RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.0, CELL, 0.0, 0.0))
	return _texture


# Takes the lamps under a node of the planet's frame: they leave the engine's lights for the
# texture. home is the node whose own space is the planet's frame, in the planet's metres.
static func take(root: Node3D, home: Node3D) -> void:
	if not is_on():
		return
	texture()
	var lamps := PackedInt32Array()
	for light: Node in root.find_children("*", "OmniLight3D", true, false):
		var lamp := light as OmniLight3D
		if not _is_plain(lamp, root):
			continue
		if _count >= MOST_LAMPS:
			push_warning("more lamps than the lamp texture holds: the rest stay the engine's")
			break
		lamps.append(_add(lamp, _within(lamp, home)))
		lamp.visible = false
	_pool.home = home
	if lamps.is_empty():
		return
	_pieces[root.get_instance_id()] = lamps
	show(root, root.is_visible_in_tree())
	var world := _world
	_taking += 1
	for lamp in lamps:
		await Budget.rest_if_spent()
		if world != _world:
			return
		_reach_cells(lamp)
	_taking -= 1
	_mark()


# Lights a taken node's lamps or puts them out, as the node is shown or hidden.
static func show(root: Node, is_shown: bool) -> void:
	var lamps: PackedInt32Array = _pieces.get(root.get_instance_id(), PackedInt32Array())
	for lamp in lamps:
		var reach := _reach[lamp] if is_shown else 0.0
		if _data[(FIRST_LAMP + lamp * LAMP_TEXELS) * 4 + 3] != reach:
			_data[(FIRST_LAMP + lamp * LAMP_TEXELS) * 4 + 3] = reach
			_mark()


# Tells the shaders where the planet's frame is in the scene, and sends what has changed.
static func place(planet_from_scene: Transform3D) -> void:
	if _texture == null:
		return
	RenderingServer.global_shader_parameter_set(PLACE, planet_from_scene)
	var fades := mode() == NEAR
	if fades != _fades:
		# The player has chosen otherwise: the shaders are told, the visitors' lights made anew.
		_fades = fades
		_pool.put_out()
		_mark()
	_pool.light(fades)
	var now := Time.get_ticks_msec()
	if _dirty_since >= 0 and (_taking == 0 or now - _dirty_since > LATEST_UPLOAD_MSEC):
		_dirty_since = -1
		RenderingServer.global_shader_parameter_set(ABOUT,
			Vector4(_count, CELL, 1.0 if fades else 0.0, 0.0))
		_image.set_data(WIDTH, ROWS, false, Image.FORMAT_RGBAF, _data.to_byte_array())
		_texture.update(_image)


# Forgets every lamp, for another world.
static func clear() -> void:
	_world += 1
	_taking = 0
	_count = 0
	_order.clear()
	_reach.clear()
	_made.clear()
	_pool.clear()
	for kept: Dictionary in [_slots, _lists, _blocks, _taken_slots, _spare, _pieces]:
		kept.clear()
	_list_end = 0
	if _texture != null:
		_data.fill(0.0)
		_mark()


static func count() -> int:
	return _count


# The texture's numbers as they stand, sent or not.
static func data() -> PackedFloat32Array:
	return _data


## Lights a thing drawn by another game's shaders, which the texture cannot, with engine lights
## at the lamps nearest it. radius is its reach in metres. Ask again when its meshes change.
static func follow(body: Node3D, radius: float) -> void:
	WebGuest.dress(body)
	if is_on():
		_pool.follow(body, radius)


static func forget(body: Node3D) -> void:
	_pool.forget(body)


# The lamps that reach a ball about a point of the planet's frame and are lit, nearest first:
# [nearness, order, index] each.
static func near(at: Vector3, radius: float) -> Array:
	var found := {}
	var low := Vector3i(((at - Vector3.ONE * radius) / CELL).floor())
	var high := Vector3i(((at + Vector3.ONE * radius) / CELL).floor())
	var span := high - low + Vector3i.ONE
	var listed := PackedInt32Array()
	for i in span.x * span.y * span.z:
		@warning_ignore("integer_division")
		var cell := low + Vector3i(i % span.x, i / span.x % span.y, i / (span.x * span.y))
		listed.append_array(_lists.get(cell + Vector3i.ONE * BIAS, PackedInt32Array()))
	for lamp in listed:
		var start := (FIRST_LAMP + lamp * LAMP_TEXELS) * 4
		var away := at.distance_to(Vector3(_data[start], _data[start + 1], _data[start + 2]))
		if _data[start + 3] > 0.0 and away < _data[start + 3] + radius:
			found[lamp] = [away, _order[lamp], lamp]
	var lamps := found.values()
	lamps.sort()
	return lamps


# A lamp as an engine light would be made of it: its place in the planet's frame, its reach,
# then what _made holds of it.
static func made(lamp: int) -> Array:
	var start := (FIRST_LAMP + lamp * LAMP_TEXELS) * 4
	var at := Vector3(_data[start], _data[start + 1], _data[start + 2])
	return [at, _reach[lamp]] + _made[lamp]


static func _mark() -> void:
	if _dirty_since < 0:
		_dirty_since = Time.get_ticks_msec()


# Whether a light is one the texture can stand in for: a bare lamp, shown with its piece.
static func _is_plain(lamp: OmniLight3D, root: Node) -> bool:
	var above: Node = lamp
	while above != root:
		if above is Node3D and not (above as Node3D).visible:
			return false
		above = above.get_parent()
	return not (lamp.shadow_enabled or lamp.light_negative or lamp.light_size > 0.0
		or lamp.light_projector != null or lamp.editor_only
		or lamp.light_cull_mask & ALL_LAYERS != ALL_LAYERS)


# Writes a lamp into the table, not yet lit; its index.
static func _add(lamp: OmniLight3D, at: Vector3) -> int:
	var index := _count
	_count += 1
	var light := lamp.light_color.srgb_to_linear() * lamp.light_energy * PI
	var start := (FIRST_LAMP + index * LAMP_TEXELS) * 4
	var fades := lamp.distance_fade_enabled
	# The engine shines a light's specular light twice its setting. Then where the lamp begins
	# to fade from the viewer, and over how far, for where lamps are lit near the viewer only.
	var values := [at.x, at.y, at.z, 0.0, light.r, light.g, light.b, lamp.omni_attenuation,
		lamp.light_specular * 2.0, lamp.distance_fade_begin if fades else FOREVER,
		lamp.distance_fade_length if fades else 1.0, 0.0]
	for i in values.size():
		_data[start + i] = values[i]
	_order.append(at.dot(ORDER))
	_reach.append(lamp.omni_range)
	_made.append([lamp.light_color, lamp.light_energy, lamp.omni_attenuation, lamp.light_specular,
		fades, lamp.distance_fade_begin, lamp.distance_fade_length])
	return index


# Lists a lamp in every cell its light reaches.
static func _reach_cells(lamp: int) -> void:
	var start := (FIRST_LAMP + lamp * LAMP_TEXELS) * 4
	var at := Vector3(_data[start], _data[start + 1], _data[start + 2])
	var reach := _reach[lamp]
	var low := Vector3i(((at - Vector3.ONE * reach) / CELL).floor())
	var high := Vector3i(((at + Vector3.ONE * reach) / CELL).floor())
	var span := high - low + Vector3i.ONE
	for i in span.x * span.y * span.z:
		@warning_ignore("integer_division")
		var cell := low + Vector3i(i % span.x, i / span.x % span.y, i / (span.x * span.y))
		var corner := Vector3(cell) * CELL
		var nearest := at.clamp(corner, corner + Vector3.ONE * CELL)
		if nearest.distance_squared_to(at) <= reach * reach:
			_add_to_cell(cell + Vector3i.ONE * BIAS, lamp)


static func _add_to_cell(cell: Vector3i, lamp: int) -> void:
	var list: PackedInt32Array = _lists.get(cell, PackedInt32Array())
	var at := list.size()
	while at > 0 and _order[list[at - 1]] > _order[lamp]:
		at -= 1
	list.insert(at, lamp)
	_lists[cell] = list
	var block: Array = _blocks.get(cell, [0, 0])
	if list.size() > block[1]:
		block = _larger_block(block, list.size())
		_blocks[cell] = block
		at = 0
	for i in range(at, list.size()):
		_data[(LAMP_ROWS + CELL_ROWS) * WIDTH * 4 + block[0] + i] = list[i]
	var slot := _slot_of(cell) * 4 + LAMP_ROWS * WIDTH * 4
	_data[slot] = cell.x + cell.y * 1024
	_data[slot + 1] = cell.z
	_data[slot + 2] = block[0]
	_data[slot + 3] = list.size()


# Room for a longer list: a spare block of twice the size, or new room at the end.
static func _larger_block(old: Array, needed: int) -> Array:
	var room := maxi(SMALLEST_LIST, old[1])
	while room < needed:
		room *= 2
	if old[1] > 0:
		_spare.get_or_add(old[1], []).append(old[0])
	var spare: Array = _spare.get(room, [])
	if not spare.is_empty():
		return [spare.pop_back(), room]
	if _list_end + room > LIST_ROOM:
		push_error("the lamp texture has no room for another list")
		return old
	_list_end += room
	return [_list_end - room, room]


# The cell's place in the table of cells, found as the shader finds it.
static func _slot_of(cell: Vector3i) -> int:
	if _slots.has(cell):
		return _slots[cell]
	var slot := (cell.x * 73856093 ^ cell.y * 19349663 ^ cell.z * 83492791) & (SLOTS - 1)
	var probes := 0
	while _taken_slots.has(slot):
		slot = (slot + 1) & (SLOTS - 1)
		probes += 1
	if probes >= MOST_PROBES:
		push_error("a lamp cell lies past where the shader looks for it")
	_taken_slots[slot] = true
	_slots[cell] = slot
	return slot


# Where a node stands in the space of one of its ancestors.
static func _within(node: Node3D, home: Node3D) -> Vector3:
	var within := Transform3D.IDENTITY
	var at: Node = node
	while at != home and at is Node3D:
		within = (at as Node3D).transform * within
		at = at.get_parent()
	return within.origin
