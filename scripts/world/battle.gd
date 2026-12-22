class_name Battle
extends Node3D
## Shared rules of any fight: who is present, shots in flight, splash damage, camera shake.

const SHELL_GRAVITY := 20.0

signal mech_added(m: Mech)

class Shot:
	var vis := false             # a guest's copy of a host shot: it flies and looks, it never hurts
	var pos: Vector3
	var vel: Vector3
	var d: Dictionary
	var by: Mech
	var life: float
	var target: Mech
	var age := 0.0
	var trail := 0.0

var mechs: Array[Mech] = []
var shots: Array[Shot] = []
var fx: Fx
var bounds := 300.0
var camera: CamRig
var _next_id := 1


func _init() -> void:
	fx = Fx.new()
	add_child(fx)


func add_mech(b: Dictionary, pos: Vector3, yaw: float, opts: Dictionary) -> Mech:
	var m := Mech.new()
	m.battle = self
	m.net_id = _next_id
	_next_id += 1
	m.position = pos
	m.rotation.y = yaw
	add_child(m)
	m.setup(b, opts)
	m.model.plant()
	mechs.append(m)
	mech_added.emit(m)
	return m


## Online: the machine both games know by this number, or null.
func by_net_id(id: int) -> Mech:
	if id < 0:
		return null
	for m in mechs:
		if m.net_id == id and is_instance_valid(m):
			return m
	return null


func enemies(m: Mech) -> Array[Mech]:
	return mechs.filter(func(o: Mech) -> bool: return o.team != m.team and o.alive() and o.state != Mech.DOWN)


func ray(a: Vector3, b: Vector3, mask: int, skip: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask, skip)
	q.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(q)


func clear_line(a: Vector3, b: Vector3) -> bool:
	return ray(a, b, 1).is_empty()


func shake(pos: Vector3, amount: float) -> void:
	if Net.rec():
		Net.out("shake", [pos, amount])
	if camera:
		camera.shake_from(pos, amount)


func shoot(by: Mech, from: Vector3, dir: Vector3, d: Dictionary, target: Mech) -> void:
	by.fired += 1
	var s := Shot.new()
	s.pos = from
	s.vel = dir * d.speed
	s.d = d
	s.by = by
	s.target = target
	s.life = 8.0 if d.kind == "mortar" else (6.0 if d.kind == "missile" else d.range * 1.25 / d.speed)
	shots.append(s)
	if Net.rec():
		Net.out("shot", [from, s.vel, {"kind": d.kind, "dmg": d.dmg, "speed": d.speed, "range": d.range, "splash": d.get("splash", 0.0), "low": d.has("low")}, by.net_id, target.net_id if target else -1])


## A guest's copy of a shot the host fired: same flight, no damage.
func ghost_shot(from: Vector3, vel: Vector3, d: Dictionary, by: Mech, target: Mech) -> void:
	var s := Shot.new()
	s.vis = true
	s.pos = from
	s.vel = vel
	if d.splash <= 0.0:
		d.erase("splash")
	if not d.low:
		d.erase("low")
	s.d = d
	s.by = by
	s.target = target
	s.life = 8.0 if d.kind == "mortar" else (6.0 if d.kind == "missile" else d.range * 1.25 / d.speed)
	shots.append(s)


func _physics_process(dt: float) -> void:
	var i := shots.size() - 1
	while i >= 0:
		if _fly(shots[i], dt):
			shots[i] = shots[-1]
			shots.pop_back()
		i -= 1
	fx.tracers.clear()
	for s in shots:
		var heavy: bool = s.d.dmg > 100.0
		var col := Color("#ffe38a") if s.d.kind == "gun" else Color("#ffffff")
		if s.d.has("splash") and s.d.kind == "gun":
			col = Color("#ff8fc0")
		fx.tracers.append([s.pos, s.vel, clampf(s.d.speed * 0.018, 1.0, 9.0), 0.75 if heavy and s.d.kind != "rail" else (0.35 if s.d.kind != "gun" else 0.2), col])


func _fly(s: Shot, dt: float) -> bool:
	s.age += dt
	if s.age > s.life:
		if s.d.has("splash") and not s.vis:
			_burst(s, s.pos)
		return true
	match s.d.kind:
		"mortar":
			s.vel.y -= SHELL_GRAVITY * dt
		"missile":
			if s.age > 0.35 and s.target and is_instance_valid(s.target) and s.target.alive() and is_instance_valid(s.by) and s.by.tracking and s.by.lock_on == s.target:   # guided only while the shooter keeps tracking
				var want := (s.target.center() + s.target.velocity * 0.25 - s.pos).normalized()
				s.vel = s.vel.normalized().slerp(want, clampf(dt * 2.6, 0.0, 1.0)) * minf(s.vel.length() + 40.0 * dt, 95.0)
			elif s.age > 0.35:
				s.vel.y -= 9.0 * dt
			s.trail -= dt
			if s.trail < 0.0 and not s.vis:
				s.trail = 0.045
				fx.ball(s.pos, Vector3.ZERO, 0.5, 1.0, 0.5, Fx.WHITE, Color("#c9ccd4"))
	var to := s.pos + s.vel * dt
	var h := ray(s.pos, to, 5, s.by.hitboxes if is_instance_valid(s.by) else ([] as Array[RID]))
	if s.d.kind == "rail" and not s.vis:
		fx.bar(s.pos, s.vel * 0.02, 0.5, s.vel.length() * dt, 0.28, Color("#bff6ff"), 0.0)
	s.pos = to
	if h.is_empty():
		return false
	if s.vis:
		# the host decides what was hit and sends the sparks; only the city's walls react here too
		var map: Variant = get("terrain")
		if s.d.has("splash"):
			if map and map.has_method("blast"):
				map.blast(h.position, s.d.splash, s.d.dmg)
		elif h.collider.has_meta("bld") and map:
			map.hurt(h.collider, s.d.dmg)
		return true
	var by: Mech = s.by if is_instance_valid(s.by) else null
	if s.d.has("splash"):
		_burst(s, h.position)
	elif h.collider.has_meta("mech"):
		var m: Mech = h.collider.get_meta("mech")
		if by and m.team == by.team:
			return false
		var fall := 1.0 if s.d.kind == "rail" else clampf(1.35 - s.age * s.d.speed / s.d.range, 0.35, 1.0)
		if by:
			by.landed += 1
		m.take_hit(h.collider.get_meta("comp"), s.d.dmg * fall, s.d.stagger * fall, s.vel.normalized(), by)
		fx.spark(h.position, h.normal, 3)
		Sfx.play_at("hit", h.position, 4.0 if s.d.dmg > 100 else -5.0)
	else:
		fx.puff(h.position, h.normal)
		if h.collider.has_meta("bld"):
			get("terrain").hurt(h.collider, s.d.dmg)
	return true


func _burst(s: Shot, pos: Vector3) -> void:
	var r: float = s.d.splash
	fx.boom(pos, r * 0.32)
	Sfx.play_at("burst", pos, 0.0)
	shake(pos, r * 0.06)
	var by: Mech = s.by if is_instance_valid(s.by) else null
	var map: Variant = get("terrain")
	if map and map.has_method("blast"):
		map.blast(pos, r, s.d.dmg)
	for m in mechs:
		if not m.alive() or (by and m.team == by.team):
			continue
		# hit whichever part is closest to the blast
		var best := "body"
		var bd := 1e9
		for c in Mech.COMPS:
			if m.broken(c) or (c == "back" and m.build.back.id == "empty_back"):
				continue
			var dd := m.comp_pos(c).distance_to(pos)
			if dd < bd:
				bd = dd
				best = c
		if bd < r + 1.5:
			var k := clampf(1.25 - bd / (r + 1.5), 0.25, 1.0)
			m.take_hit(best, s.d.dmg * k, s.d.stagger * k, (m.center() - pos).normalized(), by)
