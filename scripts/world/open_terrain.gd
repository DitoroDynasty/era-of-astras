class_name OpenTerrain
extends Node3D
## Streams the open world around the player: detailed solid chunks close by, coarse ones to the horizon.

const CHUNK := 120.0
const NEAR := 3        # chunks with full detail and collision
const FAR := 8

var gen: WorldGen
var _chunks := {}      # Vector2i -> {"node", "lod"}
var _busy := {}        # Vector2i -> lod being built
var _tasks: Array[int] = []
var _done: Array = []
var _lock := Mutex.new()
var _center := Vector2i(9999, 9999)
var also: Array = []   # online co-op: more places that need solid ground (Vector3)
var _mat: ShaderMaterial


func _init(g: WorldGen) -> void:
	gen = g
	_mat = ground_material()


static func ground_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ground.gdshader")
	m.set_shader_parameter("noise", Look.noise())
	return m


func height(x: float, z: float) -> float:
	return gen.ground(x, z)


func _exit_tree() -> void:
	for t in _tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()


## Build the closest chunks right now so nobody falls through the floor at the start.
func warm(p: Vector3) -> void:
	var c := _at(p)
	_recenter(c)
	for j in range(-1, 2):
		for i in range(-1, 2):
			_finish(_make(c + Vector2i(i, j), 0))


func _recenter(c: Vector2i) -> void:
	_center = c
	for k in _chunks.keys():
		if (k - c).length() > FAR + 1.5 and not _near_also(k, NEAR + 1.5):
			_chunks[k].node.queue_free()
			_chunks.erase(k)


func _at(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))


func _near_also(k: Vector2i, r: float) -> bool:
	for p: Vector3 in also:
		if (k - _at(p)).length() <= r:
			return true
	return false


func solid_at(p: Vector3) -> bool:
	var c: Variant = _chunks.get(_at(p))
	return c != null and c.lod == 0


func follow(p: Vector3) -> void:
	_lock.lock()
	var ready := _done.slice(0, 2)
	_done = _done.slice(2)
	_lock.unlock()
	for d in ready:
		_finish(d)
	_tasks = _tasks.filter(func(t: int) -> bool:
		if WorkerThreadPool.is_task_completed(t):
			WorkerThreadPool.wait_for_task_completion(t)
			return false
		return true)
	var c := _at(p)
	if c == _center and _busy.is_empty() and _chunks.size() >= 190 and also.is_empty():
		return
	if c != _center:
		_recenter(c)
	if _busy.size() >= 6:
		return
	# nearest missing chunk first
	var want: Array = []
	for j in range(-FAR, FAR + 1):
		for i in range(-FAR, FAR + 1):
			var o := Vector2i(i, j)
			var d := o.length()
			if d > FAR + 0.3:
				continue
			var k := c + o
			var lod := 0 if d <= NEAR + 0.3 else 1
			if _busy.has(k):
				continue
			if not _chunks.has(k) or (_chunks[k].lod > lod) or (_chunks[k].lod < lod and d > NEAR + 1.5 and not _near_also(k, NEAR + 0.3)):
				want.append([d + lod * 0.01, k, lod])
	# the other player's ground, solid, close around them
	for q: Vector3 in also:
		var qc := _at(q)
		for j in range(-NEAR, NEAR + 1):
			for i in range(-NEAR, NEAR + 1):
				var k := qc + Vector2i(i, j)
				if Vector2(i, j).length() > NEAR + 0.3 or _busy.has(k):
					continue
				if not _chunks.has(k) or _chunks[k].lod > 0:
					want.append([Vector2(i, j).length() + 0.5, k, 0])
	want.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for w in want.slice(0, 6 - _busy.size()):
		_busy[w[1]] = w[2]
		var k: Vector2i = w[1]
		var lod: int = w[2]
		_tasks.append(WorkerThreadPool.add_task(func() -> void:
			var r := _make(k, lod)
			_lock.lock()
			_done.append(r)
			_lock.unlock()))


# ------------------------------------------------------------------ runs on worker threads

func _make(k: Vector2i, lod: int) -> Dictionary:
	var cell := 5.0 if lod == 0 else 15.0
	var n := int(CHUNK / cell)
	var org := Vector2(k) * CHUNK
	var sites := gen.sites_near(org + Vector2.ONE * CHUNK * 0.5, CHUNK * 0.75 + 32.0)
	var row := n + 3
	var hs := PackedFloat32Array()
	var fl := PackedColorArray()
	var cl := PackedColorArray()
	hs.resize(row * row); fl.resize(row * row); cl.resize(row * row)
	var flats: Array[Color] = []
	var cliffs: Array[Color] = []
	for b in Biomes.ORDER:
		flats.append(Color(Biomes.DB[b].flat).srgb_to_linear())
		cliffs.append(Color(Biomes.DB[b].cliff).srgb_to_linear())
	for j in row:
		for i in row:
			var x := org.x + (i - 1) * cell
			var z := org.y + (j - 1) * cell
			var w := gen.weights(x, z)
			var q := j * row + i
			hs[q] = gen.height(x, z, sites, w)
			var a := Color(0, 0, 0)
			var b := Color(0, 0, 0)
			for t in 4:
				a += flats[t] * w[t]
				b += cliffs[t] * w[t]
			fl[q] = a
			cl[q] = b
	var st := Land.new()
	for j in n:
		for i in n:
			var q := (j + 1) * row + i + 1
			var id := [q, q + 1, q + 1 + row, q + row]
			var p: Array[Vector3] = []
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				p.append(Vector3(org.x + (i + o.x) * cell, hs[q + o.y * row + o.x], org.y + (j + o.y) * cell))
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				st.tri(p[tri[0]], p[tri[1]], p[tri[2]], id[tri[0]], id[tri[1]], id[tri[2]], hs, fl, cl, row, cell)
	st.solid = st.v.size()
	# skirts hide the seams between detail levels
	var ends := func(i: int, j: int) -> Array: return [Vector3(org.x + i * cell, hs[(j + 1) * row + i + 1], org.y + j * cell), (j + 1) * row + i + 1]
	for s in n:
		for e: Array in [[ends.call(s + 1, 0), ends.call(s, 0)], [ends.call(s, n), ends.call(s + 1, n)], [ends.call(0, s), ends.call(0, s + 1)], [ends.call(n, s + 1), ends.call(n, s)]]:
			st.skirt(e[0][0], e[1][0], fl[e[0][1]], cl[e[0][1]])

	var props: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([gen.seed_, k.x, k.y, 5])
	var bio := gen.biome(org.x + CHUNK / 2, org.y + CHUNK / 2)
	for kind: String in Biomes.DB[bio].props:
		var want: float = Biomes.DB[bio].props[kind]
		for i in int(want) + (1 if rng.randf() < want - int(want) else 0):
			var x := org.x + rng.randf() * CHUNK
			var z := org.y + rng.randf() * CHUNK
			var s := rng.randf_range(0.7, 1.6)
			var yaw := rng.randf() * TAU
			var y := gen.height(x, z, sites)
			var slope := Vector2(gen.height(x + 3, z, sites) - y, gen.height(x, z + 3, sites) - y).length()
			var ok := slope < 1.5 and Vector2(x, z).length() > 105.0
			for t: Dictionary in sites:
				if t.pos.distance_to(Vector2(x, z)) < t.flat + 6.0:
					ok = false
			if ok:
				props.append([kind, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(x, y - 0.6, z)), bio])
	return {"key": k, "lod": lod, "land": st, "props": props}


func _finish(d: Dictionary) -> void:
	_busy.erase(d.key)
	if (d.key - _center).length() > FAR + 2.0 and not _near_also(d.key, NEAR + 1.0):
		return
	if _chunks.has(d.key):
		_chunks[d.key].node.queue_free()
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	(d.land as Land).add_to(body, _mat, d.lod == 0)
	Biomes.place(body, d.props, d.lod == 0)
	add_child(body)
	_chunks[d.key] = {"node": body, "lod": d.lod}
