class_name WorldGen
extends RefCounted
## The open world as pure functions of a seed: same seed, same world.
## Everything here must stay free of shared mutable state, because chunks are built on worker threads.

const RADIUS := 2000.0
const CELL := 240.0          # one possible site per cell
const BASE_FLAT := 96.0

var seed_: int
var _dunes := FastNoiseLite.new()
var _mesa := FastNoiseLite.new()
var _heat := FastNoiseLite.new()
var _wet := FastNoiseLite.new()


func _init(s: int) -> void:
	seed_ = s
	for n: Array in [[_dunes, 0, 0.007, 3], [_mesa, 11, 0.0085, 2], [_heat, 23, 0.0011, 2], [_wet, 37, 0.0013, 2]]:
		n[0].seed = s + n[1]
		n[0].frequency = n[2]
		n[0].fractal_octaves = n[3]


## Biome weights at a point, in Biomes.ORDER. The land around the base is always dunes.
func weights(x: float, z: float) -> PackedFloat32Array:
	var a := _heat.get_noise_2d(x, z)
	var g := smoothstep(0.10, 0.18, _wet.get_noise_2d(x, z))
	var home := smoothstep(170.0, 300.0, sqrt(x * x + z * z))
	g *= home
	var salt := smoothstep(0.06, 0.15, a) * home * (1.0 - g)
	var rust := smoothstep(0.06, 0.15, -a) * home * (1.0 - g)
	return PackedFloat32Array([1.0 - g - salt - rust, salt, rust, g])


func biome(x: float, z: float) -> String:
	var w := weights(x, z)
	var best := 0
	for i in 4:
		if w[i] > w[best]:
			best = i
	return Biomes.ORDER[best]


## `sites` are the nearby sites whose ground must be level (see sites_near).
func height(x: float, z: float, sites: Array, w := PackedFloat32Array()) -> float:
	if w.is_empty():
		w = weights(x, z)
	var amp := 0.0
	var mesa := 0.0
	for i in 4:
		if w[i] > 0.0:
			amp += w[i] * Biomes.DB[Biomes.ORDER[i]].amp
			mesa += w[i] * Biomes.DB[Biomes.ORDER[i]].mesa
	var h := _dunes.get_noise_2d(x, z) * amp
	var m := _mesa.get_noise_2d(x, z)
	h += (smoothstep(0.20, 0.27, m) * 15.0 + smoothstep(0.36, 0.42, m) * 14.0) * mesa
	var r := sqrt(x * x + z * z)
	h *= smoothstep(BASE_FLAT, BASE_FLAT + 60.0, r)
	for s: Dictionary in sites:
		var k := smoothstep(s.flat, s.flat + 30.0, s.pos.distance_to(Vector2(x, z)))
		if k < 1.0:
			h = lerpf(s.y, h, k)
	return h + smoothstep(RADIUS - 110.0, RADIUS, r) * 90.0


func ground(x: float, z: float) -> float:
	return height(x, z, sites_near(Vector2(x, z), 80.0))


static func key(c: Vector2i) -> String:
	return "%d,%d" % [c.x, c.y]


## What stands in a cell, or {} for nothing. Danger ("ring") rises with distance from the base.
func site(c: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_, c.x, c.y])
	var pos := (Vector2(c) + Vector2(0.5, 0.5)) * CELL + Vector2(rng.randf_range(-70, 70), rng.randf_range(-70, 70))
	var r := pos.length()
	if r < 165.0 or r > RADIUS - 170.0:
		return {}
	var ring := clampi(int((r - 120.0) / 330.0), 0, 5)
	var roll := rng.randf()
	var type := ""
	if ring == 0:
		type = "den" if roll < 0.72 else ("cache" if roll < 0.86 else "")
	elif ring >= 2 and roll < 0.13:
		type = "den"     # lairs: waiting for their bosses
	elif roll < 0.55:
		type = "den"
	elif roll < 0.69:
		type = "rogue"
	elif roll < 0.83:
		type = "cache"
	elif roll < 0.89:
		type = "bones"
	if type == "":
		return {}
	var s := {"type": type, "pos": pos, "cell": c, "ring": ring, "seed": rng.randi(), "flat": {"den": 22.0, "rogue": 16.0, "cache": 12.0, "bones": 40.0}[type]}
	s["y"] = clampf(_dunes.get_noise_2d(pos.x, pos.y) * 6.0, -4.0, 5.0)
	return s


func sites_near(p: Vector2, reach: float) -> Array:
	var out: Array = []
	var a := Vector2i(((p - Vector2.ONE * reach) / CELL).floor())
	var b := Vector2i(((p + Vector2.ONE * reach) / CELL).floor())
	for j in range(a.y, b.y + 1):
		for i in range(a.x, b.x + 1):
			var s := site(Vector2i(i, j))
			if s and s.pos.distance_to(p) < reach + s.flat:
				out.append(s)
	return out
