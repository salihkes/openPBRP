# The Compatibility renderer's glow, worked out on a frame that holds what the web's holds.
extends CompositorEffect

# The web keeps its frame and its glow in ten bits at a quarter of each value, halves the frame
# into four levels, and lays the widest back over the frame: drivers/gles3/effects/glow.cpp.
const LEVEL_COUNT := 4
const SMALLEST := 4
const CONTEXT := &"web_glow"
const GROUP := 8
const FILTER := 0.0
const DOWN := 1.0
const UP := 2.0
const LAY := 3.0
const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D source;
layout(rgba16f, set = 0, binding = 1) uniform image2D target;
layout(push_constant, std430) uniform Params {
	vec2 target_size;
	vec2 pixel_size;
	float mode;
	float threshold;
	float scale;
	float bloom;
	float cap;
	float intensity;
	float white;
	float unused;
} params;

// A value as ten bits at a quarter hold it.
vec3 held(vec3 value) {
	return min(round(max(value, vec3(0.0)) * 255.75), vec3(1023.0)) / 255.75;
}

// The frame as the web's first pass reads it: unfiltered, its rows counted from the bottom.
vec3 frame_at(vec2 uv) {
	ivec2 size = textureSize(source, 0);
	vec2 at = vec2(uv.x, 1.0 - uv.y) * vec2(size) + 1e-4;
	ivec2 texel = clamp(ivec2(floor(at)), ivec2(0), size - 1);
	return held(texelFetch(source, ivec2(texel.x, size.y - 1 - texel.y), 0).rgb);
}

vec3 spread(vec2 uv, vec2 h) {
	vec3 color = textureLod(source, uv + vec2(-h.x * 2.0, 0.0), 0.0).rgb;
	color += textureLod(source, uv + vec2(-h.x, h.y), 0.0).rgb * 2.0;
	color += textureLod(source, uv + vec2(0.0, h.y * 2.0), 0.0).rgb;
	color += textureLod(source, uv + vec2(h.x, h.y), 0.0).rgb * 2.0;
	color += textureLod(source, uv + vec2(h.x * 2.0, 0.0), 0.0).rgb;
	color += textureLod(source, uv + vec2(h.x, -h.y), 0.0).rgb * 2.0;
	color += textureLod(source, uv + vec2(0.0, -h.y * 2.0), 0.0).rgb;
	color += textureLod(source, uv + vec2(-h.x, -h.y), 0.0).rgb * 2.0;
	return color / 12.0;
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (at.x >= int(params.target_size.x) || at.y >= int(params.target_size.y)) {
		return;
	}
	vec2 uv = (vec2(at) + 0.5) / params.target_size;
	vec2 h = params.pixel_size * 0.5;
	vec4 color = vec4(0.0, 0.0, 0.0, 1.0);
	if (params.mode < 0.5) {
		color.rgb = frame_at(uv) * 4.0 + frame_at(uv - h) + frame_at(uv + h);
		color.rgb += frame_at(uv - vec2(h.x, -h.y)) + frame_at(uv + vec2(h.x, -h.y));
		color.rgb /= 8.0;
		float most = max(color.r, max(color.g, color.b));
		float kept = max(smoothstep(params.threshold, params.threshold + params.scale, most),
			params.bloom);
		color.rgb = held(min(color.rgb * kept, vec3(params.cap)));
	} else if (params.mode < 1.5) {
		color.rgb = textureLod(source, uv, 0.0).rgb * 4.0;
		color.rgb += textureLod(source, uv - h, 0.0).rgb + textureLod(source, uv + h, 0.0).rgb;
		color.rgb += textureLod(source, uv - vec2(h.x, -h.y), 0.0).rgb;
		color.rgb += textureLod(source, uv + vec2(h.x, -h.y), 0.0).rgb;
		color.rgb = held(color.rgb / 8.0);
	} else if (params.mode < 2.5) {
		color.rgb = held(spread(uv, h));
	} else {
		vec3 glow = clamp(spread(uv, h) * params.intensity, vec3(0.0), vec3(params.white));
		color = imageLoad(target, at);
		vec3 frame = held(color.rgb);
		color.rgb = frame + glow - frame * glow / params.white;
	}
	imageStore(target, at, color);
}
"""

## The glow the web's environment asks for, kept up to date by the sky that shows it.
var threshold := 1.0
var scale := 2.0
var bloom := 0.0
var cap := 12.0
var intensity := 1.0
## The tone curve's white, as the web's frame holds it.
var white := 1.0

# The camera this glow is worked out for, if any.
var _camera: Camera3D
var _device: RenderingDevice
var _shader := RID()
var _pipeline := RID()
var _sampler := RID()


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	_device = RenderingServer.get_rendering_device()
	if _device != null:
		RenderingServer.call_on_render_thread(_build)


## Takes the glow an environment asks for on the web; is_on is whether the web's frame glows.
func follow(env: Environment, is_on: bool) -> void:
	enabled = is_on
	threshold = env.glow_hdr_threshold
	scale = env.glow_hdr_scale
	bloom = env.glow_bloom
	cap = env.glow_hdr_luminance_cap
	intensity = env.glow_intensity
	# The tone curve's white as the web's frame holds it: exposed and display-encoded.
	white = maxf(1.055 * pow(env.tonemap_white, 1.0 / 2.4) - 0.055, 1.0)


## Has the glow worked out for what a camera shows, and for no other; null for none at all.
func show_in(camera: Camera3D) -> void:
	if camera == _camera:
		return
	if _camera != null and is_instance_valid(_camera) and _camera.compositor != null:
		var left: Array[CompositorEffect] = _camera.compositor.compositor_effects
		left.erase(self)
		_camera.compositor.compositor_effects = left
	_camera = camera
	if camera == null:
		return
	if camera.compositor == null:
		camera.compositor = Compositor.new()
	var effects: Array[CompositorEffect] = camera.compositor.compositor_effects
	effects.append(self)
	camera.compositor.compositor_effects = effects


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or _device == null:
		return
	for made: RID in [_sampler, _shader]:
		if made.is_valid():
			_device.free_rid(made)


func _render_callback(_kind: int, render_data: RenderData) -> void:
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers == null or not _pipeline.is_valid():
		return
	var sizes: Array[Vector2i] = [buffers.get_internal_size()]
	for level in LEVEL_COUNT:
		sizes.append(Vector2i(sizes[level].x >> 1, sizes[level].y >> 1).max(
			Vector2i(SMALLEST, SMALLEST)))
	for view in buffers.get_view_count():
		var frame := buffers.get_color_layer(view)
		var levels: Array[RID] = [frame]
		for level in LEVEL_COUNT:
			levels.append(_level(buffers, view, level, sizes[level + 1]))
		_pass(FILTER, frame, levels[1], sizes[1], sizes[1])
		for level in range(2, LEVEL_COUNT + 1):
			_pass(DOWN, levels[level - 1], levels[level], sizes[level], sizes[level])
		for level in range(LEVEL_COUNT - 1, 0, -1):
			_pass(UP, levels[level + 1], levels[level], sizes[level], sizes[level])
		_pass(LAY, levels[1], frame, sizes[0], sizes[0])


func _build() -> void:
	var source := RDShaderSource.new()
	source.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	source.source_compute = SOURCE
	var compiled := _device.shader_compile_spirv_from_source(source)
	if compiled.compile_error_compute != "":
		push_error("the web's glow did not compile: " + compiled.compile_error_compute)
		return
	_shader = _device.shader_create_from_spirv(compiled)
	_pipeline = _device.compute_pipeline_create(_shader)
	var state := RDSamplerState.new()
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	_sampler = _device.sampler_create(state)


func _level(buffers: RenderSceneBuffersRD, view: int, level: int, size: Vector2i) -> RID:
	var title := StringName("level_%d_%d" % [view, level])
	if buffers.has_texture(CONTEXT, title):
		return buffers.get_texture(CONTEXT, title)
	var usage := (RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_STORAGE_BIT)
	return buffers.create_texture(CONTEXT, title, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
		usage, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)


# One pass of the shader from a texture into another of a size. measure is the size whose
# pixel the web's pass steps by.
func _pass(mode: float, from: RID, to: RID, size: Vector2i, measure: Vector2i) -> void:
	var read := RDUniform.new()
	read.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	read.binding = 0
	read.add_id(_sampler)
	read.add_id(from)
	var written := RDUniform.new()
	written.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	written.binding = 1
	written.add_id(to)
	var uniforms := UniformSetCacheRD.get_cache(_shader, 0, [read, written])
	var values := PackedFloat32Array([size.x, size.y, 1.0 / measure.x, 1.0 / measure.y, mode,
		threshold, scale, bloom, cap, intensity, white, 0.0])
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	_device.compute_list_bind_uniform_set(list, uniforms, 0)
	_device.compute_list_set_push_constant(list, values.to_byte_array(), values.size() * 4)
	@warning_ignore("integer_division")
	_device.compute_list_dispatch(list, (size.x - 1) / GROUP + 1, (size.y - 1) / GROUP + 1, 1)
	_device.compute_list_end()
