class_name AIPilot
extends Pilot
## Drives rivals, allies and wild machines through the same controls a player has.
## skill 0..1 changes reaction time, tracking, lead, bursts and heat discipline. Nothing cheats:
## the pilot sees you a moment late, guesses where you are going, and loses you when you change
## direction, move across its view, or leave the ground.

var brain := "duelist"     # duelist, skirmisher, charger, stalker
var skill := 0.5
var home := Vector3.ZERO
var awake := true
var roamer := false         # lives in the open world: ignores you until close, forgets you when far
var notice := 85.0
var squad: Array = []      # the rest of a Doll platoon: they wake together
var no_go := 0.0           # Dolls will not follow anyone this close to the Oasis
var idle := false           # practice targets and tests: stand still
var drill := false          # practice targets: move, but never shoot
var target: Mech
var aim_comp := "body"

var _t := randf() * 10.0
var _pick := 0.0
var _orbit := 1.0
var _orbit_t := 0.0
var _los := false
var _los_t := 0.0
var _dodge := 0.0
var _err := Vector3.ZERO
var _roam := Vector3.ZERO
var _roam_t := 0.0
var _avoid := 0.0
var _avoid_t := 0.0
var _hop := 0.0
var _air := 0.0            # climbing for this much longer
var _burn := false         # assault boosting
var _cooling := false
var _seen: Array = []      # recent target positions and speeds, newest first
var _track := Vector3.ZERO # smoothed guess of the target velocity
var _miss := 0.0           # how badly the target has slipped the aim, in metres
var _swap_t := 0.0
var _open := false         # ram users: making room for another run
var _hooked := false
var _read_key := ""        # the enemy attack last looked at
var _read := false         # whether it was seen in time
var _react := 0.3
var _will_parry := false
var _next_atk := 0.0
var _guard_t := 0.0


static func make(b: String, s: float) -> AIPilot:
	var p := AIPilot.new()
	p.brain = b
	p.skill = clampf(s * [0.55, 1.0, 1.35][int(Game.options.difficulty)], 0.0, 1.0)
	return p


func think(m: Mech, dt: float) -> void:
	if not _hooked:
		_hooked = true
		m.took_hit.connect(func(_c: String, _d: float, _f: Vector3) -> void: _on_hit(m))
	_t += dt
	var c := m.cmd
	c.dash = false; c.vent = false; c.jump = false; c.brace = false; c.reload = false; c.glide = false; c.assault = false; c.move = Vector3.ZERO
	for s in c.fire:
		c.fire[s] = false
	c.light = false; c.heavy = false; c.guard = -2; c.duel = null
	if idle:
		awake = false
		return
	_pick -= dt
	if _pick <= 0.0 or target == null or not is_instance_valid(target) or not target.alive():
		_pick = 1.2
		_choose(m)
	if target == null or not awake:
		_wander(m, dt)
		return
	_fight(m, dt)


func _on_hit(m: Mech) -> void:
	if not awake:
		awake = true
		if m.last_hit_by:
			target = m.last_hit_by
	_dodge += 0.18 + skill * 0.3


func _choose(m: Mech) -> void:
	var best := 1e9
	var found: Mech = null
	for e in m.battle.enemies(m):
		var d := e.global_position.distance_to(m.global_position)
		if no_go > 0.0 and Vector2(e.global_position.x, e.global_position.z).length() < no_go:
			continue
		if roamer and not awake and (d > notice or not m.battle.clear_line(m.eye(), e.center())):
			continue
		if roamer and awake and d > 260.0:
			continue
		if d < best:
			best = d
			found = e
	if found:
		for o in squad:
			if is_instance_valid(o) and o != self and not o.awake and o.target == null:
				o.awake = true
				o.target = found
		if not awake:
			Sfx.play_at("roar" if m.wild else "restart", m.global_position, 4.0, 0.7 + 0.5 * randf())
		awake = true
	elif roamer:
		awake = false
	if target != found:
		_seen.clear()
		_miss = 6.0               # finding a new target takes a moment
	target = found
	aim_comp = "body"
	if randf() < skill * 0.5:
		aim_comp = ["legs", "arm_l", "arm_r", "legs"][randi() % 4]
	if target and target.broken(aim_comp):
		aim_comp = "body"


func _wander(m: Mech, dt: float) -> void:
	_roam_t -= dt
	if _roam_t <= 0.0:
		_roam_t = randf_range(5, 11)
		var a := randf() * TAU
		_roam = home + Vector3(cos(a), 0, sin(a)) * randf_range(8, 38)
	var to := _roam - m.global_position
	to.y = 0
	_go(m, to.normalized(), 0.45 if to.length() > 8.0 else 0.0, dt)
	m.cmd.focus = null
	m.cmd.aim = m.eye() - m.global_basis.z * 40.0 + m.global_basis.x * sin(_t * 0.7) * 16.0


func _fight(m: Mech, dt: float) -> void:
	var c := m.cmd
	var to := target.global_position - m.global_position
	var dist := Vector2(to.x, to.z).length()
	var dir := Vector3(to.x, 0, to.z).normalized()
	c.focus = target
	_los_t -= dt
	if _los_t <= 0.0:
		_los_t = 0.25
		_los = m.battle.clear_line(m.eye(), target.center())
		_err = Fx.rnd(1.0)

	# what do we still have, and how close do we want to be?
	var guns_left := false
	var blades := false
	var ram := false
	var reach := 0.0
	var speed := 260.0
	_pick_weapon(m, dist, dt)
	for s in ["arm_l", "arm_r"]:
		if m.gun_ready(s):
			var d: Dictionary = m.guns[s].d
			if d.kind == "melee":
				blades = true
				reach = maxf(reach, d.reach)
				ram = ram or d.has("thrust")
			else:
				guns_left = true
				speed = d.speed
	var doll := brain == "doll"
	var want := 45.0
	match brain:
		"doll": want = 15.0 if m.captain else 4.0
		"skirmisher": want = 62.0
		"charger", "stalker": want = 5.0
		"duelist":
			want = 6.0 if blades and not guns_left else (30.0 if blades else 58.0)
			if m.gun_ready("arm_l") and m.guns.arm_l.d.get("pellets", 0) > 0 or m.gun_ready("arm_r") and m.guns.arm_r.d.get("pellets", 0) > 0:
				want = 26.0
			if m.hand_slot != "" and m.held().has("two") and m.held().kind == "gun":
				want = 105.0
	if not guns_left and not blades:
		want = 6.0 if not m.gun_ready("back") else 70.0
	var hot: float = m.heat / m.st.heat_cap
	if hot > 0.75 and not target.state == Mech.DOWN:
		want = maxf(want, 45.0)
	if target.state == Mech.DOWN and (blades or want < 40.0):
		want = 5.0

	# movement: close or open the gap while circling
	_orbit_t -= dt
	if _orbit_t <= 0.0:
		_orbit_t = randf_range(1.6, 4.5)
		_orbit = -_orbit if randf() < 0.6 else _orbit
	var side := dir.cross(Vector3.UP) * _orbit
	var gap := clampf((dist - want) / 16.0, -1.0, 1.0)
	var circle := (1.0 - absf(gap)) * 1.0 + 0.35
	if brain == "charger":
		circle = 0.15 if dist > 16.0 else 0.0
	if not _los:
		gap = 1.0
		circle = 0.5
		var map: Variant = m.battle.get("terrain")
		if map and map.has_method("route"):
			dir = map.route(m.global_position, target.global_position)     # follow the streets
			side = Vector3.ZERO
	# a ram needs a run-up: after contact, open the distance and come again
	if ram and want < 12.0 and not doll:
		if dist < 9.0:
			_open = true
		elif dist > 24.0:
			_open = false
		if _open:
			gap = -1.0
			circle = 0.5
	_go(m, (dir * gap + side * circle).normalized(), 1.0, dt)
	c.glide = (skill > 0.3 or gap > 0.5) and m.energy > m.st.energy * 0.22
	if target.state == Mech.DOWN and dist < 7.0:
		c.move = Vector3.ZERO

	# aim: what the target was doing a moment ago, carried forward by guesswork
	_seen.push_front([target.comp_pos(aim_comp if dist < 90.0 else "body"), target.velocity])
	var late := int(lerpf(34.0, 11.0, skill))               # 0.57 s down to 0.18 s, in ticks
	if _seen.size() > late:
		_seen.resize(late)
	var saw: Array = _seen[-1]
	var believed: Vector3 = saw[1]
	# every change of direction throws the guess off, and settling back on takes time
	_miss += (believed - _track).length() * lerpf(0.055, 0.010, skill)
	_track = _track.lerp(believed, 1.0 - exp(-dt * lerpf(1.6, 5.0, skill)))
	_miss = clampf(_miss * exp(-dt * lerpf(0.9, 3.4, skill)), 0.0, 14.0)
	var across := (_track - dir * _track.dot(dir)).length()  # speed across the view
	var spread := lerpf(1.7, 0.20, skill) * (0.5 + dist * 0.028) + across * lerpf(0.13, 0.010, skill) + _miss
	if m.reeling:
		spread *= 1.6
	var drift := Vector3(sin(_t * 1.7) + sin(_t * 0.9 + 1.0), (sin(_t * 2.3) + sin(_t * 1.1)) * 0.5, cos(_t * 1.3) + cos(_t * 0.7)) * 0.6 + _err * 0.5
	var fly := dist / speed
	c.aim = saw[0] + _track * (late / 60.0 * lerpf(0.4, 0.95, skill) + fly * lerpf(0.3, 0.95, skill)) + drift * spread
	var off := m.aim_dir().angle_to(c.aim - m.eye())
	# nobody holds the trigger forever: bursts, with longer breaths for weaker pilots
	var beat := fmod(_t, 3.4)
	var burst := beat < lerpf(0.75, 2.3, skill)

	# weapons
	var cool_enough := hot < lerpf(0.97, 0.80, skill)
	for s in Mech.GUN_SLOTS:
		if not m.gun_ready(s):
			continue
		var g: Dictionary = m.guns[s]
		var d: Dictionary = g.d
		match d.kind:
			"gun":
				var tol := 0.10 if d.get("pellets", 0) > 0 else 0.05
				c.fire[s] = _los and off < tol + 2.0 / maxf(dist, 8.0) * 0.5 and dist < d.range * (0.75 if d.get("pellets", 0) > 0 else 1.0) and (cool_enough or target.state == Mech.DOWN) and burst
			"rail":
				if _los and hot < 0.65 and m.energy > d.energy * 0.6:
					c.fire[s] = not (g.charge >= 1.0 and off < 0.02 + 1.4 / maxf(dist, 10.0))
					c.brace = g.charge > 0.55 and dist > 35.0
			"missile":
				c.fire[s] = m.tracking and dist > 18.0 and cool_enough and beat < 0.8
			"mortar":
				c.fire[s] = dist > (18.0 if d.has("low") else 32.0) and dist < d.range * 0.9 and off < 0.12 and fmod(_t, 7.0) < 1.0 + skill
			"melee":
				# a blade beside a gun: simple attacks when in reach
				c.fire[s] = dist < d.reach + 3.0 and off < 0.6 and m.atk.is_empty() and m.recover <= 0.0 and randf() < (0.6 + skill * 2.0) * dt
	if m.melee_mode() == Mech.FULL and not drill:
		c.duel = target if dist < Mech.LOCK_RANGE and target.state == Mech.UP else null
		_duel(m, dist, dt)

	if drill:
		for s in c.fire:
			c.fire[s] = false
		c.light = false; c.heavy = false

	# boosters: dodge when shot at, close the gap when charging
	_dodge = maxf(0.0, _dodge - dt * 0.5)
	var spare: bool = m.energy > m.st.energy * 0.35 and hot < 0.75 and m._push.length() < m.st.dash * 0.35
	if doll:
		# Dolls never dodge. They only lunge at whatever is in front of them
		if dist > 6.0 and dist < 34.0 and _los and off < 0.3 and m.energy > 16.0 and randf() < (0.35 + skill) * dt:
			c.dash = true
			c.dash_dir = dir
	elif m.reeling and m.energy > 20.0 and randf() < (1.0 + skill * 7.0) * dt:
		c.dash = true
		c.dash_dir = side
	elif spare:
		var threat := _threat(m, dist)
		if threat and randf() < (0.15 + skill * skill * 9.0) * dt:
			c.dash = true
			c.dash_dir = side - dir * (0.3 if want > 20.0 else -0.4)
		elif _dodge > 0.55 and randf() < (0.15 + skill * 2.2) * dt:
			_dodge = 0.0
			_orbit = [-1.0, 1.0][randi() % 2]
			c.dash = true
			c.dash_dir = dir.cross(Vector3.UP) * _orbit + dir * gap * 0.5
		elif blades and want < 12.0 and not _open and dist > reach and dist < 34.0 and _los and off < 0.3 and randf() < (0.5 + skill * 2.2) * dt:
			c.dash = true
			c.dash_dir = dir
	# long gaps are closed with an assault boost
	if _burn:
		_burn = dist > 7.0 and _los and hot < 0.8 and m.energy > 8.0 and off < 0.6
	elif blades and want < 12.0 and not _open and dist > 24.0 and _los and off < 0.15 and m.energy > m.st.energy * 0.6 and hot < 0.5 and randf() < (0.3 + skill) * dt:
		_burn = true
	c.assault = _burn
	# vent until actually cool, but only with some room
	if _cooling:
		_cooling = hot > 0.3 and dist > 16.0
	elif hot > lerpf(0.9, 0.75, skill) and dist > (34.0 if skill > 0.4 else 0.0):
		_cooling = true
	c.vent = _cooling
	# take to the air now and then: over cover, or to be harder to track
	_hop -= dt
	_air -= dt
	if _hop < 0.0:
		_hop = randf_range(2.5, 7.0) / (0.5 + skill)
		if not _los or (not m.wild and m.energy > m.st.energy * 0.6 and randf() < skill):
			_air = randf_range(0.4, 1.1)
	c.jump = _air > 0.0 and m.energy > 12.0 and not doll and not (m.melee_mode() == Mech.FULL and dist < 40.0)
	# clever pilots move power around
	if skill > 0.4 and not doll and fmod(_t, 1.0) < dt:
		m.shift_power("cool" if hot > 0.6 else ("drive" if want < 12.0 and dist > 25.0 else "guns"))


## Carried weapons: blade when close, the longest gun when far, anything loaded over anything empty.
func _pick_weapon(m: Mech, dist: float, dt: float) -> void:
	m.cmd.swap = -1
	_swap_t -= dt
	if m.hand_slot == "" or m.rack.size() < 2 or _swap_t > 0.0:
		return
	_swap_t = lerpf(1.4, 0.5, skill)
	var best := m.held_i
	var score := -1e9
	for i in m.rack.size():
		var d: Dictionary = m.rack[i].d
		if d.kind == "none":
			continue
		var v := 0.0
		if d.kind == "melee":
			v = 60.0 if dist < d.reach + 11.0 else -20.0
		else:
			v = 30.0 - absf(dist - (110.0 if d.has("two") else 45.0)) * 0.3
			if m.rack[i].mag == 0:
				v -= 40.0
		if i == m.held_i:
			v += 8.0
		if v > score:
			score = v
			best = i
	if best != m.held_i:
		m.cmd.swap = best


func _threat(m: Mech, dist: float) -> bool:
	for s in ["arm_l", "arm_r"]:
		if not target.atk.is_empty() and target.atk.target == m and target.melee_mode() != Mech.FULL:
			return true
		if target.guns[s].charge > 0.8:
			return true
	for s in m.battle.shots:
		if s.by != m and s.d.dmg > 40.0 and s.pos.distance_to(m.center()) < 32.0 and s.vel.normalized().dot((m.center() - s.pos).normalized()) > 0.95:
			return true
	return false


## Move in a world direction, stepping around obstacles.
func _go(m: Mech, dir: Vector3, throttle: float, dt: float) -> void:
	_avoid_t -= dt
	if _avoid_t <= 0.0:
		_avoid_t = 0.2
		_avoid = move_toward(_avoid, 0.0, 0.35)
		var from := m.global_position + Vector3.UP * 4.0
		var h := m.battle.ray(from, from + dir.rotated(Vector3.UP, _avoid) * 17.0, 1)
		if not h.is_empty() and h.normal.y < 0.6:
			var left := m.battle.ray(from, from + dir.rotated(Vector3.UP, 0.9) * 24.0, 1).is_empty()
			var right := m.battle.ray(from, from + dir.rotated(Vector3.UP, -0.9) * 24.0, 1).is_empty()
			_avoid = clampf(_avoid + (0.7 if left and (not right or _avoid >= 0.0) else -0.7), -1.7, 1.7)
	if Vector2(m.global_position.x, m.global_position.z).length() > m.battle.bounds * 0.92:
		dir = (dir * 0.3 - m.global_position.normalized()).normalized()
	var d := dir.rotated(Vector3.UP, _avoid)
	m.cmd.move = d * throttle


## Two-handed melee, For Honor style. The pilot sees an attack coming a moment late and may or
## may not read its side in time; the best also parry. When nothing is coming, it attacks where
## the target's guard is not, and punishes a target that has been knocked open.
func _duel(m: Mech, dist: float, dt: float) -> void:
	var c := m.cmd
	var doll := brain == "doll"
	var foe := m.incoming()
	if not foe.is_empty():
		var key := "%d:%d" % [foe.by.get_instance_id(), foe.id]
		if key != _read_key:
			_read_key = key
			_read = randf() < (lerpf(0.08, 0.4, skill) if doll else lerpf(0.3, 0.92, skill))
			_will_parry = not doll and randf() < skill * 0.4
			_react = lerpf(0.5, 0.17, skill) + randf() * 0.1
		if _read and foe.t >= _react:
			c.guard = foe.side
			if _will_parry and m.guard == foe.side and foe.left <= Mech.PARRY_WIN * 0.8:
				c.heavy = true
				_will_parry = false
		return
	_guard_t -= dt
	if _guard_t <= 0.0:
		_guard_t = randf_range(0.8, 2.4) * (1.8 if doll else 1.0)
		c.guard = [Mech.LEFT, Mech.TOP, Mech.RIGHT][randi() % 3]
	_next_atk -= dt
	var slot := m.hand_slot if m.hand_slot != "" else "arm_r"
	var reach: float = m.guns[slot].d.get("reach", 6.0)
	if dist > reach + 2.0 or not m.atk.is_empty() or m.recover > 0.0 or m.energy < 20.0:
		return
	var open: bool = target.opened > 0.0 or target.reeling
	if _next_atk > 0.0 and not (open and randf() < skill * 4.0 * dt):
		return
	_next_atk = randf_range(0.5, 1.6) / (0.6 + skill) * (1.7 if doll else 1.0)
	var dirs := [Mech.LEFT, Mech.TOP, Mech.RIGHT]
	if target.melee_mode() == Mech.FULL and target.can_guard() and randf() < skill:
		# their guard covers attacks from our -guard side: come from anywhere else
		dirs.erase(-target.guard)
	var d: int = dirs[randi() % dirs.size()]
	c.guard = d
	if open or randf() < (0.25 if doll else 0.35):
		c.heavy = true
	else:
		c.light = true
