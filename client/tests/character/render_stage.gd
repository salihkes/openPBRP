# Shared stage for the character render scripts: round ground, sky, sun, camera and saved shots.
extends "res://tests/character/harness.gd"

const OUTPUT := "res://../output/character/"
const GRASS := Color(0.36, 0.55, 0.3)
const SKY := Color(0.45, 0.66, 0.9)
const AMBIENT := Color(0.75, 0.78, 0.85)
const GLOBE_SEGMENTS := 256
const PLAIN_BANDS := [Color.BLACK, Color(0.87, 0.0, 0.0), Color(1.0, 0.81, 0.0)]
const PLAIN_SIZE := Vector2i(1024, 1024)

var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var stage := Node3D.new()


# A render script makes pictures to look at, not checks.
func build_stage(radius: float) -> void:
	at_least = 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	add_globe(radius, GRASS)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = AMBIENT
	var world := WorldEnvironment.new()
	world.environment = environment
	for node: Node in [world, camera, stage, sun]:
		root.add_child(node)


# A smooth ball to stand in for ground or sea; a colour with alpha is drawn see-through.
func add_globe(radius: float, colour: Color) -> void:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = GLOBE_SEGMENTS
	ball.rings = GLOBE_SEGMENTS / 2
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	if colour.a < 1.0:
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ball.material = paint
	var node := MeshInstance3D.new()
	node.mesh = ball
	root.add_child(node)


# Shines the sun on a spot from metres to its east, above it and to its north.
func light(feet: Vector3, from: Vector3) -> void:
	var up := feet.normalized()
	var east := SurfaceFrame.true_east(up)
	var north := SurfaceFrame.true_north(up)
	sun.look_at_from_position(feet + east * from.x + up * from.y + north * from.z, feet, up)


func stand(ball: Node3D, at: Vector3, facing: Vector3) -> void:
	ball.global_transform = Transform3D(SurfaceFrame.basis_along(at.normalized(), facing), at)


func shot() -> Image:
	RenderingServer.force_draw()
	return root.get_texture().get_image()


func save(image: Image, title: String) -> void:
	image.save_png(ProjectSettings.globalize_path(OUTPUT + title + ".png"))
	print("saved ", title)


func wait(frames: int) -> void:
	for i in frames:
		await process_frame


# A plain three-band flag and the server's two-panel one, to show both layouts.
func plain_flag() -> Texture2D:
	return part("flags").texture_from(banded(PLAIN_SIZE, PLAIN_BANDS))


func atlas_flag() -> Texture2D:
	return part("flags").texture_from(flag_image("italy"))
