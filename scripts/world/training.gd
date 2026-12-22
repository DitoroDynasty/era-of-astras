extends Salvage
## The guided course for wealthy recruits (and anyone who wants it again): one thing at a time,
## ending with a live captain to disable and bring in.

var steps: Array = []
var step := -1
var husks: Array = []
var target: Mech
var _held := 0.0
var _boost0 := 0


func _ready() -> void:
	bounds = 170.0
	chopper_free = true
	_enter_mission(TrainingYard.new(), Vector2(0, 110), 0.0)
	var jets: bool = player.st.jets
	steps = [
		{"say": "W A S D moves you where you are looking. Walk to the marker.", "at": Vector2(0, 55), "done": func() -> bool: return _near(Vector2(0, 55), 10.0)},
		{"say": ("Your jets carry you along the ground. Ctrl switches to walking and back. Reach the far marker." if jets else "Ctrl switches between running and walking. Reach the far marker."), "at": Vector2(-70, 0), "done": func() -> bool: return _near(Vector2(-70, 0), 12.0)},
		{"say": "Shift is a quick boost toward the keys you hold. No cooldown, but chaining costs more. Boost three times.", "enter": func() -> void: _boost0 = player.boosts, "done": func() -> bool: return player.boosts - _boost0 >= 3},
		{"say": ("Space jumps, hold it to climb on your jets. Get on top of the platform." if jets else "No jetpack: Space is only a jump. Jump twice."), "at": Vector2(TrainingYard.PLATFORM.x, TrainingYard.PLATFORM.z) if jets else null, "enter": func() -> void: _held = 0.0, "done": _jumped.bind(jets)},
		{"say": "Shoot the three Doll husks. Your shots go exactly where the barrel points. Pull against the recoil.", "enter": _husks, "done": func() -> bool: return husks.all(func(m: Mech) -> bool: return not m.alive())},
		{"say": "Firing heats the reactor. Hold C to vent it. Your armour is open while you vent.", "enter": func() -> void: player.heat = player.st.heat_cap * 0.85; _held = 0.0, "done": func() -> bool: return _vented()},
		{"say": "A live captain: slit eyes. Bring its core below the green line on your sensor, then break its balance. Do not destroy it.", "enter": _captain, "done": func() -> bool: return is_instance_valid(target) and target.can_be_taken()},
		{"say": "E hooks a tow cable. Drag it into the green ring. Or press B: a chopper takes it, free today.", "at": TrainingYard.RING, "done": func() -> bool: return not is_instance_valid(target) or target.state == Mech.TAKEN or Vector2(target.global_position.x, target.global_position.z).distance_to(TrainingYard.RING) < 19.0},
	]
	hud.banner("TRAINING YARD", "One thing at a time", Hud.INK, 2.6)
	_next()


func _near(p: Vector2, r: float) -> bool:
	return Vector2(player.global_position.x, player.global_position.z).distance_to(p) < r


func _jumped(jets: bool) -> bool:
	if jets:
		return _near(Vector2(TrainingYard.PLATFORM.x, TrainingYard.PLATFORM.z), 9.0) and player.global_position.y > 7.0 and player.on_ground
	if not player.on_ground:
		_held = 0.5
	elif _held > 0.0:
		_held += 1.0
		return _held >= 2.0
	return false


func _vented() -> bool:
	if player.venting:
		_held += get_physics_process_delta_time()
	return _held > 0.8


func _husks() -> void:
	for p: Vector2 in [Vector2(-40, -70), Vector2(0, -90), Vector2(40, -70)]:
		var info := Spawner.doll("medium", 0, RandomNumberGenerator.new())
		info.tough = 0.25
		info.title = "Husk"
		var m := spawn(info, p, false)
		(m.pilot as AIPilot).idle = true
		husks.append(m)


func _captain() -> void:
	var rng := RandomNumberGenerator.new()
	var info := Spawner.doll("medium", 0, rng, true)
	info.tough = 0.55
	info.skill = 0.05
	info.title = "Training Captain"
	target = spawn(info, Vector2(0, -40), false)
	target.finished.connect(func(m: Mech, _by: Mech, taken: bool) -> void:
		if not taken and not over:
			hud.banner("DESTROYED", "The frame is lost. Gentler this time", Hud.HOT, 2.5)
			mechs.erase(m)
			m.queue_free()
			_captain())


func _next() -> void:
	step += 1
	if step >= steps.size():
		Game.pilot.started = true
		end_mission({"good": true, "title": "TRAINING COMPLETE", "sub": "Out past the walls, nobody will tell you what to do next"}, 3.5)
		return
	if steps[step].has("enter"):
		steps[step].enter.call()
	Sfx.ui("lock", -6.0)


## Training captains are not given away.
func capture(m: Mech, how: String, keep := false, _who: Mech = null) -> void:
	Sfx.ui("sever", 0.0)
	hud.banner("RECLAIMED", "%s. Out there, that frame would be yours" % how, Hud.GOOD, 3.0)
	m.reclaim(player)
	if not keep:
		mechs.erase(m)
		m.queue_free()


func _physics_process(dt: float) -> void:
	super(dt)
	if over or not is_inside_tree() or step < 0 or step >= steps.size():
		return
	if player.towing and Vector2(player.towing.global_position.x, player.towing.global_position.z).distance_to(TrainingYard.RING) < 19.0:
		capture(player.towing, "towed in")
	if steps[step].done.call():
		_next()


func _lost() -> void:
	end_mission({"good": false, "title": "KNOCKED OUT", "sub": "Even the instructors wince. Try again from the menu"})


func instruction() -> String:
	return steps[step].say if step >= 0 and step < steps.size() else ""


func objective() -> Array:
	return ["TRAINING YARD", "Step %d of %d" % [mini(step + 1, steps.size()), steps.size()], "Esc to leave"]


func marks() -> Array:
	if step >= 0 and step < steps.size() and steps[step].get("at") != null:
		var p: Vector2 = steps[step].at
		return [[Vector3(p.x, 0, p.y), "Here", Hud.SUN]]
	return []
