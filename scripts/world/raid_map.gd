class_name RaidMap
extends StaticBody3D
## A closed battlefield inside a crater. Biome, ridges and cover are rolled from the seed.

const SIZE := 420.0
const CELL := 5.0

var biome := "dunes"
var seed_ := 1
var title: String:
	get: return Biomes.DB[biome].name
var wild_pool: Array:
	get: return Biomes.DB[biome].wild
var _dunes := FastNoiseLite.new()
var _mesa := FastNoiseLite.new()
var _ridge := 0.0
var _ruins := 0


static func make(s: int) -> RaidMap:
	var t := RaidMap.new()
	t.seed_ = s
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	t.biome = Biomes.ORDER[rng.randi() % 4]
	t._ridge = rng.randf_range(0.0, 0.9)
	t._ruins = rng.randi_range(3, 11)
	t._dunes.seed = s
	t._dunes.frequency = 0.011
	t._mesa.seed = s + 5
	t._mesa.frequency = 0.013
	t._mesa.fractal_octaves = 2
	return t


func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var open := smoothstep(20.0, 44.0, Vector2(x, z - 100).length()) * smoothstep(20.0, 44.0, Vector2(x, z + 100).length())
	var h: float = _dunes.get_noise_2d(x, z) * 0.45 * Biomes.DB[biome].amp
	h += smoothstep(0.24, 0.32, _mesa.get_noise_2d(x, z)) * 11.0 * _ridge
	h *= open
	return h + smoothstep(122.0, 137.0, r) * 17.0 + smoothstep(146.0, 160.0, r) * 16.0 + smoothstep(172.0, 200.0, r) * 24.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var n := int(SIZE / CELL)
	var row := n + 3
	var hs := PackedFloat32Array()
	hs.resize(row * row)
	var fl := PackedColorArray()
	var cl := PackedColorArray()
	fl.resize(row * row); cl.resize(row * row)
	fl.fill(Color(Biomes.DB[biome].flat).srgb_to_linear())
	cl.fill(Color(Biomes.DB[biome].cliff).srgb_to_linear())
	for j in row:
		for i in row:
			hs[j * row + i] = height((i - 1) * CELL - SIZE / 2, (j - 1) * CELL - SIZE / 2)
	var land := Land.new()
	for j in n:
		for i in n:
			var q := (j + 1) * row + i + 1
			var id := [q, q + 1, q + 1 + row, q + row]
			var p: Array[Vector3] = []
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				p.append(Vector3((i + o.x) * CELL - SIZE / 2, hs[q + o.y * row + o.x], (j + o.y) * CELL - SIZE / 2))
			for t: Array in [[0, 1, 2], [0, 2, 3]]:
				land.tri(p[t[0]], p[t[1]], p[t[2]], id[t[0]], id[t[1]], id[t[2]], hs, fl, cl, row, CELL)
	land.add_to(self, OpenTerrain.ground_material(), true)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ + 99
	var props: Array = []
	var kinds: Array = Biomes.DB[biome].props.keys()
	for i in 34 + _ruins:
		for _try in 12:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * 116.0
			var p := Vector2(cos(a), sin(a)) * r
			var y := height(p.x, p.y)
			var slope := Vector2(height(p.x + 3, p.y) - y, height(p.x, p.y + 3) - y).length()
			if slope > 1.4 or absf(p.y) > 78.0 and absf(p.x) < 40.0:
				continue
			var clash := false
			for o: Array in props:
				if Vector2(o[1].origin.x, o[1].origin.z).distance_to(p) < 13.0:
					clash = true
			if clash:
				continue
			var kind: String = "wall" if i < _ruins else kinds[rng.randi() % kinds.size()]
			props.append([kind, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * (1.0 if kind == "wall" else rng.randf_range(0.7, 1.35))), Vector3(p.x, y - 0.5, p.y)), biome])
			break
	Biomes.place(self, props, true)
