class_name PlayerPilot
extends Pilot
## Keyboard and mouse. WASD moves relative to the view, the mouse is the aim, and nothing else
## touches the aim. Every boost, vent and block lasts exactly as long as the pilot decides.

var rig: CamRig
var glide := true             # Ctrl: boosters along the ground, or walk
var burn := false             # F: assault boost
var locked: Mech = null       # chosen with Tab; otherwise whatever is nearest the crosshair
var _burning := false
var swap := 0                 # weapon-switch steps asked for since the last tick
var scoped := false
var _scan := 0.0
var _near: Mech = null
const FLICK := 0.07           # radians of quick mouse movement that switch the melee guard
const STICK := 0.03           # while locked on, this much mouse movement points the guard


func think(m: Mech, dt: float) -> void:
	var c := m.cmd
	if Net.typing:
		# the chat line is open: the Astra stands and holds fire while you type
		c.move = Vector3.ZERO
		c.dash = false; c.jump = false; c.brace = false; c.vent = false; c.reload = false
		c.light = false; c.heavy = false; c.guard = -2; c.swap = -1; c.assault = false; c.glide = false
		for s in c.fire:
			c.fire[s] = false
		return
	var ix := Input.get_axis("move_left", "move_right")
	var iz := Input.get_axis("move_back", "move_forward")
	var view := Basis(Vector3.UP, rig.yaw)
	c.move = (view * Vector3(ix, 0, -iz)).limit_length(1.0)
	c.aim = rig.gaze()
	c.brace = Input.is_action_pressed("brace")
	c.vent = Input.is_action_pressed("vent")
	c.reload = Input.is_action_just_pressed("reload")
	c.jump = Input.is_action_pressed("jump")
	c.dash = Input.is_action_just_pressed("dash")
	c.dash_dir = c.move if c.move.length() > 0.1 else view * Vector3.FORWARD
	var lmb := Input.is_action_pressed("fire_left")
	var rmb := Input.is_action_pressed("fire_right")
	var zoom: float = m.held().get("zoom", 1.0) if m.hand_slot != "" and m.drawn >= 1.0 else 1.0
	c.light = false
	c.heavy = false
	c.guard = -2
	var full := m.melee_mode() == Mech.FULL
	# melee lock-on: Tab locks (an enemy attacking you locks you on by itself). While locked the
	# view and torso stay on them, the mouse is the guard stick and WASD circles them
	var duel: Mech = null
	if full:
		if locked == null:
			var foe := m.incoming()
			if not foe.is_empty():
				locked = foe.by
		if locked and is_instance_valid(locked) and locked.alive() and locked.state == Mech.UP and locked.global_position.distance_to(m.global_position) < Mech.LOCK_RANGE:
			duel = locked
	rig.lock = duel
	c.duel = duel
	if full:
		# a two-handed melee weapon: left button is a light attack, right button a heavy one, from
		# the guard side. Attacking into an attack about to land parries it
		if duel:
			c.aim = duel.center()
			var st: Vector2 = rig.stick
			if st.length() > STICK:
				c.guard = Mech.TOP if st.y < -absf(st.x) * 0.8 else (Mech.LEFT if st.x < 0.0 else Mech.RIGHT)
		else:
			var f: Vector2 = rig.flick
			if f.length() > FLICK:
				c.guard = Mech.TOP if f.y < -absf(f.x) * 0.8 else (Mech.LEFT if f.x < 0.0 else Mech.RIGHT)
				rig.flick = Vector2.ZERO
		c.light = Input.is_action_just_pressed("fire_left")
		c.heavy = Input.is_action_just_pressed("fire_right")
		c.fire.arm_l = false
		c.fire.arm_r = false
		scoped = false
	elif m.two_hands():
		# both hands on one weapon: left button fires it, right button looks through the scope
		c.fire.arm_l = lmb and m.hand_slot == "arm_l"
		c.fire.arm_r = lmb and m.hand_slot == "arm_r"
		scoped = rmb and zoom > 1.0
	else:
		c.fire.arm_l = lmb
		c.fire.arm_r = rmb
		scoped = Input.is_action_pressed("scope") and zoom > 1.0
	rig.zoom = zoom if scoped else 1.0
	c.swap = posmod(m.held_i + swap, m.rack.size()) if swap != 0 and m.rack.size() > 1 else -1
	while c.swap >= 0 and m.rack[c.swap].d.kind == "none":
		c.swap = posmod(c.swap + signi(swap), m.rack.size())
	swap = 0
	c.fire.back = Input.is_action_pressed("fire_back")

	if Input.is_action_just_pressed("assault") and not m.st.jets:
		Sfx.ui("deny", -10.0)
		burn = true           # flips back off below
	if Input.is_action_just_pressed("glide"):
		glide = not glide
		Sfx.ui("click")
	c.glide = glide and c.move.length() > 0.1
	if Input.is_action_just_pressed("assault"):
		burn = not burn
	if (_burning and not m.assaulting) or Input.is_action_just_pressed("move_back"):
		burn = false          # ran dry, braced, got knocked, or pulled back
	_burning = m.assaulting
	c.assault = burn

	for k in ["drive", "guns", "cool"]:
		if Input.is_action_just_pressed("pip_" + k):
			m.shift_power(k)
			Sfx.ui("click")
	if Input.is_action_just_pressed("pip_even"):
		m.pips = {"drive": 2, "guns": 2, "cool": 2}
		Sfx.ui("click")

	_scan -= dt
	if _scan <= 0.0:
		_scan = 0.12
		_near = _nearest(m)
	if Input.is_action_just_pressed("next_target"):
		locked = _cycle(m)
	if locked and (not is_instance_valid(locked) or not locked.alive()):
		locked = null
	c.focus = locked if locked else _near


func _angle(e: Mech) -> float:
	return (-Basis.from_euler(Vector3(rig.pitch, rig.yaw, 0)).z).angle_to(e.center() - rig.cam.global_position)


func _nearest(m: Mech) -> Mech:
	var best: Mech = null
	var ba := deg_to_rad(m.st.cone)
	for e in m.battle.enemies(m):
		if e.global_position.distance_to(m.global_position) > m.sensor_range():
			continue
		var a := _angle(e)
		if a < ba:
			ba = a
			best = e
	return best


func _cycle(m: Mech) -> Mech:
	var list := m.battle.enemies(m).filter(func(e: Mech) -> bool: return e.global_position.distance_to(m.global_position) < m.sensor_range())
	if list.is_empty():
		return null
	list.sort_custom(func(a: Mech, b: Mech) -> bool: return _angle(a) < _angle(b))
	Sfx.ui("lock", -10.0)
	if locked == null:
		return list[0]
	if list.size() == 1:
		return null
	return list[1] if list[0] == locked else list[0]
