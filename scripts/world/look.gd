class_name Look
extends RefCounted
## Shared sky, light and noise so every scene has the same air.

static var _noise: NoiseTexture2D


static func noise() -> NoiseTexture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 7
		n.frequency = 0.012
		n.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 512
		_noise.height = 512
		_noise.seamless = true
		_noise.noise = n
	return _noise


static func environment(fog := 0.0011) -> Environment:
	var e := Environment.new()
	var sky := Sky.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/sky.gdshader")
	m.set_shader_parameter("noise", noise())
	sky.sky_material = m
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#7f9cc4")
	e.ambient_light_energy = 0.5
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.fog_enabled = fog > 0.0
	e.fog_light_color = Color("#c9d3c4")
	e.fog_density = fog
	e.fog_sky_affect = 0.0
	e.glow_enabled = true
	e.glow_intensity = 0.5
	e.glow_hdr_threshold = 1.05
	return e


static func sun() -> DirectionalLight3D:
	var s := DirectionalLight3D.new()
	s.light_color = Color("#fff0d2")
	s.light_energy = 0.92
	s.rotation_degrees = Vector3(-42, 38, 0)
	s.shadow_enabled = true
	s.directional_shadow_max_distance = 170.0
	s.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	s.shadow_bias = 0.06
	s.shadow_normal_bias = 1.5
	return s
