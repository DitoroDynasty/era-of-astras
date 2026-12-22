extends Mission
## The guest's game during an online session. Nothing here decides the fight: every machine is a
## puppet of the host's, shots fly only for show, and sparks, sounds and results come from the host.
## The guest decides its own controls, its camera and its own save: reclaimed Astras, parts and
## scrap go into the guest's own hangar.

const CHOPPER_PRICE := 250

var start := {}
var explore := false
var land: OpenTerrain
var gen: WorldGen
var use_mode := ""
var countdown := 0.0
var haul: Array = []
var scrap := 0
var reclaimed := 0
var done := {}
var live := {}                 # site key -> scenery
var info := {}                 # from the host: what to show
var chopper: Chopper
var _guard := -2
var _cables := {}
var _leave_t := -1.0
var _leave_to := "menu"
var _biome := ""


func _ready() -> void:
	start = Game.net_start
	explore = start.get("mode", "duel") == "explore"
	var at: Vector3 = start.get("at", Vector3.ZERO)
	var t: Node3D
	if explore:
		gen = WorldGen.new(int(start.seed))
		land = OpenTerrain.new(gen)
		t = land
		bounds = WorldGen.RADIUS - 60.0
		done = start.get("done", {})
	else:
		Game.raid = {"tier": 1, "seed": int(start.seed), "map": start.get("map", "city")}
		t = make_map(int(start.seed))
		bounds = 220.0 if Game.raid.map == "city" else 128.0
	_enter_mission(t, Vector2(at.x, at.z), 0.0, false)
	if explore:
		add_child(HomeBase.new())
	camera.global_position = at + Vector3(0, 12, 20)
	Net.attach(self)
	Net.peer_left.connect(_on_host_left)


func _on_host_left() -> void:
	_leave("HOST LEFT", "The session is over" + (". The convoy brings your haul home" if explore else ""), false, "hangar" if explore else "menu", explore)


# ------------------------------------------------------------------ from the host

func net_event(kind: String, d: Variant) -> void:
	match kind:
		"spawn":
			_spawn(d)
		"despawn":
			var m := by_net_id(int(d))
			if m:
				mechs.erase(m)
				m.queue_free()
		"hud":
			_hud(d)
		"toast":
			hud.toast(d[0], Color(d[1]))
		"banner":
			hud.banner(d[0], d[1], Color(d[2]), d[3])
		"loot":
			for p: Dictionary in d.parts:
				haul.append(p)
			scrap += int(d.scrap)
			hud.toast(d.text)
		"astra":
			Game.add_astra(d.build)
			Game.record.bodies += 1
			reclaimed += 1
			Game.save_game()
			Sfx.ui("sever", 0.0)
			hud.banner("ASTRA RECLAIMED", "%s, %s. It is waiting in your hangar" % [d.title, d.how], Hud.GOOD, 3.6)
		"chopper_ok":
			Game.scrap -= CHOPPER_PRICE
			Game.save_game()
		"site":
			_site(d)
		"unsite":
			if live.has(d):
				if live[d]:
					live[d].queue_free()
				live.erase(d)
		"cleared":
			done[d] = 1
		"lost":
			_leave("ASTRA DOWN", "A recovery crew drags you home. The haul stays where you fell" if not haul.is_empty() or scrap > 0 else "A recovery crew drags you home", false, "hangar", false)
		"home":
			_leave("HAUL SECURED", "%d parts, %d scrap%s" % [haul.size(), scrap, ("   %d Astra reclaimed" % reclaimed) if reclaimed else ""], true, "hangar", true)
		"end":
			_leave(d.title, d.get("sub", ""), d.good, d.to, d.get("bank", false))


func _spawn(d: Dictionary) -> void:
	if by_net_id(int(d.id)):
		return
	var you: bool = d.you
	var m := add_mech(d.build, d.pos, d.yaw, {"team": d.team, "title": d.title, "paint": d.paint, "wild": d.wild,
		"captain": d.captain, "species": d.species, "pilot": pp if you else null})
	m.net_id = int(d.id)
	m.puppet = true
	m.hp_max = d.hp_max
	for c in m.hp:
		m.hp[c] = m.hp_max[c]
	if you:
		player = m
		camera.attach(m)
		if explore:
			land.warm(m.global_position)
		hud.banner("ONLINE DUEL" if not explore else "CO-OP", "With %s" % Net.other.get("callsign", "the host") if explore else "Against %s" % Net.other.get("callsign", "the host"), Hud.INK, 3.0)


func _hud(d: Array) -> void:
	match d[0]:
		"hit":
			var t := by_net_id(int(d[1]))
			if t:
				hud.mark_hit(t, d[2], d[3])
		"hurt":
			_on_player_hit(d[1], d[2], d[3])
		"melee":
			hud.melee_text(d[1])
		"broken":
			hud.toast("%s destroyed" % Parts.SLOT_NAMES[d[1]], Hud.HOT)


func net_snapshot(d: Dictionary) -> void:
	for row: PackedFloat32Array in d.m:
		var m := by_net_id(int(row[0]))
		if m:
			m.net_apply(row, by_net_id)
	for e: Array in d.fx:
		var k: String = e[0]
		var a: Array = e[1]
		match k:
			"sfx":
				Sfx.play_at(a[0], a[1], a[2], a[3])
			"shake":
				shake(a[0], a[1])
			"shot":
				var by := by_net_id(int(a[3]))
				if by:
					ghost_shot(a[0], a[1], a[2], by, by_net_id(int(a[4])))
			_:
				fx.callv(k.substr(3), a)
	if d.has("me") and player:
		player.net_apply_own(d.me)
	if d.has("x"):
		info = d.x
		countdown = info.get("countdown", 0.0)
		use_mode = info.get("use", "")
	_chopper(d.get("ch", []))


func _site(d: Dictionary) -> void:
	if live.has(d.key) or gen == null:
		return
	for s: Dictionary in gen.sites_near(d.pos, 4.0):
		if WorldGen.key(s.cell) == d.key:
			var n := Explore.dress(s, gen)
			if n:
				add_child(n)
				n.global_position = Vector3(s.pos.x, s.y - 0.2, s.pos.y)
				n.rotation.y = float(s.seed % 628) / 100.0
			live[d.key] = n
			return


func _chopper(c: Array) -> void:
	if c.is_empty():
		if chopper:
			chopper.queue_free()
			chopper = null
		return
	if chopper == null:
		chopper = Chopper.new()
		chopper.ghost = true
		add_child(chopper)
		chopper.global_position = c[0]
	chopper.net_to = c[0]
	chopper.net_yaw = c[1]


# ------------------------------------------------------------------ to the host

func _physics_process(dt: float) -> void:
	super(dt)
	if _leave_t >= 0.0 or player == null or not player.alive():
		return
	var k := player.cmd
	if k.guard != -2:
		_guard = k.guard
	Net.send_controls(NetPilot.pack(k, _guard))
	var g := _guard if _guard != -2 else player.guard
	if k.dash:
		Net.send("act", ["dash", k.dash_dir])
	if k.light:
		Net.send("act", ["light", g])
	if k.heavy:
		Net.send("act", ["heavy", g])
	if k.reload:
		Net.send("act", ["reload"])
	if k.swap >= 0:
		Net.send("act", ["swap", k.swap])
	if explore:
		if Input.is_action_just_pressed("use") and use_mode != "" and not Net.typing:
			Net.send("use")
		if Input.is_action_just_pressed("call_chopper") and not Net.typing:
			if Game.scrap < CHOPPER_PRICE:
				hud.toast("Retrieval costs %d scrap. You have %d in the bank" % [CHOPPER_PRICE, Game.scrap], Hud.HOT)
				Sfx.ui("deny")
			else:
				Net.send("chopper")
		_scan_biome()


func _process(dt: float) -> void:
	if explore and player and is_inside_tree():
		land.follow(player.global_position)
	_draw_cables()
	if _leave_t >= 0.0:
		_leave_t -= dt
		if _leave_t < 0.0:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			if _leave_to != "online":
				Net.close()
			Game.save_game()
			Game.go(_leave_to)


## The session is over for this guest: show why, keep or lose the haul, then leave.
func _leave(title: String, sub: String, good: bool, to: String, bank: bool) -> void:
	if _leave_t >= 0.0:
		return
	_leave_t = 4.0
	_leave_to = to
	over = true
	if bank:
		for p in haul:
			Game.add_part(p.id, p.q)
		Game.scrap += scrap
		if not haul.is_empty() or scrap > 0:
			Game.record.hunts += 1
	haul = []
	scrap = 0
	Net.detach()
	hud.banner(title, sub, Hud.GOOD if good else Hud.HOT)
	Sfx.ui("win" if good else "lose", -2.0)


func _draw_cables() -> void:
	for m in mechs:
		var t: Mech = m.towing if is_instance_valid(m) else null
		var c: MeshInstance3D = _cables.get(m)
		if t and is_instance_valid(t):
			if c == null:
				c = MeshInstance3D.new()
				c.mesh = BoxMesh.new()
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color("#1d222b")
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				c.material_override = mat
				add_child(c)
				_cables[m] = c
			var a: Vector3 = m.model.back.global_position
			var b: Vector3 = t.center()
			c.visible = true
			c.global_transform = Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP) * Basis.from_scale(Vector3(0.18, 0.18, a.distance_to(b))), (a + b) * 0.5 + Vector3.DOWN * 0.8)
		elif c:
			c.visible = false


func _scan_biome() -> void:
	if Engine.get_physics_frames() % 30 != 0:
		return
	var b := gen.biome(player.global_position.x, player.global_position.z)
	if b != _biome:
		if _biome != "":
			hud.toast(Biomes.DB[b].name)
		_biome = b


# ------------------------------------------------------------------ what the HUD asks for

func use_text() -> String:
	return use_mode


func objective() -> Array:
	if not explore:
		return info.get("obj", ["ONLINE DUEL", "Against %s" % Net.other.get("callsign", ""), "Your Astra against theirs"])
	var far := roundi(Vector2(player.global_position.x, player.global_position.z).length()) if player else 0
	return [Biomes.DB[_biome].name.to_upper() if _biome != "" else "CO-OP", "Haul: %d parts, %d scrap%s" % [haul.size(), scrap, ("   %d reclaimed" % reclaimed) if reclaimed else ""], "%d m from the Oasis     with %s" % [far, Net.other.get("callsign", "")]]


func marks() -> Array:
	var out: Array = []
	if explore:
		out.append([Vector3.ZERO, "Oasis", Hud.SUN])
	for m in mechs:
		if m != player and m.team == 0 and m.alive():
			out.append([m.global_position, m.title, Hud.ICE])
	if explore and player:
		var p := Vector2(player.global_position.x, player.global_position.z)
		var near := gen.sites_near(p, 760.0).filter(func(s: Dictionary) -> bool: return not done.has(WorldGen.key(s.cell)) and not live.has(WorldGen.key(s.cell)))
		near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.distance_to(p) < b.pos.distance_to(p))
		for s: Dictionary in near.slice(0, 5):
			out.append([Vector3(s.pos.x, 0, s.pos.y), Explore.SITE_NAMES[s.type], Hud.GOOD if s.type == "cache" else (Hud.INK if s.type == "bones" else Hud.HOT)])
	return out
