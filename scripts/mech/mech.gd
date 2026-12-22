class_name Mech
extends CharacterBody3D
## The simulation of one machine. Players, rivals and wild beasts all use this same class;
## the only difference is which Pilot fills in `cmd` each tick. For online play, a network
## pilot would fill in the same Cmd from received packets.
##
## House rules, so that skill decides fights:
##  - The pilot never loses control. No stuns, no canned attacks, no cooldown on movement.
##  - Every limit is something the pilot manages: energy, heat, balance, momentum, ammunition.
##  - Shots leave exactly where the barrel points. Nothing about a hit is rolled.
##  - Ranged weapons are never blocked or parried.
##
## Melee is the one place with committed swings, like For Honor. A melee weapon held in both
## hands (or two bare fists) fights properly: a guard in three directions, light and heavy
## attacks from those directions, and parries. A melee weapon next to a gun can only make
## simple attacks and a soft block.

signal part_broken(mech: Mech, comp: String)
signal fell(mech: Mech)
signal finished(mech: Mech, by: Mech, taken: bool)
signal landed_hit(target: Mech, comp: String, dmg: float)
signal took_hit(comp: String, dmg: float, from: Vector3)
## block, soft, parry (this machine did it) and blocked, parried (it was done to this machine's attack)
signal melee_event(kind: String, other: Mech)

## DOWN: a Doll captain disabled with its core exposed. It never gets up again; it can be towed home.
enum { UP, DOWN, DEAD, TAKEN }

const GRAVITY := 38.0
const COMPS := ["body", "head", "legs", "arm_l", "arm_r", "back"]
const GUN_SLOTS := ["arm_l", "arm_r", "back"]
const CAPTURE_AT := 0.35
const GRIP_BACK := 0.40          # share of balance at which the legs find their footing again
const PELLETS: Array[Vector2] = [Vector2(0, 1.2), Vector2(-1.1, -0.6), Vector2(1.1, -0.6), Vector2(0, 3.4), Vector2(2.7, 2.1), Vector2(3.3, -0.8), Vector2(1.5, -3.1), Vector2(-1.5, -3.1), Vector2(-3.3, -0.8), Vector2(-2.7, 2.1)]


class Cmd:
	var move := Vector3.ZERO     # world direction, length 0..1. Works in any direction, on foot or in the air
	var aim := Vector3.ZERO      # world point the torso should face
	var glide := false           # boosters carry the mech along the ground
	var assault := false         # full burn along the aim
	var dash := false            # quick boost, on the tick it is pressed
	var dash_dir := Vector3.ZERO
	var jump := false            # held: climb
	var brace := false
	var vent := false            # held
	var reload := false
	var swap := -1               # rack index to bring up, or -1
	var fire := {"arm_l": false, "arm_r": false, "back": false}
	var focus: Mech = null       # what the sensors should follow
	var guard := -2              # melee guard: -1 left, 0 top, 1 right; -2 keeps the current one
	var light := false           # melee, on the tick it is pressed
	var heavy := false
	var duel: Mech = null        # melee lock-on: face this enemy, guard against it


var build := {}
var st := {}
var wild := false                # a Doll, rather than a human pilot
var captain := false             # a slit-eyed Doll: the only kind that can become an Astra
var towed_by: Mech = null
var towing: Mech = null
var species := ""
var team := 0
var title := "Mech"
var paint: Array = []
var pilot: Pilot
var cmd := Cmd.new()
var model: MechModel
var battle: Battle
var hitboxes: Array[RID] = []

var hp := {}
var hp_max := {}
var state := UP
var heat := 0.0
var energy := 0.0
var balance := 0.0
var pips := {"drive": 2, "guns": 2, "cool": 2}
var torso_yaw := 0.0             # relative to the legs
var torso_pitch := 0.0
var guns := {}
var rack: Array = []             # state of every carried weapon; guns[hand_slot] is one of these
var held_i := 0
var hand_slot := ""              # the arm that holds the active weapon, "" if there is no hand left
var drawn := 1.0                 # 0 just switched .. 1 weapon is up
var lock_on: Mech = null
var tracking := false            # lock_on is inside the cone right now
var venting := false
var bracing := false
var gliding := false
var assaulting := false
var reeling := false             # balance gone: legs skid until it is won back
var on_ground := true
var last_hit_by: Mech = null
var boosts := 0

## Melee. FULL: a two-handed weapon or two fists. SOFT: a blade or fist beside a gun.
enum { NO_MELEE, SOFT, FULL }
const LEFT := -1
const TOP := 0
const RIGHT := 1
const LIGHT_W := 0.5             # wind-up of a light attack, seconds
const HEAVY_W := 0.95
const SOFT_W := 0.6
const PARRY_WIN := 0.25          # a parry must come this close to the impact
const GUARD_ARC := 75.0          # a guard only covers attacks from in front, degrees
var guard := TOP                 # in this mech's own frame: LEFT means its left side
var atk := {}                    # the attack being wound up: dir, heavy, soft, t, wind, slot, target
var recover := 0.0               # after an attack: no new attack, no guard
var opened := 0.0                # after being parried: no attack, no guard
var _atk_id := 0
const LOCK_RANGE := 45.0         # melee lock-on holds out to here
var duel: Mech = null            # locked on in two-handed melee: torso and swings follow this enemy

## Online: every machine has a number both games agree on. On a guest every machine is a puppet
## that follows the host's snapshots instead of simulating.
const NET_LEN := 38
var net_id := -1
var puppet := false
var _net_have := false
var _net_pos := Vector3.ZERO
var _net_vel := Vector3.ZERO
var _net_yaw := 0.0
var _net_torso := Vector2.ZERO
var _gone := {}
var _net_age := 0.0
var fired := 0                   # shots and hits, for the accuracy readout
var landed := 0

var _walk := Vector3.ZERO
var _push := Vector3.ZERO
var _calm := 0.0
var _jump_was := false
var _smoke := 0.0
var _flash := {}
var _los := false
var _puff := 0.0


func setup(b: Dictionary, opts := {}) -> void:
	build = b
	st = Parts.stats(b)
	wild = opts.get("wild", false)
	captain = opts.get("captain", false)
	species = opts.get("species", "")
	team = opts.get("team", 0)
	title = opts.get("title", "Mech")
	pilot = opts.get("pilot", null)
	collision_layer = 2
	collision_mask = 3
	floor_max_angle = deg_to_rad(52)
	floor_snap_length = 1.6
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 2.0
	cap.height = 7.6
	cs.shape = cap
	cs.position.y = 3.8
	add_child(cs)
	model = MechModel.new()
	add_child(model)
	paint = opts.get("paint", ["#f1ede2", "#ff5a36"])
	model.build(b, paint, self)
	model.footfall.connect(_on_step)
	for c in COMPS:
		hp_max[c] = maxf(1.0, Parts.DB[b[c].id].hp * b[c].q * opts.get("tough", 1.0))
		hp[c] = hp_max[c]
	energy = st.energy
	balance = st.balance
	for s in GUN_SLOTS:
		guns[s] = _load(Parts.DB[b[s].id])
	# hands carry whatever is in the rack
	for s in ["arm_r", "arm_l"]:
		if Parts.DB[b[s].id].kind == "hand":
			guns[s] = _load({"kind": "none", "name": "Support hand"})
			if hand_slot == "":
				hand_slot = s
	if hand_slot != "":
		for h in Parts.HELD:
			if Parts.DB[b[h].id].kind != "none":
				rack.append(_load(Parts.DB[b[h].id]))
		if rack.is_empty():
			# nothing to hold: every hand becomes a fist, like a Doll's
			for s in ["arm_l", "arm_r"]:
				if Parts.DB[b[s].id].kind == "hand":
					guns[s] = _load(Parts.fist(b[s].id))
					model.kinds[s] = "melee"
			hand_slot = ""
		else:
			guns[hand_slot] = rack[0]
			model.show_held(0, rack[0].d.kind)


## Fresh, fully loaded state for one weapon.
func _load(d: Dictionary) -> Dictionary:
	var g := {"d": d, "mag": 0, "ammo": 0, "belt": st.belt and d.has("belt"), "hot": 0.0, "wait": 0.0, "reload": 0.0, "charge": 0.0, "burst": 0, "burst_t": 0.0, "held": false}
	_fill(g)
	return g


func _fill(g: Dictionary) -> void:
	g.mag = g.d.get("mag", 0)
	g.ammo = g.d.get("ammo", 0)
	if g.belt:
		g.mag = int((g.mag + g.ammo) * 1.5)   # one long belt, nothing to change
		g.ammo = 0


func two_hands() -> bool:
	return Parts.DB[build.arm_l.id].kind == "hand" and Parts.DB[build.arm_r.id].kind == "hand" and not broken("arm_l") and not broken("arm_r")


func held() -> Dictionary:
	return rack[held_i].d if hand_slot != "" else {}


## Bring up another carried weapon. Everything else keeps working while it swings up, and you
## can change your mind halfway. Stowed weapons reload themselves in the rack, slowly.
func switch_weapon(i: int) -> void:
	if hand_slot == "" or i == held_i or i < 0 or i >= rack.size() or broken(hand_slot):
		return
	var g: Dictionary = rack[held_i]
	g.charge = 0.0; g.burst = 0; g.reload = 0.0
	atk = {}
	held_i = i
	rack[i].reload = 0.0
	guns[hand_slot] = rack[i]
	drawn = 0.0
	model.show_held(i, rack[i].d.kind)
	Sfx.play_at("equip", global_position, -4.0, 1.2)


## How fast the torso can aim with what is in its hands.
func handling() -> float:
	if hand_slot == "":
		return 1.0
	var d := held()
	var k: float = lerpf(1.0, d.get("handling", 1.0), drawn)
	if two_hands():
		return k * 1.12
	return k * (0.65 if d.has("two") else 1.0)


func _lose_hand() -> void:
	model.drop_held(held_i)
	var other := "arm_l" if hand_slot == "arm_r" else "arm_r"
	if Parts.DB[build[other].id].kind != "hand" or broken(other):
		hand_slot = ""
		return
	hand_slot = other
	model.hand_slot = other
	rack[held_i] = _load({"kind": "none", "name": "Lost"})
	for i in rack.size():
		if rack[i].d.kind != "none":
			held_i = i
			guns[other] = rack[i]
			drawn = 0.0
			model.show_held(i, rack[i].d.kind)
			return
	rack.append(_load(Parts.fist(build[other].id)))
	held_i = rack.size() - 1
	guns[other] = rack[held_i]
	model.show_held(-1, "melee")


func alive() -> bool:
	return state != DEAD and state != TAKEN


func eye() -> Vector3:
	return global_position + Vector3.UP * (model.hip.position.y + 2.6)


func center() -> Vector3:
	return global_position + Vector3.UP * (model.hip.position.y + 1.6)


func aim_basis() -> Basis:
	return Basis.from_euler(Vector3(torso_pitch, rotation.y + torso_yaw, 0))


func aim_dir() -> Vector3:
	return aim_basis() * Vector3.FORWARD


func comp_pos(c: String) -> Vector3:
	match c:
		"head": return model.head.global_position
		"arm_l", "arm_r": return model.arm[c].global_position + Vector3.DOWN
		"legs": return global_position + Vector3.UP * 2.0
		"back": return model.back.global_position
	return center()


func ratio(c := "body") -> float:
	return clampf(hp[c] / hp_max[c], 0.0, 1.0)


func broken(c: String) -> bool:
	return hp[c] <= 0.0


func can_be_taken() -> bool:
	return captain and state == DOWN


func over_limit() -> bool:
	return heat > st.heat_cap


func gun_ready(s: String) -> bool:
	return guns[s].d.kind != "none" and not broken(s) and (guns[s].d.kind == "melee" or guns[s].mag + guns[s].ammo > 0)


func speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func power(k: String) -> float:
	var p: int = pips[k]
	return (0.6 + 0.2 * p) if k == "cool" else (0.7 + 0.15 * p)


## Moves one unit of power toward a system, taking it from the fullest other one.
func shift_power(k: String) -> void:
	if pips[k] >= 4:
		return
	var from := ""
	for o in pips:
		if o != k and pips[o] > 0 and (from == "" or pips[o] > pips[from]):
			from = o
	if from != "":
		pips[from] -= 1
		pips[k] += 1


func _physics_process(dt: float) -> void:
	if puppet:
		if pilot and alive():
			pilot.think(self, dt)
		_puppet_step(dt)
		_animate(dt)
		return
	if alive():
		if pilot:
			pilot.think(self, dt)
		_systems(dt)
		if state == UP:
			_torso(dt)
			_track()
			for s in GUN_SLOTS:
				_gun(s, dt)
			_melee(dt)
	else:
		_smoke -= dt
		if _smoke < 0.0 and state == DEAD:
			_smoke = 0.22
			battle.fx.smoke(center() + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), 1.6)
	_move(dt)
	_animate(dt)


func _systems(dt: float) -> void:
	_calm = maxf(0.0, _calm - dt)
	var cool: float = st.cooling
	if broken("back"):
		cool -= guns.back.d.get("cooling", 0.0)
	heat -= cool * power("cool") * dt
	# energy comes back best with your feet on the ground and your boosters off
	var k := 1.0 if on_ground else 0.45
	if gliding:
		k *= 0.6
	if assaulting:
		k = 0.0
	if over_limit():
		k *= 0.5
	energy = minf(st.energy, energy + st.regen * power("guns") * k * dt)
	bracing = cmd.brace and on_ground and state == UP
	if cmd.swap >= 0:
		switch_weapon(cmd.swap)
	drawn = minf(1.0, drawn + dt / 0.35)
	for s in GUN_SLOTS:
		guns[s].hot = maxf(0.0, guns[s].hot - 0.17 * power("cool") * dt)
	for i in rack.size():
		var g: Dictionary = rack[i]
		if i != held_i and g.d.has("feed") and g.mag < g.d.mag and g.ammo > 0:
			g.reload = g.d.reload * 1.7 if g.reload <= 0.0 else g.reload - dt
			if g.reload <= 0.0:
				var n: int = 1 if g.d.feed == "shell" else mini(g.d.mag - g.mag, g.ammo)
				g.mag += n
				g.ammo -= n

	if state == DOWN:
		balance = 0.0
	elif _calm <= 0.0 or reeling:
		balance = minf(st.balance, balance + st.balance_regen * (2.2 if bracing else 1.0) * (0.75 if gliding else 1.0) * dt)
	if reeling and balance >= st.balance * GRIP_BACK:
		reeling = false

	# venting lasts exactly as long as you hold it
	var was := venting
	venting = cmd.vent and state == UP and heat > 0.0
	if venting:
		heat -= 42.0 * dt
		if not was:
			Sfx.play_at("vent", global_position)
		if Engine.get_physics_frames() % 5 == 0:
			battle.fx.steam(center() + global_basis * Vector3(randf_range(-1.5, 1.5), 1.0, 1.5))
	heat = clampf(heat, 0.0, st.heat_cap * 1.6)
	# past the limit nothing switches off, but the core cooks
	if over_limit():
		hp.body = maxf(1.0, hp.body - (heat - st.heat_cap) * 3.0 * dt)
		model.set_hurt("body", 1.0 - ratio())
		if Engine.get_physics_frames() % 7 == 0:
			battle.fx.smoke(center(), 0.7)


func _torso(dt: float) -> void:
	var to := cmd.aim - eye()
	if duel:
		to = duel.center() - eye()
	if to.length_squared() < 1.0:
		return
	var yaw := atan2(-to.x, -to.z)
	var arc := deg_to_rad(st.torso_arc)
	var want := clampf(wrapf(yaw - rotation.y, -PI, PI), -arc, arc)
	var rate := deg_to_rad(st.torso_rate) * handling() * (3.0 if duel else 1.0)
	torso_yaw = _slew(torso_yaw, want, rate, dt)
	var pitch := clampf(atan2(to.y, Vector2(to.x, to.z).length()), deg_to_rad(-45), deg_to_rad(60))
	torso_pitch = _slew(torso_pitch, pitch, rate * 0.9, dt)


## Turns at up to `rate`, easing in over the last few degrees so heavy torsos settle rather than snap.
func _slew(cur: float, want: float, rate: float, dt: float) -> float:
	var d := want - cur
	return cur + clampf(d * 14.0, -rate, rate) * dt if absf(d) > 0.0005 else want


# ------------------------------------------------------------------ movement

## The legs look after themselves: they step toward the movement, or walk it backwards,
## whichever keeps the torso able to reach the aim.
func _turn_legs(dt: float) -> void:
	var gaze := rotation.y + torso_yaw
	var to := (duel.center() if duel else cmd.aim) - eye()
	if to.length_squared() > 1.0:
		gaze = atan2(-to.x, -to.z)
	var want := rotation.y
	if cmd.move.length() > 0.1:
		want = atan2(-cmd.move.x, -cmd.move.z)
		if absf(wrapf(want - gaze, -PI, PI)) > deg_to_rad(100):
			want += PI
	elif absf(wrapf(gaze - rotation.y, -PI, PI)) > 0.5:
		want = gaze
	else:
		return
	var reach := deg_to_rad(st.torso_arc) * 0.8
	want = gaze + clampf(wrapf(want - gaze, -PI, PI), -reach, reach)
	var rate := deg_to_rad(st.turn) * 2.2 * power("drive") * (0.55 if broken("legs") else 1.0)
	var step := clampf(wrapf(want - rotation.y, -PI, PI) * 9.0, -rate, rate) * dt
	rotate_y(step)
	var arc := deg_to_rad(st.torso_arc)
	torso_yaw = clampf(torso_yaw - step, -arc, arc)   # the torso is stabilised: turning legs don't drag the aim


## A disabled captain on a cable slides along behind whoever is towing it.
func _dragged(dt: float) -> void:
	var t := towed_by
	var anchor := t.global_position + t.global_basis.z * 15.0
	var to := anchor - global_position
	to.y = 0.0
	var v := to * 2.6 if to.length() > 2.0 else Vector3.ZERO
	velocity = Vector3(v.x, velocity.y - GRAVITY * dt, v.z).limit_length(60.0)
	if to.length() > 3.0:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), dt * 3.0)
	if speed() > 4.0 and Engine.get_physics_frames() % 4 == 0:
		battle.fx.dust(global_position + Vector3.UP * 0.5, 2, 1.2)
	move_and_slide()
	on_ground = is_on_floor()


## How much a tow slows its puller: light frames feel a heavy body.
func tow_drag() -> float:
	return 1.0 if towing == null else clampf(1.0 - towing.st.mass * 0.55 / st.mass, 0.45, 0.85)


func _move(dt: float) -> void:
	if towed_by:
		_dragged(dt)
		return
	var active := state == UP
	if towing and (not is_instance_valid(towing) or not towing.can_be_taken()):
		towing = null
	var b: Dictionary = Parts.DB[build.booster.id]
	var legs_ok := not broken("legs")
	var jets: bool = st.jets
	var light: float = st.agility      # 0 stomps, 1 dances
	var mv := cmd.move.limit_length(1.0) if active else Vector3.ZERO
	mv.y = 0.0
	if active and not (reeling and on_ground):
		_turn_legs(dt)

	# --- assault boost: fly where you aim, steer by aiming
	if assaulting and (not active or not cmd.assault or bracing or reeling or energy <= 0.0):
		assaulting = false
		_walk = Vector3.ZERO
		_push = Vector3(velocity.x, 0, velocity.z)
	elif not assaulting and active and jets and cmd.assault and energy > 12.0 and not reeling:
		assaulting = true
		if on_ground:
			velocity.y = 6.0
		Sfx.play_at("dash", global_position, 3.0, 0.7)
	if assaulting:
		energy = maxf(0.0, energy - 27.0 * dt)
		heat += b.heat * 0.9 * dt
		var top: float = st.dash * 1.3 * power("drive")
		velocity = velocity.move_toward(aim_dir() * top, 90.0 * dt)
		_puff -= dt
		if _puff < 0.0:
			_puff = 0.03
			battle.fx.jet(center() + Vector3.UP * 0.5 + aim_basis().z * 1.6, -velocity * 0.4, 2)
		_slide(dt)
		_jump_was = cmd.jump
		return

	# --- on foot, gliding, or drifting through the air
	gliding = active and cmd.glide and legs_ok and not bracing and not reeling and duel == null   # locked in a duel you walk
	var top: float = st.speed * power("drive") * (0.45 if not legs_ok else 1.0) * tow_drag() * (0.7 if not atk.is_empty() else 1.0) * (0.75 if duel else 1.0)
	if gliding:
		top *= st.glide
	elif on_ground and model.spec.n == 2:
		# two legs are slower sideways and backwards, four legs don't care
		var f := -global_basis.z
		top *= 0.72 + 0.28 * absf(mv.normalized().dot(f)) if mv.length() > 0.1 else 1.0
	if bracing or (reeling and on_ground):
		mv = Vector3.ZERO
	var grip: float = st.accel
	if reeling and on_ground:
		grip *= 0.18
	elif not on_ground:
		grip *= lerpf(0.26, 0.45, light) if active and jets else 0.08
		if jets:
			top *= maxf(1.0, st.glide * 0.85)
	elif gliding:
		grip *= lerpf(0.95, 0.62, light)      # light machines drift through turns, heavy ones dig in
	elif bracing:
		grip *= 2.2
	_walk = _walk.move_toward(mv * top, grip * dt)
	_push *= exp(-dt * (lerpf(4.4, 3.1, light) if on_ground and not reeling else lerpf(2.3, 1.6, light)))

	# --- quick boost: no cooldown. Chaining costs more the faster you are still going
	if active and cmd.dash and (jets or on_ground):
		var chain := 1.0 + 1.4 * clampf(_push.length() / st.dash, 0.0, 1.0)
		var cost: float = b.cost * chain
		if energy >= cost:
			energy -= cost
			heat += b.heat * chain
			boosts += 1
			var d := cmd.dash_dir
			d.y = 0
			d = d.normalized() if d.length_squared() > 0.01 else -global_basis.z
			_push = d * st.dash * (0.75 + 0.125 * pips.drive)
			if velocity.y < 0.0 and not on_ground:
				velocity.y *= 0.3
			balance = minf(st.balance, balance + st.balance * (0.6 if reeling else 0.0))   # catch yourself
			Sfx.play_at("dash" if jets else "land", global_position)
			if jets:
				battle.fx.jet(center() + Vector3.UP * 0.5, -_push * 0.35, 9)
			else:
				battle.fx.dust(global_position, 9, 1.6)   # no jets: a lunge off the legs
				battle.shake(global_position, 0.15)
		elif pilot is PlayerPilot:
			Sfx.ui("deny", -10.0)

	# --- up
	if on_ground:
		velocity.y = maxf(velocity.y, -2.0)
		if active and cmd.jump and not _jump_was and legs_ok and not bracing:
			velocity.y = st.jump
			battle.fx.dust(global_position, 7, 1.4)
			Sfx.play_at("dash" if jets else "step", global_position, -4.0)
	velocity.y -= GRAVITY * dt
	if active and jets and cmd.jump and not on_ground and energy > 0.5:
		var climb := lerpf(8.5, 15.0, light)
		velocity.y = move_toward(velocity.y, climb, (GRAVITY + b.hover) * dt) if velocity.y < climb else velocity.y
		energy = maxf(0.0, energy - 30.0 * dt)
		heat += 5.0 * dt
		if Engine.get_physics_frames() % 3 == 0:
			battle.fx.jet(global_position + Vector3.UP * 3.0, Vector3.DOWN * 12.0, 2)
	_jump_was = cmd.jump
	if gliding and jets and on_ground and speed() > 6.0:
		_puff -= dt
		if _puff < 0.0:
			_puff = 0.07
			battle.fx.jet(global_position + Vector3.UP * 2.6 - velocity.normalized() * 1.5, -velocity * 0.3, 1)
			battle.fx.dust(global_position, 1, 0.8)

	velocity.x = _walk.x + _push.x
	velocity.z = _walk.z + _push.z
	_slide(dt)


func _slide(_dt: float) -> void:
	var fall := velocity.y
	var was := on_ground
	var before := Vector3(velocity.x, 0, velocity.z)
	move_and_slide()
	on_ground = is_on_floor()
	if on_ground and not was and fall < -9.0:
		battle.fx.dust(global_position, 10, 1.8)
		Sfx.play_at("land", global_position)
		if alive() and fall < -22.0:
			stagger((-fall - 22.0) * 2.5)
	# walls that can break, break when something this heavy walks into them
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var w: Object = hit.get_collider()
		if w and w.has_meta("bld") and absf(hit.get_normal().y) < 0.5 and before.length() > 5.0:
			battle.get("terrain").hurt(w, st.mass * before.length() * 0.12)
	# running into something solid takes the momentum with it
	if is_on_wall():
		var after := get_real_velocity()
		after.y = 0
		if after.length() < before.length() * 0.6:
			_push = _push.limit_length(after.length())
			_walk = _walk.limit_length(maxf(after.length(), 3.0))
	if battle:
		var lim: float = battle.bounds
		var flat := Vector2(global_position.x, global_position.z)
		if flat.length() > lim:
			flat = flat.normalized() * lim
			global_position.x = flat.x
			global_position.z = flat.y


func _animate(dt: float) -> void:
	model.torso_yaw = torso_yaw
	model.torso_pitch = torso_pitch
	model.aim_range = clampf(eye().distance_to(cmd.aim), 9.0, 60.0)
	model.velocity = Vector3(velocity.x, 0, velocity.z)
	model.skating = _push.length() > 9.0 or (gliding and st.jets) or assaulting or reeling
	model.airborne = not on_ground
	var low := 1.0 if state == DOWN or state == DEAD else (0.75 if state == TAKEN else (0.42 if reeling else (0.12 if (gliding and st.jets) or assaulting else 0.0)))
	model.down = move_toward(model.down, low, dt * (3.6 if low > model.down else 2.4))
	model.crouch = move_toward(model.crouch, 1.0 if bracing else 0.0, dt * 6.0)
	var lv := global_basis.inverse() * Vector3(velocity.x, 0, velocity.z)
	var lean := 0.011 if gliding or assaulting or not on_ground else 0.006
	var wobble := (1.0 - balance / float(st.balance)) * sin(Time.get_ticks_msec() * 0.011) * 0.10 if alive() else 0.0
	model.lean = Vector2(clampf(-lv.x * lean, -0.34, 0.34) + wobble, clampf(lv.z * lean, -0.36, 0.30))
	model.mel_mode = melee_mode()
	model.guard = guard
	model.mel_open = opened
	model.atk_dir = atk.get("dir", 0)
	model.atk_slot = atk.get("slot", "")
	model.atk_p = atk.t / atk.wind if not atk.is_empty() else -1.0
	model.atk_heavy = atk.get("heavy", false)
	model.rec = recover
	for c in _flash.keys():
		_flash[c] -= dt * 9.0
		model.flash(c, maxf(0.0, _flash[c]))
		if _flash[c] <= 0.0:
			_flash.erase(c)
	model.raise_held = drawn
	model.pose(dt)
	if alive() and ratio() < 0.35:
		_smoke -= dt
		if _smoke < 0.0:
			_smoke = 0.3
			Net.mute += 1
			battle.fx.smoke(center(), 0.8)
			Net.mute -= 1


# ------------------------------------------------------------------ sensors

func sensor_range() -> float:
	return st.sensor * (0.35 if broken("head") else 1.0)


## Lock-on is information, plus guidance for missiles. It never moves the aim, and it holds
## only while the pilot keeps the target inside the cone.
func _track() -> void:
	lock_on = cmd.focus if cmd.focus and is_instance_valid(cmd.focus) and cmd.focus.alive() else null
	if lock_on == null:
		tracking = false
		return
	var to := lock_on.center() - eye()
	if Engine.get_physics_frames() % 6 == get_instance_id() % 6:
		_los = battle.clear_line(eye(), lock_on.center())
	tracking = _los and to.length() < sensor_range() and aim_dir().angle_to(to) < deg_to_rad(st.cone)


## Where to aim so a shot of this speed meets the target if it keeps going straight.
func lead_point(t: Mech, shot_speed: float) -> Vector3:
	return t.center() + t.velocity * eye().distance_to(t.center()) / shot_speed


# ------------------------------------------------------------------ weapons

func _gun(s: String, dt: float) -> void:
	var g: Dictionary = guns[s]
	var d: Dictionary = g.d
	if d.kind == "none" or broken(s):
		return
	g.wait = maxf(0.0, g.wait - dt)
	var trig: bool = cmd.fire[s] and not venting and (s != hand_slot or drawn >= 1.0)
	if d.kind == "melee":
		# a blade beside a gun: one simple attack per press. Two-handed melee is driven by _melee
		if trig and not g.held and melee_mode() == SOFT:
			_begin(RIGHT if s == "arm_r" else LEFT, false, true, s)
		g.held = trig
		return

	# four ways to be fed: belt and cell never reload, shells go in one by one, magazines all at once
	var ready: bool = g.mag > 0
	if g.belt:
		ready = ready and g.hot < 1.0
	elif d.feed == "shell":
		if g.mag < d.mag and g.ammo > 0 and (not trig or g.mag == 0):
			g.reload = d.reload if g.reload <= 0.0 else g.reload - dt * power("guns")
			if g.reload <= 0.0:
				g.mag += 1
				g.ammo -= 1
				Sfx.play_at("click", global_position, 2.0, 0.6)
		else:
			g.reload = 0.0            # pulling the trigger interrupts loading
	elif d.feed == "mag":
		if g.reload > 0.0:
			g.reload -= dt * power("guns")
			ready = false
			if g.reload <= 0.0:
				var n: int = mini(d.mag - g.mag, g.ammo)
				g.mag += n
				g.ammo -= n
				Sfx.play_at("reload", global_position, -6.0)
		elif (g.mag <= 0 or (cmd.reload and g.mag < d.mag)) and g.ammo > 0 and g.burst == 0:
			g.reload = d.reload
			ready = false

	if g.burst > 0:
		g.burst_t -= dt
		if g.burst_t <= 0.0:
			g.burst -= 1
			g.burst_t = 0.07 if d.kind == "gun" else 0.1
			_shoot(s, g, d, 1.0)
	elif d.kind == "rail":
		if trig and ready and energy > 1.0:
			if g.charge == 0.0:
				Sfx.play_at("charge", global_position)
			g.charge = minf(1.0, g.charge + dt / d.charge)
		elif g.charge > 0.12 and not trig and not venting and energy >= d.energy * g.charge:
			var c: float = g.charge
			g.charge = 0.0
			energy -= d.energy * c
			heat += d.heat * c
			_shoot(s, g, d, c)
		else:
			g.charge = 0.0
	elif trig and g.wait <= 0.0 and ready and energy >= d.energy:
		# a hot barrel fires slower and slower, then not at all until it has cooled a little
		g.wait = d.rate * (1.0 + maxf(0.0, g.hot - 0.6) * 3.0)
		energy -= d.energy
		heat += d.heat * (0.5 if g.belt else 1.0)
		if d.has("burst"):
			g.burst = mini(d.burst, g.mag)
			g.burst_t = 0.0
		else:
			_shoot(s, g, d, 1.0)
	g.held = trig


func _shoot(s: String, g: Dictionary, d: Dictionary, charge: float) -> void:
	if d.get("feed", "mag") != "cell":
		g.mag -= 1
	if g.belt:
		g.hot += d.belt
	var m: Node3D = model.muzzle[s]
	var from := m.global_position
	var reach := clampf(eye().distance_to(cmd.aim), 14.0, 400.0)
	var dir := (eye() + aim_dir() * reach - from).normalized()
	var side := -1.0 if s == "arm_l" else 1.0
	if d.kind == "mortar":
		dir = _lob(from, eye() + aim_dir() * reach, d.speed, d.has("low"))
	elif d.kind == "missile":
		dir = (dir + Vector3.UP * 0.5 + global_basis.x * (g.mag % 3 - 1) * 0.4).normalized()
	elif tracking and st.aim_help > 0.0 and not broken("head"):
		# a fraction of a degree, on the few heads that have it at all
		var ideal := (lead_point(lock_on, d.speed) - from).normalized()
		if dir.angle_to(ideal) < deg_to_rad(st.aim_help):
			dir = ideal
	var shot := d
	if charge < 1.0:
		shot = d.duplicate()
		shot.dmg = d.dmg * charge
		shot.stagger = d.stagger * charge
	if d.has("pellets"):
		var b := Basis.looking_at(dir, Vector3.UP)
		for p in PELLETS:
			battle.shoot(self, from, b * (Basis.from_euler(Vector3(deg_to_rad(p.y), deg_to_rad(p.x), 0)) * Vector3.FORWARD), shot, null)
	else:
		battle.shoot(self, from, dir, shot, lock_on if d.kind == "missile" and tracking else null)
	model.kick[s] = clampf(d.recoil * 0.12, 0.25, 1.0)
	battle.fx.muzzle(from, dir, clampf(d.dmg * d.get("pellets", 1) / 90.0, 0.5, 2.4))
	Sfx.play_at({"gun": "gun", "rail": "rail", "missile": "missile", "mortar": "mortar"}[d.kind] if d.dmg < 100 or d.kind != "gun" else "plasma", from, 0.0 if d.get("pellets", 1) == 1 else 3.0, 0.75 if d.has("pellets") else 1.0)

	# recoil is always the same push, so it can be learned: up, and out toward the firing arm
	var hold := 0.35 if bracing else (1.0 if on_ground and not gliding else 1.35)
	if s == hand_slot:
		hold *= Parts.DB[build[s].id].steady * (0.8 if two_hands() else (1.8 if d.has("two") else 1.0))
	torso_pitch += deg_to_rad(d.get("kick", 0.0)) * hold * charge
	torso_yaw -= side * deg_to_rad(d.get("kick", 0.0)) * 0.3 * hold * charge
	stagger(d.recoil * 0.5 * charge, true)
	if d.recoil > 5.0:
		_push -= Vector3(dir.x, 0, dir.z) * d.recoil * charge * (0.12 if bracing else 0.3)


## Launch direction that lands on `to`, or 45 degrees if it is out of reach.
func _lob(from: Vector3, to: Vector3, v: float, low := false) -> Vector3:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var x := maxf(1.0, flat.length())
	var y := to.y - from.y
	var g := Battle.SHELL_GRAVITY
	var disc := v * v * v * v - g * (g * x * x + 2.0 * y * v * v)
	var a := PI / 4.0 if disc < 0.0 else atan2(v * v + (-sqrt(disc) if low else sqrt(disc)), g * x)
	return flat.normalized() * cos(a) + Vector3.UP * sin(a)


## How this machine can fight up close right now. FULL: a melee weapon in both hands, or two
## bare fists. SOFT: a blade or a fist next to a gun. NO_MELEE: guns only.
func melee_mode() -> int:
	if state != UP:
		return NO_MELEE
	if hand_slot != "" and not broken(hand_slot) and held().get("kind", "") == "melee" and drawn >= 1.0:
		return FULL if two_hands() else SOFT
	var blades := 0
	var fists := 0
	for s in ["arm_l", "arm_r"]:
		if not broken(s) and guns[s].d.kind == "melee":
			blades += 1
			if guns[s].d.has("fist"):
				fists += 1
	if fists == 2:
		return FULL
	return SOFT if blades > 0 else NO_MELEE


## The one side a blade beside a gun covers and cuts from: its own arm's side.
func soft_side() -> int:
	if hand_slot != "" and held().get("kind", "") == "melee":
		return RIGHT if hand_slot == "arm_r" else LEFT
	if guns.arm_r.d.kind == "melee" and not broken("arm_r"):
		return RIGHT
	return LEFT


## True while the guard is up: not attacking, not parried open, not skidding.
func can_guard() -> bool:
	return state == UP and atk.is_empty() and opened <= 0.0 and not reeling


## The enemy attack that will land on this machine soonest, if any: who, from which of our sides,
## and how long until it lands.
func incoming() -> Dictionary:
	var best := {}
	for e in battle.enemies(self):
		if e.atk.is_empty() or e.atk.target != self:
			continue
		var left: float = e.atk.wind - e.atk.t
		if best.is_empty() or left < best.left:
			best = {"by": e, "side": -int(e.atk.dir), "left": left, "heavy": e.atk.heavy, "id": e.atk.id, "t": e.atk.t}
	return best


func _melee(dt: float) -> void:
	recover = maxf(0.0, recover - dt)
	opened = maxf(0.0, opened - dt)
	var mode := melee_mode()
	var d0: Mech = cmd.duel
	duel = d0 if mode == FULL and d0 != null and is_instance_valid(d0) and d0.state == UP and d0.alive() and d0.global_position.distance_to(global_position) < LOCK_RANGE else null
	if mode == NO_MELEE:
		atk = {}
		return
	if mode == FULL:
		if cmd.guard != -2 and atk.is_empty() and opened <= 0.0:
			guard = cmd.guard
		if (cmd.light or cmd.heavy) and atk.is_empty() and recover <= 0.0 and opened <= 0.0 and not venting:
			# attacking into an attack that is about to land, from the side it is coming: a parry
			var foe := incoming()
			if not foe.is_empty() and foe.side == guard and foe.left <= PARRY_WIN:
				_parry(foe.by)
			else:
				var slot := hand_slot
				if slot == "" or held().get("kind", "") != "melee":
					slot = "arm_l" if guard == LEFT else "arm_r"
				_begin(guard, cmd.heavy, false, slot)
	if atk.is_empty():
		return
	if not guns.has(atk.slot) or broken(atk.slot) or guns[atk.slot].d.kind != "melee":
		atk = {}
		return
	atk.t += dt
	if atk.t >= atk.wind:
		_strike()


## Start winding up an attack. Once started it is committed: it lands, or it is parried or broken.
func _begin(dir: int, heavy: bool, soft: bool, slot: String) -> void:
	if not atk.is_empty() or recover > 0.0 or opened > 0.0 or venting:
		return
	var d: Dictionary = guns[slot].d
	var cost := 16.0 if heavy else 8.0
	if energy < cost:
		return
	energy -= cost
	heat += d.heat * (1.5 if heavy else 1.0)
	var wind: float = (SOFT_W if soft else (HEAVY_W if heavy else LIGHT_W)) * d.get("pace", 1.0) * (1.5 if wild else 1.0)
	_atk_id += 1
	atk = {"dir": dir, "heavy": heavy, "soft": soft, "t": 0.0, "wind": wind, "slot": slot, "id": _atk_id,
		"target": duel if duel else _melee_target(d.reach + 8.0)}
	Sfx.play_at("swing", global_position, -8.0, 0.8 if heavy else 1.15)


## The closest enemy in front of the torso within range.
func _melee_target(r: float, cone := 70.0) -> Mech:
	var best: Mech = null
	var bd := r
	var f := Vector3(aim_dir().x, 0, aim_dir().z).normalized()
	for e in battle.enemies(self):
		var to := e.global_position - global_position
		to.y = 0.0
		var dd := to.length() - 2.0
		if dd < bd and to.length() > 0.01 and rad_to_deg(f.angle_to(to)) < cone:
			bd = dd
			best = e
	return best


func _strike() -> void:
	var a := atk
	atk = {}
	var d: Dictionary = guns[a.slot].d
	recover = 0.55 if a.heavy else 0.35
	var fwd := Vector3(aim_dir().x, 0, aim_dir().z).normalized()
	if a.heavy:
		_push += fwd * 7.0                       # a heavy steps into the cut
	var reach: float = d.reach + 2.5
	var t: Mech = a.target
	if t == null or not is_instance_valid(t) or t.state != UP or not t.alive():
		t = null
	else:
		var to := Vector3(t.global_position.x - global_position.x, 0, t.global_position.z - global_position.z)
		if to.length() > reach + 1.5 or rad_to_deg(fwd.angle_to(to)) > 70.0:
			t = null
	if t == null:
		t = _melee_target(reach)
	fired += 1
	if t == null:
		if a.heavy:
			recover += 0.35                      # a heavy into nothing leaves you open
		return
	var side := -int(a.dir)
	var back := Vector3(global_position.x - t.global_position.x, 0, global_position.z - t.global_position.z).normalized()
	var facing := rad_to_deg(Vector3(t.aim_dir().x, 0, t.aim_dir().z).angle_to(back)) < GUARD_ARC
	var where := t.center() + back * 2.0 + Vector3.UP * (1.5 if a.dir == TOP else 0.0)
	var k := 1.3 if a.heavy else (0.5 if a.soft else 0.55)
	if d.has("thrust"):
		k *= 1.0 + clampf((velocity - t.velocity).dot(fwd) / 25.0, 0.0, 1.0)
	if facing and t.can_guard():
		var tm := t.melee_mode()
		if tm == FULL and t.guard == side:
			# a clean block: nothing gets through, the blocker pays a little energy
			t.energy = maxf(0.0, t.energy - (10.0 if a.heavy else 5.0))
			battle.fx.slash(where, -back)
			battle.fx.ball(where, Vector3.ZERO, 0.6, 0.0, 0.12, Fx.WHITE, Fx.WHITE)
			Sfx.play_at("clang", where, 0.0, 1.35)
			t.melee_event.emit("block", self)
			melee_event.emit("blocked", t)
			return
		if tm == SOFT and t.soft_side() == side:
			# a simple block on the blade's own side: blunted, and it moves nobody
			landed += 1
			t.take_hit("body", d.dmg * k * 0.4, 0.0, -back, self)
			battle.fx.slash(where, -back)
			Sfx.play_at("clang", where, -2.0, 1.2)
			t.melee_event.emit("soft", self)
			melee_event.emit("blocked", t)
			return
	landed += 1
	t.take_hit("body", d.dmg * k, d.stagger * k, -back, self)
	t._push += -back * d.stagger * k * 0.12
	if not t.atk.is_empty():
		t.atk = {}                               # being hit breaks a wind-up
		t.recover = maxf(t.recover, 0.2)
	battle.fx.slash(where, -back)
	battle.shake(where, 0.25 * k)
	Sfx.play_at("clang", where, linear_to_db(clampf(k, 0.2, 1.5)) + 2.0)


## Turned an attack away at the last moment. The attacker is knocked open: no attack and no
## guard for a moment, and their balance takes the hit.
func _parry(by: Mech) -> void:
	var heavy: bool = by.atk.get("heavy", false)
	by.atk = {}
	by.opened = 0.75 if heavy else 0.55
	by.energy = maxf(0.0, by.energy - 12.0)
	by.stagger(by.st.balance * (0.45 if heavy else 0.3))
	energy = maxf(0.0, energy - 4.0)
	recover = 0.1
	var where := (center() + by.center()) * 0.5
	battle.fx.slash(where, Vector3.UP)
	battle.fx.ball(where, Vector3.ZERO, 1.4, 0.0, 0.2, Fx.WHITE, Fx.FIRE)
	battle.shake(where, 0.35)
	Sfx.play_at("clang", where, 6.0, 0.7)
	melee_event.emit("parry", by)
	by.melee_event.emit("parried", self)


# ------------------------------------------------------------------ damage

func stagger(amount: float, own := false) -> void:
	if state != UP:
		return
	if reeling:
		amount *= 0.25
	balance = maxf(0.0, balance - amount * ((0.3 if own else 0.6) if bracing else 1.0))
	_calm = maxf(_calm, 0.35 if own else 0.8)
	if balance <= 0.0 and not reeling:
		_lose_footing()


## Balance gone. A weak wild machine collapses with its core open. Anyone else skids: the legs
## won't push until balance is back, but guns, boosters and aim all still answer. Quick boosting
## out of it is the fast way back, bracing is the cheap one.
func _lose_footing() -> void:
	balance = 0.0
	if captain and ratio() <= CAPTURE_AT:
		state = DOWN
		for s in guns:
			guns[s].charge = 0.0
			guns[s].burst = 0
		atk = {}
	else:
		reeling = true
		_push += _walk * 0.6
		_walk *= 0.4
	battle.fx.dust(global_position, 14, 2.2)
	Sfx.play_at("fall", global_position, 2.0)
	fell.emit(self)


func take_hit(comp: String, dmg: float, stag: float, dir: Vector3, by: Mech) -> void:
	if not alive():
		return
	dmg *= 1.0 - st.plating
	if venting:
		dmg *= 1.4
	if state == DOWN or reeling:
		dmg *= 1.25
	if broken(comp) and comp != "body":
		comp = "body"
		dmg *= 0.7
	if by:
		last_hit_by = by
		by.landed_hit.emit(self, comp, dmg)
	took_hit.emit(comp, dmg, -dir)
	_flash[comp] = 1.0
	hp[comp] -= dmg
	model.set_hurt(comp, 1.0 - ratio(comp))
	if hp[comp] <= 0.0 and comp != "body":
		var spill: float = -hp[comp] * 0.5
		hp[comp] = 0.0
		_break(comp)
		hp.body -= spill
	if hp.body <= 0.0:
		_end(by, false)
		return
	if reeling and captain and ratio() <= CAPTURE_AT:
		reeling = false
		_lose_footing()
	stagger(stag)


func _break(comp: String) -> void:
	model.break_part(comp)
	battle.fx.debris(comp_pos(comp), 14)
	battle.fx.boom(comp_pos(comp), 1.6)
	Sfx.play_at("break", global_position, 2.0)
	part_broken.emit(self, comp)
	if comp == hand_slot:
		_lose_hand()
	if comp == "legs":
		stagger(st.balance * 0.8)


## Field repair: restores part of the armour on everything still attached, and all ammunition.
func patch_up(k: float) -> void:
	for c in COMPS:
		if not broken(c):
			hp[c] = minf(hp_max[c], hp[c] + hp_max[c] * k)
			model.set_hurt(c, 1.0 - ratio(c))
	for g in guns.values() + rack:
		_fill(g)
	battle.fx.steam(center())
	Sfx.play_at("equip", global_position, 4.0)


## Cut the core free of a disabled captain: the whole frame now belongs to the Oasis.
func reclaim(by: Mech) -> void:
	if can_be_taken():
		if towed_by:
			towed_by.towing = null
			towed_by = null
		_end(by, true)


func _end(by: Mech, taken: bool) -> void:
	hp.body = maxf(0.0, hp.body)
	state = TAKEN if taken else DEAD
	if towing:
		towing.towed_by = null
		towing = null
	reeling = false
	gliding = false
	collision_layer = 0
	for a in model.find_children("*", "Area3D", true, false):
		a.collision_layer = 0
	model.kill_glow()
	if not taken:
		battle.fx.boom(center(), 5.0)
		battle.fx.debris(center(), 26)
		Sfx.play_at("boom", global_position, 5.0)
		battle.shake(global_position, 1.2)
	finished.emit(self, by, taken)


func _on_step(pos: Vector3, heavy: float) -> void:
	# both games animate legs themselves, so footsteps are never sent across
	Net.mute += 1
	var w := clampf(st.mass / 60.0, 0.3, 1.4)
	battle.fx.dust(pos, 2, 0.6 + w * heavy)
	Sfx.play_at("step", pos, -9.0 + 7.0 * w * heavy, 1.25 - 0.35 * w)
	battle.shake(pos, 0.07 * w)
	Net.mute -= 1


# ------------------------------------------------------------------ online

## Everything a guest needs to show this machine, in one compact row of numbers.
func net_pack() -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(NET_LEN)
	var p := global_position
	a[0] = net_id
	a[1] = p.x; a[2] = p.y; a[3] = p.z
	a[4] = rotation.y
	a[5] = velocity.x; a[6] = velocity.y; a[7] = velocity.z
	a[8] = torso_yaw; a[9] = torso_pitch
	for i in COMPS.size():
		a[10 + i] = hp[COMPS[i]]
	a[16] = heat; a[17] = energy; a[18] = balance; a[19] = state
	a[20] = int(reeling) | int(gliding) << 1 | int(assaulting) << 2 | int(bracing) << 3 | int(venting) << 4 | int(on_ground) << 5 | int(tracking) << 6
	a[21] = guard
	a[22] = -9 if atk.is_empty() else atk.dir
	a[23] = 1.0 if atk.get("heavy", false) else 0.0
	a[24] = atk.get("t", 0.0); a[25] = atk.get("wind", 1.0)
	a[26] = 1.0 if atk.get("slot", "") == "arm_r" else 0.0
	var tg: Variant = atk.get("target")
	a[27] = tg.net_id if tg != null and is_instance_valid(tg) else -1
	a[28] = recover; a[29] = opened
	a[30] = held_i; a[31] = drawn
	a[32] = duel.net_id if duel else -1
	a[33] = lock_on.net_id if lock_on and is_instance_valid(lock_on) else -1
	a[34] = towing.net_id if towing and is_instance_valid(towing) else -1
	a[35] = towed_by.net_id if towed_by and is_instance_valid(towed_by) else -1
	a[36] = 1.0 if atk.get("soft", false) else 0.0
	a[37] = float(atk.get("id", 0))
	return a


## Ammunition, heat per weapon and power split: only the guest's own machine needs these.
func net_pack_own() -> Dictionary:
	var g := []
	for s in GUN_SLOTS:
		var x: Dictionary = guns[s]
		g.append([x.mag, x.ammo, x.reload, x.charge, x.hot])
	var r := []
	for x: Dictionary in rack:
		r.append([x.mag, x.ammo, x.reload])
	return {"g": g, "r": r, "p": [pips.drive, pips.guns, pips.cool]}


func net_apply_own(o: Dictionary) -> void:
	for i in mini(rack.size(), o.r.size()):
		rack[i].mag = o.r[i][0]; rack[i].ammo = o.r[i][1]; rack[i].reload = o.r[i][2]
	for i in GUN_SLOTS.size():
		var x: Dictionary = guns[GUN_SLOTS[i]]
		var v: Array = o.g[i]
		x.mag = v[0]; x.ammo = v[1]; x.reload = v[2]; x.charge = v[3]; x.hot = v[4]
	pips = {"drive": o.p[0], "guns": o.p[1], "cool": o.p[2]}


## A guest's copy follows the host's numbers. `find` turns a net id back into a machine.
func net_apply(a: PackedFloat32Array, find: Callable) -> void:
	var first := not _net_have
	_net_have = true
	_net_age = 0.0
	_net_pos = Vector3(a[1], a[2], a[3])
	_net_vel = Vector3(a[5], a[6], a[7])
	_net_yaw = a[4]
	_net_torso = Vector2(a[8], a[9])
	if first or global_position.distance_to(_net_pos) > 30.0:
		global_position = _net_pos
		rotation.y = _net_yaw
		model.plant()
	for i in COMPS.size():
		var c: String = COMPS[i]
		var v: float = a[10 + i]
		if v < hp[c] - 0.5:
			_flash[c] = 1.0
		hp[c] = v
		model.set_hurt(c, 1.0 - ratio(c))
		if v <= 0.0 and c != "body" and not _gone.has(c):
			_gone[c] = true
			model.break_part(c)
			if c == hand_slot:
				model.drop_held(held_i)
	heat = a[16]; energy = a[17]; balance = a[18]
	var was := state
	state = int(a[19])
	if state != was and (state == DEAD or state == TAKEN):
		collision_layer = 0
		for ar in model.find_children("*", "Area3D", true, false):
			ar.collision_layer = 0
		model.kill_glow()
	var f := int(a[20])
	reeling = f & 1 != 0; gliding = f & 2 != 0; assaulting = f & 4 != 0; bracing = f & 8 != 0
	venting = f & 16 != 0; on_ground = f & 32 != 0; tracking = f & 64 != 0
	guard = int(a[21])
	if a[22] < -5.0:
		atk = {}
	else:
		var id := int(a[37])
		if atk.get("id", -1) != id:
			atk = {"id": id}
		atk.dir = int(a[22]); atk.heavy = a[23] > 0.5; atk.soft = a[36] > 0.5
		atk.t = a[24]; atk.wind = a[25]; atk.slot = "arm_r" if a[26] > 0.5 else "arm_l"
		atk.target = find.call(int(a[27]))
	recover = a[28]; opened = a[29]
	var hi := int(a[30])
	if hand_slot != "" and hi != held_i and hi >= 0 and hi < rack.size():
		held_i = hi
		guns[hand_slot] = rack[hi]
		model.show_held(hi, rack[hi].d.kind)
	drawn = a[31]
	duel = find.call(int(a[32]))
	lock_on = find.call(int(a[33]))
	towing = find.call(int(a[34]))
	towed_by = find.call(int(a[35]))


## A guest's copy between snapshots: carry on in the same direction, ease into the real place.
func _puppet_step(dt: float) -> void:
	if not _net_have:
		return
	_net_age += dt
	if _net_age < 0.3:
		_net_pos += _net_vel * dt     # carry on between snapshots, but never coast for long
	else:
		_net_vel = Vector3.ZERO
	global_position = global_position.lerp(_net_pos, 1.0 - exp(-dt * 16.0))
	rotation.y = lerp_angle(rotation.y, _net_yaw, 1.0 - exp(-dt * 14.0))
	torso_yaw = lerp_angle(torso_yaw, _net_torso.x, 1.0 - exp(-dt * 16.0))
	torso_pitch = lerpf(torso_pitch, _net_torso.y, 1.0 - exp(-dt * 16.0))
	velocity = _net_vel
	if not atk.is_empty():
		atk.t = minf(atk.t + dt, atk.wind)
	recover = maxf(0.0, recover - dt)
	opened = maxf(0.0, opened - dt)
