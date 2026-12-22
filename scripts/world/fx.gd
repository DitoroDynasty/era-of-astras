class_name Fx
extends Node3D
## All flat-coloured puffs, sparks and tracers, drawn with two MultiMeshes.

const MAX := 700

class P:
	var pos: Vector3
	var vel: Vector3
	var a: float      # start size
	var b: float      # end size
	var life: float
	var t := 0.0
	var c0: Color
	var c1: Color
	var grav := 0.0
	var drag := 0.0
	var long := 0.0   # > 0: stretched box (spark)

var balls: Array[P] = []
var bars: Array[P] = []
var _bm: MultiMesh
var _sm: MultiMesh
var tracers := []     # filled by Battle each frame: [pos, dir, length, width, color]


func _ready() -> void:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 10
	s.rings = 5
	_bm = _multi(s)
	_sm = _multi(BoxMesh.new())


func _multi(mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-600, -100, -600), Vector3(1200, 400, 1200))
	add_child(mi)
	return mm


func ball(pos: Vector3, vel: Vector3, a: float, b: float, life: float, c0: Color, c1: Color, grav := 0.0, drag := 2.0) -> void:
	if Net.rec():
		Net.out("fx.ball", [pos, vel, a, b, life, c0, c1, grav, drag])
	if balls.size() >= MAX:
		return
	var p := P.new()
	p.pos = pos; p.vel = vel; p.a = a; p.b = b; p.life = life; p.c0 = c0; p.c1 = c1; p.grav = grav; p.drag = drag
	balls.append(p)


func bar(pos: Vector3, vel: Vector3, w: float, long: float, life: float, c: Color, grav := 18.0) -> void:
	if Net.rec():
		Net.out("fx.bar", [pos, vel, w, long, life, c, grav])
	if bars.size() >= MAX - 200:
		return
	var p := P.new()
	p.pos = pos; p.vel = vel; p.a = w; p.b = 0.0; p.life = life; p.c0 = c; p.c1 = c; p.grav = grav; p.drag = 0.6; p.long = long
	bars.append(p)


static func rnd(r := 1.0) -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * r * sqrt(randf())


const WHITE := Color("#fffbe8")
const FIRE := Color("#ff9a2e")
const EMBER := Color("#e8432a")
const SOOT := Color("#3b3a44")
const DUST := Color("#dcc6a0")


func muzzle(pos: Vector3, dir: Vector3, s: float) -> void:
	if Net.rec():
		Net.out("fx.muzzle", [pos, dir, s])
	Net.mute += 1
	ball(pos + dir * 0.4, dir * 4.0, 0.9 * s, 0.0, 0.07, WHITE, FIRE)
	for i in 2 + int(s):
		bar(pos, (dir + rnd(0.35)) * 26.0, 0.14 * s, 1.4 * s, 0.09, FIRE, 0.0)
	Net.mute -= 1


func spark(pos: Vector3, n: Vector3, k := 4) -> void:
	if Net.rec():
		Net.out("fx.spark", [pos, n, k])
	Net.mute += 1
	ball(pos, Vector3.ZERO, 0.8, 0.0, 0.08, WHITE, WHITE)
	for i in k:
		bar(pos, (n + rnd(0.9)) * randf_range(8, 18), 0.10, 0.9, randf_range(0.12, 0.3), FIRE)
	Net.mute -= 1


func puff(pos: Vector3, n: Vector3) -> void:
	if Net.rec():
		Net.out("fx.puff", [pos, n])
	Net.mute += 1
	for i in 2:
		ball(pos, n * randf_range(3, 7) + rnd(2.0), 0.6, 1.6, randf_range(0.25, 0.5), DUST, DUST.darkened(0.1), 6.0)
	Net.mute -= 1


func dust(pos: Vector3, k: int, s: float) -> void:
	if Net.rec():
		Net.out("fx.dust", [pos, k, s])
	Net.mute += 1
	for i in k:
		var a := randf() * TAU
		ball(pos + Vector3(0, 0.3, 0), Vector3(cos(a), 0.35, sin(a)) * randf_range(3, 7) * s, 0.7 * s, 1.7 * s * randf_range(0.6, 1.2), randf_range(0.35, 0.8), DUST, DUST.darkened(0.08), 2.0, 3.5)
	Net.mute -= 1


func smoke(pos: Vector3, s: float) -> void:
	if Net.rec():
		Net.out("fx.smoke", [pos, s])
	Net.mute += 1
	ball(pos, Vector3(randf_range(-1, 1), randf_range(4, 7), randf_range(-1, 1)), 0.7 * s, 2.0 * s, 1.5, SOOT, SOOT.lightened(0.25), -1.0, 0.6)
	Net.mute -= 1


func steam(pos: Vector3) -> void:
	if Net.rec():
		Net.out("fx.steam", [pos])
	Net.mute += 1
	for i in 2:
		ball(pos, rnd(5.0) + Vector3.UP * 6.0, 0.6, 2.2, 0.7, WHITE, Color("#cfdbe2"), -2.0, 2.0)
	Net.mute -= 1


func jet(pos: Vector3, vel: Vector3, k: int) -> void:
	if Net.rec():
		Net.out("fx.jet", [pos, vel, k])
	Net.mute += 1
	for i in k:
		ball(pos + rnd(0.8), vel * randf_range(0.5, 1.4) + rnd(2.0), 1.3, 0.1, randf_range(0.14, 0.3), Color("#c9fbff"), Color("#39a8ff"))
	Net.mute -= 1


func boom(pos: Vector3, s: float) -> void:
	if Net.rec():
		Net.out("fx.boom", [pos, s])
	Net.mute += 1
	ball(pos, Vector3.ZERO, 2.2 * s, 0.2, 0.12, WHITE, WHITE)
	for i in int(6 + s * 3):
		var d := rnd(1.0)
		ball(pos + d * s * 0.4, d * 9.0 * sqrt(s), 1.1 * s * randf_range(0.6, 1.1), 0.1, randf_range(0.25, 0.55), FIRE, EMBER, 0.0, 3.0)
	for i in int(3 + s * 2):
		ball(pos + rnd(s * 0.6), rnd(4.0) + Vector3.UP * 5.0, 0.8 * s, 1.5 * s, randf_range(0.6, 1.2), SOOT, SOOT.lightened(0.2), -1.0, 1.6)
	for i in int(6 + s * 2):
		bar(pos, rnd(1.0).normalized() * randf_range(16, 34), 0.16, 1.8, randf_range(0.2, 0.5), FIRE)
	Net.mute -= 1


func slash(pos: Vector3, dir: Vector3) -> void:
	if Net.rec():
		Net.out("fx.slash", [pos, dir])
	Net.mute += 1
	var side := dir.cross(Vector3.UP).normalized()
	ball(pos, Vector3.ZERO, 2.4, 0.0, 0.1, WHITE, WHITE)
	for i in 12:
		bar(pos, (side * randf_range(-1.4, 1.4) + Vector3.UP * randf_range(-0.2, 0.9) + dir * 0.4) * 22.0, 0.16, 2.2, randf_range(0.12, 0.32), [WHITE, FIRE][i % 2])
	Net.mute -= 1


func debris(pos: Vector3, k: int) -> void:
	if Net.rec():
		Net.out("fx.debris", [pos, k])
	Net.mute += 1
	for i in k:
		bar(pos + rnd(1.0), rnd(1.0) * 14.0 + Vector3.UP * randf_range(6, 15), randf_range(0.25, 0.6), 0.7, randf_range(0.8, 1.6), [SOOT, Color("#8b95a1")][i % 2], 28.0)
	Net.mute -= 1


func _process(dt: float) -> void:
	_step(balls, dt)
	_step(bars, dt)
	var i := 0
	for p in balls:
		var k := p.t / p.life
		var s := lerpf(p.a, p.b, k) if p.b < p.a else lerpf(p.a, p.b, sqrt(k)) * (1.0 - maxf(0.0, k - 0.6) * 2.5)
		_bm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * maxf(s, 0.001)), p.pos))
		_bm.set_instance_color(i, p.c0.lerp(p.c1, k))
		i += 1
	_bm.visible_instance_count = i
	i = 0
	for p in bars:
		var w := p.a * (1.0 - p.t / p.life)
		_sm.set_instance_transform(i, _along(p.pos, p.vel, p.long, w))
		_sm.set_instance_color(i, p.c0)
		i += 1
	for t in tracers:
		if i >= MAX:
			break
		_sm.set_instance_transform(i, _along(t[0], t[1], t[2], t[3]))
		_sm.set_instance_color(i, t[4])
		i += 1
	_sm.visible_instance_count = i


func _along(pos: Vector3, dir: Vector3, long: float, w: float) -> Transform3D:
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var up := Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT
	var b := Basis.looking_at(d, up)
	return Transform3D(b * Basis.from_scale(Vector3(maxf(w, 0.002), maxf(w, 0.002), maxf(long, 0.01))), pos)


func _step(list: Array[P], dt: float) -> void:
	var i := list.size() - 1
	while i >= 0:
		var p := list[i]
		p.t += dt
		if p.t >= p.life:
			list[i] = list[-1]
			list.pop_back()
		else:
			p.vel *= maxf(0.0, 1.0 - p.drag * dt)
			p.vel.y -= p.grav * dt
			p.pos += p.vel * dt
		i -= 1
