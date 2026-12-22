class_name CityMap
extends Node3D
## A city at true scale: downtown, blocks of flats, a park, suburbs, outskirts and forest, laid out
## differently for every seed. Small things break underfoot, small buildings can be brought down.

const PITCH := 80.0          # street to street
const ROAD := 16.0
const N := 4                 # blocks each way from the centre
const BLOCK := PITCH - ROAD
const HIGHWAY_Y := 13.5

var seed_ := 1
var title := "Dead City"
var wild_pool := ["medium", "light", "medium", "heavy"]
var zones := {}              # Vector2i -> zone
var _rng := RandomNumberGenerator.new()
var _dir := Vector2.RIGHT    # from downtown out to the forest
var _down := Vector2.ZERO
var _park := Vector2i.ZERO
var _hills := FastNoiseLite.new()
var _boxes: Array = []       # [Transform3D, Color, custom]
var _marks: Array = []
var _mm: MultiMesh
var _blds: Array = []        # {hp, ids, body, size, pos}
var _props := {}             # kind -> Array[Transform3D]
var _pmm := {}               # kind -> per prop [MultiMesh, index in it, district centre]
var _hash := {}              # Vector2i -> [[kind, index, pos]]
var _gone := {}
var _moving: Array = []


static func make(s: int) -> CityMap:
	var c := CityMap.new()
	c.seed_ = s
	c._rng.seed = s
	c._dir = Vector2.from_angle(c._rng.randf() * TAU)
	c._down = -c._dir * 105.0
	c._hills.seed = s
	c._hills.frequency = 0.012
	return c


func _t(p: Vector2) -> float:
	return p.dot(_dir) / (PITCH * N)


func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var wild := smoothstep(0.62, 0.95, _t(p))
	return wild * (_hills.get_noise_2d(x, z) * 9.0 + 3.0) + smoothstep(322.0, 400.0, p.length()) * 46.0


## Nearest open street to a point, for placing machines.
func spot(at: Vector2) -> Vector2:
	return Vector2(roundf(at.x / PITCH) * PITCH, at.y + absf(at.x) * 0.5 * signf(at.y))


## Which way to walk along the streets to get somewhere out of sight.
func route(from: Vector3, to: Vector3) -> Vector3:
	var rx := roundf(from.x / PITCH) * PITCH
	var rz := roundf(from.z / PITCH) * PITCH
	var tx := roundf(to.x / PITCH) * PITCH
	var tz := roundf(to.z / PITCH) * PITCH
	var on_x := absf(from.x - rx) < ROAD * 0.55      # on a street running along z
	var on_z := absf(from.z - rz) < ROAD * 0.55
	var goal := Vector3(rx, 0, from.z)
	if on_x and on_z:
		goal = Vector3(tx, 0, rz) if absf(from.x - tx) > 10.0 else Vector3(rx, 0, to.z)
	elif on_x:
		goal = Vector3(rx, 0, to.z if absf(rx - tx) < 1.0 else rz)
	elif on_z:
		goal = Vector3(to.x if absf(rz - tz) < 1.0 else rx, 0, rz)
	elif absf(from.z - rz) < absf(from.x - rx):
		goal = Vector3(from.x, 0, rz)
	var d := goal - Vector3(from.x, 0, from.z)
	return d.normalized() if d.length() > 1.0 else (Vector3(to.x - from.x, 0, to.z - from.z)).normalized()


func _ready() -> void:
	for j in range(-N, N):
		for i in range(-N, N):
			zones[Vector2i(i, j)] = _zone(Vector2i(i, j))
	_ground()
	_streets()
	for b: Vector2i in zones:
		var c := (Vector2(b) + Vector2(0.5, 0.5)) * PITCH
		call("_fill_" + zones[b], c)
	_highway()
	_commit()


func _zone(b: Vector2i) -> String:
	var c := (Vector2(b) + Vector2(0.5, 0.5)) * PITCH
	var t := _t(c)
	var park := _down + _dir * 150.0
	if t > 0.66:
		return "forest"
	if c.distance_to(park) < 62.0:
		return "park"
	if c.distance_to(_down) < 92.0:
		return "towers"
	if c.distance_to(_down) < 178.0:
		return "flats"
	return "suburb" if t < 0.36 else "outskirts"


func _ground() -> void:
	var size := 960.0
	var cell := 10.0
	var n := int(size / cell)
	var row := n + 3
	var hs := PackedFloat32Array(); var fl := PackedColorArray(); var cl := PackedColorArray()
	hs.resize(row * row); fl.resize(row * row); cl.resize(row * row)
	var road := Color("#646a74").srgb_to_linear()
	var grass := Color("#7f9c56").srgb_to_linear()
	var rock := Color("#8d7f70").srgb_to_linear()
	for j in row:
		for i in row:
			var x := (i - 1) * cell - size / 2
			var z := (j - 1) * cell - size / 2
			var q := j * row + i
			hs[q] = height(x, z)
			var p := Vector2(x, z)
			var g := maxf(smoothstep(0.60, 0.68, _t(p)), 1.0 if maxf(absf(x), absf(z)) > PITCH * N + 6.0 else 0.0)
			fl[q] = road.lerp(grass, g)
			cl[q] = rock
	var land := Land.new()
	for j in n:
		for i in n:
			var q := (j + 1) * row + i + 1
			var id := [q, q + 1, q + 1 + row, q + row]
			var p: Array[Vector3] = []
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				p.append(Vector3((i + o.x) * cell - size / 2, hs[q + o.y * row + o.x], (j + o.y) * cell - size / 2))
			for t: Array in [[0, 1, 2], [0, 2, 3]]:
				land.tri(p[t[0]], p[t[1]], p[t[2]], id[t[0]], id[t[1]], id[t[2]], hs, fl, cl, row, cell)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	land.add_to(body, OpenTerrain.ground_material(), true)
	add_child(body)


# ------------------------------------------------------------------ building blocks

func _box(pos: Vector3, size: Vector3, col: Color, type := 1.0, lit := 0.0, yaw := 0.0) -> int:
	_boxes.append([Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), pos + Vector3.UP * size.y * 0.5), col.srgb_to_linear(), Color(type, _rng.randf(), lit, 0)])
	return _boxes.size() - 1


func _mark(pos: Vector3, size: Vector3, col := Color("#d9d5c8")) -> void:
	_marks.append([Transform3D(Basis.from_scale(size), pos), col.srgb_to_linear(), Color(1, 0, 0, 0)])


func _solid(size: Vector3, pos: Vector3, hp: float, ids: Array, prop := []) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = Vector3.UP * size.y * 0.5
	body.add_child(cs)
	body.position = pos
	body.set_meta("bld", _blds.size())
	add_child(body)
	_blds.append({"hp": hp, "ids": ids, "body": body, "size": size, "pos": pos, "prop": prop})


func _prop(kind: String, x: float, z: float, yaw := 0.0, s := 1.0) -> int:
	var l: Array = _props.get_or_add(kind, [])
	l.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(x, height(x, z), z)))
	return l.size() - 1


const WALLS := ["#c9b8a0", "#b7685a", "#d8d2c4", "#8f9aa3", "#a88f78", "#c7a27a", "#77828f"]
const GLASS := ["#8ea7b5", "#6f8a99", "#a7b0b3", "#5d7282"]


func _building(c: Vector2, w: float, d: float, h: float, glass: bool) -> void:
	var col := Color(GLASS[_rng.randi() % GLASS.size()] if glass else WALLS[_rng.randi() % WALLS.size()])
	var p := Vector3(c.x, 0.1, c.y)
	var type := 2.0 if glass else 0.0
	var ruin := _rng.randf() < 0.4
	if ruin:
		h *= _rng.randf_range(0.55, 0.85)
	var ids: Array = [_box(p, Vector3(w, h, d), col, type, 0.0)]
	var top := h
	if h > 45.0 and _rng.randf() < 0.7:
		var h2 := h * _rng.randf_range(0.18, 0.4)
		ids.append(_box(p + Vector3.UP * h, Vector3(w * 0.68, h2, d * 0.68), col, type, 0.0))
		top += h2
		if _rng.randf() < 0.6:
			ids.append(_box(p + Vector3.UP * top, Vector3(0.6, h * 0.16, 0.6), Color("#39424e")))
	if ruin:
		# the top was torn off: jagged slabs leaning where it broke, rubble at the foot
		for i in 3 + _rng.randi() % 3:
			var s2 := Vector3(_rng.randf_range(0.25, 0.5) * w, _rng.randf_range(2, 7), _rng.randf_range(0.25, 0.5) * d)
			_boxes.append([Transform3D(Basis.from_euler(Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf() * TAU, _rng.randf_range(-0.5, 0.5))) * Basis.from_scale(s2), p + Vector3(_rng.randf_range(-0.3, 0.3) * w, h + s2.y * 0.3, _rng.randf_range(-0.3, 0.3) * d)), col.darkened(0.15).srgb_to_linear(), Color(1, _rng.randf(), 0, 0)])
			ids.append(_boxes.size() - 1)
		_rubble(p, w, d)
	# things on the roof that a person would recognise
	for i in 1 + _rng.randi() % 3:
		var s := _rng.randf_range(1.6, 3.6)
		var rw := w * (0.3 if top > h else 0.38)
		ids.append(_box(p + Vector3(_rng.randf_range(-rw, rw) * 0.8, top, _rng.randf_range(-rw, rw) * 0.8), Vector3(s, s * 0.7, s * 1.2), Color("#8b949c")))
	if h < 30.0 and _rng.randf() < 0.3:
		ids.append(_box(p + Vector3(0, h + 0.6, -d * 0.42), Vector3(w * 0.7, 3.4, 0.5), Color(["#ff6a45", "#5fd4ff", "#ffd45a", "#8dffb8"][_rng.randi() % 4]), 4.0))
	_solid(Vector3(w, top, d), p, 1e9 if h > 38.0 else w * d * h * 0.16, ids)


func _rubble(p: Vector3, w: float, d: float) -> void:
	for i in 6:
		var a := _rng.randf() * TAU
		var at := p + Vector3(cos(a) * (w * 0.5 + 2.0), 0, sin(a) * (d * 0.5 + 2.0))
		var s := _rng.randf_range(1.2, 3.2)
		_boxes.append([Transform3D(Basis.from_euler(Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4))) * Basis.from_scale(Vector3(s * 1.4, s * 0.6, s)), at + Vector3.UP * s * 0.2), Color("#8a857a").srgb_to_linear(), Color(1, 0, 0, 0)])


func _pavement(c: Vector2, col := "#a9a79f") -> void:
	_box(Vector3(c.x, -0.4, c.y), Vector3(BLOCK, 0.62, BLOCK), Color(col))


func _fill_towers(c: Vector2) -> void:
	_pavement(c)
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var o := c + q * 15.5
		if _rng.randf() < 0.16:
			for i in 6:
				_prop("tree", o.x + _rng.randf_range(-9, 9), o.y + _rng.randf_range(-9, 9), _rng.randf() * TAU, _rng.randf_range(0.8, 1.1))
			continue
		_building(o, _rng.randf_range(21, 27), _rng.randf_range(21, 27), _rng.randf_range(42, 120), _rng.randf() < 0.6)


func _fill_flats(c: Vector2) -> void:
	_pavement(c)
	for j in 3:
		for i in 3:
			if i == 1 and j == 1:
				for k in 4:
					_prop("tree", c.x + _rng.randf_range(-7, 7), c.y + _rng.randf_range(-7, 7), _rng.randf() * TAU)
			elif _rng.randf() < 0.88:
				_building(c + Vector2(i - 1, j - 1) * 20.5, _rng.randf_range(16.5, 19.5), _rng.randf_range(16.5, 19.5), 3.4 * _rng.randi_range(2, 9) + 1.4, _rng.randf() < 0.12)


func _fill_suburb(c: Vector2) -> void:
	_box(Vector3(c.x, -0.4, c.y), Vector3(BLOCK, 0.6, BLOCK), Color("#a9a79f"))
	_box(Vector3(c.x, -0.4, c.y), Vector3(BLOCK - 5, 0.68, BLOCK - 5), Color("#86a45c"))
	for j: float in [-1.0, 1.0]:
		for i in 4:
			var x := c.x + (i - 1.5) * 15.2
			var z := c.y + j * 17.0
			var kind: String = ["house", "house2"][_rng.randi() % 2]
			var yaw := 0.0 if j < 0 else PI
			var id := _prop(kind, x, z, yaw)
			_solid(Vector3(9.0, 5.2, 7.0), Vector3(x, 0.1, z), 95.0, [], [kind, id])
			if _rng.randf() < 0.7:
				_prop("car%d" % (_rng.randi() % 4), x + 6.0, z + j * 7.5, 0.0)
			_prop("tree", x + _rng.randf_range(-5, 5), z - j * _rng.randf_range(8, 13), _rng.randf() * TAU, _rng.randf_range(0.7, 1.15))
			_prop("hedge", x, z + j * 11.6)


func _fill_park(c: Vector2) -> void:
	_box(Vector3(c.x, -0.4, c.y), Vector3(PITCH, 0.6, PITCH), Color("#83ab58"))
	_box(Vector3(c.x, -0.4, c.y), Vector3(PITCH, 0.64, 4.0), Color("#cdbf9d"))
	_box(Vector3(c.x, -0.4, c.y), Vector3(4.0, 0.65, PITCH), Color("#cdbf9d"))
	if _rng.randf() < 0.5:
		_box(Vector3(c.x + 20, -0.4, c.y - 19), Vector3(24, 0.66, 17), Color("#5fa3b8"))
	for i in 17:
		var p := c + Vector2(_rng.randf_range(-38, 38), _rng.randf_range(-38, 38))
		if absf(p.x - c.x) > 5.0 and absf(p.y - c.y) > 5.0 and p.distance_to(c + Vector2(20, -19)) > 16.0:
			_prop("tree", p.x, p.y, _rng.randf() * TAU, _rng.randf_range(0.9, 1.6))
	for i in 5:
		_prop("bench", c.x + (i - 2) * 13.0, c.y + 3.2)
		_prop("lamp", c.x + (i - 2) * 15.0, c.y - 3.4, PI, 0.6)


func _fill_outskirts(c: Vector2) -> void:
	var roll := _rng.randf()
	if roll < 0.5:
		_pavement(c, "#9d9a90")
		for q: float in [-1.0, 1.0]:
			var w := _rng.randf_range(30, 44)
			var h := _rng.randf_range(9, 13)
			var p := Vector3(c.x - 6, 0.1, c.y + q * 17)
			var ids: Array = [_box(p, Vector3(w, h, 21), Color(["#9fb0b5", "#b5a184", "#8a6f63"][_rng.randi() % 3]), 3.0), _box(p + Vector3.UP * h, Vector3(w * 0.8, 1.4, 5), Color("#7f8890"))]
			_solid(Vector3(w, h, 21), p, 900.0, ids)
		for i in 8:
			_prop("container", c.x + 24 + (i % 2) * 3.2, c.y - 24 + (i / 2) * 9.0, 0.0)
		_prop("truck", c.x + 12, c.y, PI / 2)
	else:
		_box(Vector3(c.x, -0.4, c.y), Vector3(BLOCK, 0.6, BLOCK), Color("#b3a864"))
		for i in 9:
			_box(Vector3(c.x, -0.4, c.y - 28 + i * 7.0), Vector3(BLOCK - 4, 0.72, 2.6), Color("#9c9a4c"))
		_prop("silo", c.x + 25, c.y + 24)
		_prop("silo", c.x + 25, c.y + 17)
		var id := _prop("house", c.x + 14, c.y + 22, PI)
		_solid(Vector3(9, 5.2, 7), Vector3(c.x + 14, 0.1, c.y + 22), 95.0, [], ["house", id])
	_prop("pylon", c.x - 36, c.y - 36)


func _fill_forest(c: Vector2) -> void:
	for i in 34:
		var x := c.x + _rng.randf_range(-40, 40)
		var z := c.y + _rng.randf_range(-40, 40)
		_prop("pine" if _rng.randf() < 0.75 else "tree", x, z, _rng.randf() * TAU, _rng.randf_range(0.8, 1.5))


func _streets() -> void:
	var half := PITCH * N
	for k in range(-N, N + 1):
		var r := k * PITCH
		for s in range(-N, N):
			var m := (s + 0.5) * PITCH
			for along: bool in [true, false]:     # true: street runs along z at x = r
				var a: String = zones.get(Vector2i(k - 1, s) if along else Vector2i(s, k - 1), "forest")
				var b: String = zones.get(Vector2i(k, s) if along else Vector2i(s, k), "forest")
				if (a == "forest" and b == "forest") or (a == "park" and b == "park"):
					continue
				var at := func(u: float, v: float) -> Vector2: return Vector2(r + u, m + v) if along else Vector2(m + v, r + u)
				for d in 7:
					var p: Vector2 = at.call(0.0, (d - 3) * 9.0)
					_mark(Vector3(p.x, 0.06, p.y), Vector3(0.28, 0.06, 3.6) if along else Vector3(3.6, 0.06, 0.28))
				for e: float in [-1.0, 1.0]:
					for z in 6:
						var p: Vector2 = at.call((z - 2.5) * 2.2, e * 30.5)
						_mark(Vector3(p.x, 0.06, p.y), Vector3(1.0, 0.06, 3.0) if along else Vector3(3.0, 0.06, 1.0))
				var yaw := 0.0 if along else PI / 2
				for e: float in [-1.0, 1.0]:
					for l in 2:
						var p: Vector2 = at.call(e * 8.9, (l - 0.5) * 30.0)
						_prop("lamp", p.x, p.y, yaw + e * PI / 2)
					for l in 5:
						if _rng.randf() < 0.42:
							var p: Vector2 = at.call(e * 6.4, (l - 2) * 10.0 + _rng.randf_range(-1.5, 1.5))
							_prop("bus" if _rng.randf() < 0.05 else ("truck" if _rng.randf() < 0.05 else "car%d" % (_rng.randi() % 4)), p.x, p.y, yaw + (0.0 if e > 0 else PI) + _rng.randf_range(-0.04, 0.04))
				if _rng.randf() < 0.35:
					var p: Vector2 = at.call(_rng.randf_range(-6, 6), _rng.randf_range(-25, 25))
					_prop("tree", p.x, p.y, _rng.randf() * TAU, _rng.randf_range(0.6, 1.1))
				if _rng.randf() < 0.06:
					var p: Vector2 = at.call(_rng.randf_range(-2, 2), _rng.randf_range(-15, 15))
					_prop("husk", p.x, p.y, yaw + _rng.randf_range(-0.6, 0.6) + (PI if _rng.randf() < 0.5 else 0.0))
				if _rng.randf() < 0.7:
					var p: Vector2 = at.call(_rng.randf_range(-3, 3), _rng.randf_range(-22, 22))
					_prop("car%d" % (_rng.randi() % 4), p.x, p.y, _rng.randf() * TAU)   # left where it stopped
				if a != "outskirts" and b != "outskirts":
					var p: Vector2 = at.call(8.6, 31.0)
					_prop("signal", p.x, p.y, yaw + PI / 2)


## A raised road through the middle: tall enough to walk under, low enough to jump onto.
func _highway() -> void:
	var grey := Color("#8f9399")
	for k in range(-N, N):
		var x := (k + 0.5) * PITCH
		if _t(Vector2(x, 0)) > 0.7:
			continue
		var ids: Array = [_box(Vector3(x, HIGHWAY_Y, 0), Vector3(PITCH, 1.5, 13), grey)]
		_box(Vector3(x, HIGHWAY_Y + 1.5, 6.2), Vector3(PITCH, 1.0, 0.4), Color("#c4c3bb"))
		_box(Vector3(x, HIGHWAY_Y + 1.5, -6.2), Vector3(PITCH, 1.0, 0.4), Color("#c4c3bb"))
		for d in 8:
			_mark(Vector3(x - 35 + d * 10, HIGHWAY_Y + 1.54, 0), Vector3(4, 0.06, 0.3))
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		for part: Array in [[Vector3(PITCH, 1.5, 13), Vector3(x, HIGHWAY_Y + 0.75, 0)], [Vector3(3.4, HIGHWAY_Y, 5), Vector3(x - 20, HIGHWAY_Y / 2, 0)], [Vector3(3.4, HIGHWAY_Y, 5), Vector3(x + 20, HIGHWAY_Y / 2, 0)]]:
			var cs := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = part[0]
			cs.shape = b
			cs.position = part[1]
			body.add_child(cs)
		add_child(body)
		for e: float in [-20.0, 20.0]:
			_box(Vector3(x + e, 0, 0), Vector3(3.4, HIGHWAY_Y, 5), Color("#9da1a6"))
			_box(Vector3(x + e, HIGHWAY_Y - 1.6, 0), Vector3(4.4, 1.6, 11), Color("#9da1a6"))
		ids.clear()


func _commit() -> void:
	var cube := BoxMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/building.gdshader")
	var plain := mat.duplicate()
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/box_outline.gdshader")
	mat.next_pass = ink
	for set_: Array in [[_boxes, mat], [_marks, plain]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = cube
		mm.instance_count = set_[0].size()
		for i in set_[0].size():
			mm.set_instance_transform(i, set_[0][i][0])
			mm.set_instance_color(i, set_[0][i][1])
			mm.set_instance_custom_data(i, set_[0][i][2])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = set_[1]
		if set_[0] == _marks:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			_mm = mm
		add_child(mi)
	# props are batched per kind and district, so whole districts drop out when they are off screen
	for kind: String in _props:
		var l: Array = _props[kind]
		var parts := {}
		for i in l.size():
			var o: Vector3 = l[i].origin
			parts.get_or_add(Vector2i(floori(o.x / 107.0), floori(o.z / 107.0)), []).append(i)
			if not kind.begins_with("house") and kind != "husk":
				_hash.get_or_add(_cell(o), []).append([kind, i, o])
		_pmm[kind] = []
		_pmm[kind].resize(l.size())
		for d: Vector2i in parts:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = CityProps.mesh(kind)
			mm.instance_count = parts[d].size()
			var mid := Vector3((d.x + 0.5) * 107.0, 0, (d.y + 0.5) * 107.0)
			for n in parts[d].size():
				var i: int = parts[d][n]
				var x: Transform3D = l[i]
				x.origin -= mid
				mm.set_instance_transform(n, x)
				_pmm[kind][i] = [mm, n, mid]
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.position = mid
			mi.material_override = CityProps.material(kind)
			var far: float = CityProps.SEEN.get(kind, 0.0)
			if far > 0.0:
				mi.visibility_range_end = far
			if kind in ["bench", "hedge", "signal", "lamp"]:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)


func _show(kind: String, i: int, x: Transform3D) -> void:
	var r: Array = _pmm[kind][i]
	x.origin -= r[2]
	r[0].set_instance_transform(r[1], x)


# ------------------------------------------------------------------ breaking things

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))


## Everything small within reach of a foot or a blast gives way.
func crush(at: Vector3, r: float, push: Vector3) -> int:
	if at.y > height(at.x, at.z) + 5.0:
		return 0
	var c := _cell(at)
	var n := 0
	var w := ceili(r / 8.0)
	for j in range(-w, w + 1):
		for i in range(-w, w + 1):
			for e: Array in _hash.get(c + Vector2i(i, j), []):
				var key := "%s%d" % [e[0], e[1]]
				if _gone.has(key) or Vector2(e[2].x - at.x, e[2].z - at.z).length() > r + (1.2 if e[0].begins_with("car") else (3.0 if e[0] in ["bus", "truck", "container", "silo"] else 0.4)):
					continue
				_gone[key] = true
				n += 1
				var away: Vector3 = push if push.length() > 1.0 else e[2] - at
				_moving.append([e[0], e[1], 0.0, Vector3(away.x, 0, away.z).normalized()])
				var fx: Fx = (get_parent() as Battle).fx
				if CityProps.gives(e[0]) == "flat":
					fx.debris(e[2] + Vector3.UP, 4)
					Sfx.play_at("break", e[2], -8.0, 1.5)
				else:
					fx.dust(e[2], 2, 0.8)
					Sfx.play_at("hit", e[2], -8.0, 0.5)
	return n


func hurt(body: Node, dmg: float) -> void:
	var id: int = body.get_meta("bld")
	var b: Dictionary = _blds[id]
	if b.hp <= 0.0:
		return
	b.hp -= dmg
	if b.hp <= 0.0:
		_collapse(b)


func blast(at: Vector3, r: float, dmg: float) -> void:
	crush(at, r * 0.8, Vector3.ZERO)
	for b: Dictionary in _blds:
		if b.hp > 0.0 and b.hp < 1e8:
			var s: Vector3 = b.size * 0.5
			var d: Vector3 = at - (b.pos + Vector3.UP * s.y)
			if maxf(maxf(absf(d.x) - s.x, absf(d.z) - s.z), absf(d.y) - s.y) < r:
				hurt(b.body, dmg)


func _collapse(b: Dictionary) -> void:
	b.body.collision_layer = 0
	var bt := get_parent() as Battle
	var s: Vector3 = b.size
	for i in int(clampf(s.x * s.z * 0.05, 6, 22)):
		bt.fx.dust(b.pos + Vector3(randf_range(-0.6, 0.6) * s.x, randf() * s.y * 0.5, randf_range(-0.6, 0.6) * s.z), 2, 2.6)
	bt.fx.debris(b.pos + Vector3.UP * s.y * 0.6, 14)
	bt.shake(b.pos, clampf(s.y * 0.05, 0.2, 1.0))
	Sfx.play_at("boom", b.pos, 0.0, 0.75)
	_moving.append(["#", b, 0.0, Vector3.ZERO])


func _process(dt: float) -> void:
	var i := _moving.size() - 1
	while i >= 0:
		var m: Array = _moving[i]
		m[2] += dt
		var done := false
		if m[0] is String and m[0] == "#":
			var b: Dictionary = m[1]
			var k: float = clampf(m[2] / clampf(0.4 + b.size.y * 0.05, 0.5, 2.2), 0.0, 1.0)
			var drop: float = k * k * b.size.y
			for id: int in b.ids:
				var x: Transform3D = _boxes[id][0]
				x.origin.y -= drop * 0.93
				_mm.set_instance_transform(id, x)
			if b.prop.size() > 0:
				var x: Transform3D = _props[b.prop[0]][b.prop[1]]
				_show(b.prop[0], b.prop[1], Transform3D(x.basis * Basis.from_scale(Vector3(1.0 + k * 0.12, 1.0 - k * 0.86, 1.0 + k * 0.12)), x.origin))
			if fmod(m[2], 0.12) < dt:
				(get_parent() as Battle).fx.dust(b.pos + Vector3(randf_range(-0.5, 0.5) * b.size.x, 0, randf_range(-0.5, 0.5) * b.size.z), 2, 2.4)
			done = k >= 1.0
		else:
			var x: Transform3D = _props[m[0]][m[1]]
			if CityProps.gives(m[0]) == "fall":
				var k: float = clampf(m[2] / 0.55, 0.0, 1.0)
				var axis := Vector3.UP.cross(m[3])
				if axis.length() > 0.1:
					x.basis = Basis(axis.normalized(), k * k * 1.5) * x.basis
				done = k >= 1.0
			else:
				var k: float = clampf(m[2] / 0.09, 0.0, 1.0)
				x.basis = x.basis * Basis.from_scale(Vector3(1.0 + 0.2 * k, 1.0 - 0.80 * k, 1.0 + 0.12 * k))
				done = k >= 1.0
			_show(m[0], m[1], x)
		if done:
			_moving.remove_at(i)
		i -= 1
