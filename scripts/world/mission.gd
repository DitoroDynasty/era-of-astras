class_name Mission
extends Battle
## A fight with a player in it: camera, HUD, pause, defeat.

var player: Mech
var pp: PlayerPilot
var hud: Hud
var over := false
var over_t := 0.0
var outcome := {}
var terrain: Node3D


## The battlefield for a raid: the city, or a random crater out in the wilds.
static func make_map(s: int) -> Node3D:
	return CityMap.make(s) if Game.raid.get("map", "city") == "city" else RaidMap.make(s)


## Where to actually put a machine that is meant to stand at `at`.
func place(at: Vector2) -> Vector2:
	return terrain.spot(at) if terrain.has_method("spot") else at


func _enter_mission(t: Node3D, spawn: Vector2, yaw: float, with_player := true) -> void:
	terrain = t
	add_child(t)
	if t is OpenTerrain:
		t.warm(Vector3(spawn.x, 0, spawn.y))
	var we := WorldEnvironment.new()
	we.environment = Look.environment(0.0019 if t is OpenTerrain else 0.0011)
	add_child(we)
	var sun := Look.sun()
	if t is CityMap:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 190.0
	add_child(sun)
	camera = CamRig.new()
	add_child(camera)
	pp = PlayerPilot.new()
	pp.rig = camera
	if with_player:
		player = add_mech(Game.build(), Vector3(spawn.x, t.height(spawn.x, spawn.y) + 0.5, spawn.y), yaw, {"team": 0, "title": Game.pilot.get("callsign", "You") if Net.online else "You", "paint": Game.paint, "pilot": pp})
		camera.attach(player)
		player.took_hit.connect(_on_player_hit)
		player.landed_hit.connect(func(m: Mech, c: String, d: float) -> void: hud.mark_hit(m, c, d))
		player.melee_event.connect(func(k: String, _o: Mech) -> void: hud.melee_text(k))
		player.part_broken.connect(func(_m: Mech, c: String) -> void: hud.toast("%s destroyed" % Parts.SLOT_NAMES[c], Hud.HOT))
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.mission = self
	layer.add_child(hud)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not Game.options.seen_controls_3:
		Game.options.seen_controls_3 = true
		hud.show_help(true)


## Everyone a human is driving: you, and online the other player too.
func players() -> Array[Mech]:
	var out: Array[Mech] = []
	if player and is_instance_valid(player):
		out.append(player)
	var r: Variant = get("remote")
	if r != null and is_instance_valid(r):
		out.append(r)
	return out


func _on_player_hit(_c: String, dmg: float, from: Vector3) -> void:
	camera.kick(clampf(dmg / 160.0, 0.05, 0.7))
	hud.mark_hurt(from, dmg)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		var s: float = 0.0022 * Game.options.sens
		camera.turn(Vector2(e.relative.x, e.relative.y * (-1.0 if Game.options.invert else 1.0)) * s)
	elif e.is_action_pressed("swap_next"):
		pp.swap += 1
	elif e.is_action_pressed("swap_prev"):
		pp.swap -= 1
	elif e.is_action_pressed("view"):
		camera.cockpit = not camera.cockpit
		Sfx.ui("click")


func _process(dt: float) -> void:
	if over:
		over_t -= dt
		if over_t <= 0.0:
			set_process(false)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Game.finish(outcome)


## Something heavy can squeeze a mech through the floor. If there is no ground below one, put it back on top.
func _physics_process(dt: float) -> void:
	super(dt)
	if terrain.has_method("crush") and Engine.get_physics_frames() % 3 == 0:
		Net.mute += 1      # both games crush their own props
		for m in mechs:
			if m.alive() and m.on_ground:
				var n: int = terrain.crush(m.global_position, 2.7 + m.speed() * 0.03, m.velocity)
				if n > 0 and m == player:
					camera.kick(0.12)
		Net.mute -= 1
	if Engine.get_physics_frames() % 5 != 0:
		return
	for m in mechs:
		if m.puppet or m.on_ground or m.velocity.y > 0.0 or not m.is_physics_processing():
			continue
		var p := m.global_position
		var h: float = terrain.height(p.x, p.z)
		if p.y < h - 1.5 and ray(p + Vector3.UP * 0.5, p + Vector3.DOWN * 60.0, 1).is_empty():
			m.global_position.y = h + 1.0
			m.velocity.y = 0.0


func end_mission(r: Dictionary, wait := 4.0) -> void:
	if over:
		return
	over = true
	over_t = wait
	outcome = r
	hud.banner(r.title, r.get("sub", ""), Hud.GOOD if r.good else Hud.HOT)
	Sfx.ui("win" if r.good else "lose", -2.0)
