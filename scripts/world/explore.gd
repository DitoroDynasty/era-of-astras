class_name Explore
extends Salvage
## The open world. One Oasis in the middle of a land rolled from Game.world.seed.
## Sites wake up as you approach and stay cleared once you have dealt with them.

const PAD_R := 13.0
const OASIS_R := 80.0          # inside the walls: a towed captain is home
const NO_GO := 135.0           # Dolls will not come this close to the Oasis guns
const GUEST_AT := Vector2(10, 8)  # online co-op: where the guest's Astra arrives, on the pad
const SITE_NAMES := {"den": "Platoon", "rogue": "Reclaimer", "cache": "Supplies", "bones": "Wreck"}

var gen: WorldGen
var land: OpenTerrain
var live := {}                # cell key -> {"mechs": [], "node": Node3D, "site": site}
var calm := 0.0
var biome := "dunes"
var map: WorldMap
var _tick := 0.0
var _named := {"dunes": true}
var hard := false              # the scavenger start
var _hint := 0.0
var _hints := [[2.0, "WASD  walk"], [8.0, "Mouse  aim     Left and right click  fire"], [15.0, "Get back to the Oasis. Follow the yellow mark"], [26.0, "Shift  jump aside"]]
var _near_sites: Array = []


func _ready() -> void:
	gen = WorldGen.new(int(Game.world.seed))
	land = OpenTerrain.new(gen)
	bounds = WorldGen.RADIUS - 60.0
	var start := Vector2.ZERO
	var yaw := 0.0
	hard = Game.pilot.get("origin", "") == "scavenger" and not Game.pilot.get("started", false) and not Net.is_host()
	if hard:
		Game.options.seen_controls_3 = true      # the hard way: nobody explains anything
		start = Vector2.from_angle(randf() * TAU) * 420.0
		yaw = atan2(start.x, start.y)
	_enter_mission(land, start, yaw)
	player.global_position = Vector3(start.x, land.height(start.x, start.y) + 1.5, start.y)
	player.model.plant()
	camera.attach(player)
	add_child(HomeBase.new())
	map = WorldMap.new()
	map.world = self
	hud.add_child(map)
	if hard:
		hud.banner("IT STILL MOVES", "Barely. Get it home", Hud.INK, 4.0)
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var near := start + Vector2.from_angle(rng.randf() * TAU) * 120.0
		for m: Mech in spawn_platoon(Spawner.platoon(0, rng, ["medium", "light"]).slice(0, 3), near, true):
			(m.pilot as AIPilot).no_go = NO_GO
		live["start"] = {"site": {"type": "den", "pos": near, "cell": Vector2i(9999, 9999)}, "mechs": mechs.slice(1), "node": null}
	else:
		hud.banner(Biomes.DB.dunes.name.to_upper(), "The Oasis is behind you. Everything else is Doll country" if Game.world.done.is_empty() else "Back outside", Hud.INK, 3.5)
	if Net.is_host():
		# co-op: the guest's own Astra rolls out onto the pad beside you
		remote = add_mech(Net.other.build, Vector3(GUEST_AT.x, land.height(GUEST_AT.x, GUEST_AT.y) + 1.0, GUEST_AT.y), 0.0,
			{"team": 0, "title": Net.other.get("callsign", "Guest"), "paint": Net.other.paint, "pilot": NetPilot.new()})
		var nh := NetHost.new()
		nh.mission = self
		nh.remote = remote
		add_child(nh)
		hud.banner("CO-OP", "%s rides out with you" % remote.title, Hud.INK, 3.0)
	_scan()


func _exit_tree() -> void:
	if Net.is_host():
		Net.close()       # a co-op trip ends when the host goes home


func _process(dt: float) -> void:
	super(dt)
	if player and is_inside_tree():   # super() may have just left this scene
		land.also = [remote.global_position] if remote and is_instance_valid(remote) else []
		land.follow(player.global_position)


func _physics_process(dt: float) -> void:
	super(dt)
	if over or not is_inside_tree():   # entering the base leaves this scene at once
		return
	calm += dt
	if hard:
		_hint += dt
		while not _hints.is_empty() and _hint >= _hints[0][0]:
			hud.toast(_hints.pop_front()[1], Hud.SUN)
		if Vector2(player.global_position.x, player.global_position.z).length() < OASIS_R:
			hard = false
			Game.pilot.started = true
			Game.save_game()
			hud.banner("YOU MADE IT", "The Oasis takes you in. You are a Reclaimer now", Hud.GOOD, 4.0)
	var who_all := players()
	for who in who_all:
		var tow: Mech = who.towing
		if tow and Vector2(tow.global_position.x, tow.global_position.z).length() < OASIS_R + 10.0:
			capture(tow, "towed home", false, who)
	for m in mechs:
		if m.alive() and not who_all.has(m):
			var d := 1e9
			for who in who_all:
				d = minf(d, m.global_position.distance_to(who.global_position))
			m.set_physics_process(d < 330.0 and land.solid_at(m.global_position))
			if d < 230.0 and m.pilot is AIPilot and (m.pilot as AIPilot).awake:
				calm = 0.0
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.5
		_scan()


func _on_player_hit(c: String, dmg: float, from: Vector3) -> void:
	super(c, dmg, from)
	calm = -3.0


func _scan() -> void:
	var p := Vector2(player.global_position.x, player.global_position.z)
	Game.world.seen["%d,%d" % [floori(p.x / 100.0), floori(p.y / 100.0)]] = 1
	var b := gen.biome(p.x, p.y)
	if b != biome:
		biome = b
		if calm > 2.0 and not _named.has(b):
			hud.banner(Biomes.DB[b].name.to_upper(), "", Hud.INK, 2.4)
			_named[b] = true
		else:
			hud.toast(Biomes.DB[b].name)
	_near_sites = gen.sites_near(p, 760.0).filter(func(s: Dictionary) -> bool: return not Game.world.done.has(WorldGen.key(s.cell)))
	var ps: Array = [p]
	if remote and is_instance_valid(remote):
		var q := Vector2(remote.global_position.x, remote.global_position.z)
		ps.append(q)
		for s: Dictionary in gen.sites_near(q, 400.0):
			if not Game.world.done.has(WorldGen.key(s.cell)) and not _near_sites.has(s):
				_near_sites.append(s)
	var near := func(s: Dictionary, r: float) -> bool:
		for x: Vector2 in ps:
			if s.pos.distance_to(x) < r:
				return true
		return false
	for s: Dictionary in _near_sites:
		var k := WorldGen.key(s.cell)
		if not live.has(k) and near.call(s, 290.0) and land.solid_at(Vector3(s.pos.x, 0, s.pos.y)):
			live[k] = {"site": s, "mechs": _open_site(s), "node": _dress(s)}
			if remote:
				Net.send("site", {"key": k, "pos": s.pos})
	for k: String in live.keys():
		var e: Dictionary = live[k]
		var alive := false
		var busy := false
		e.mechs = e.mechs.filter(func(m: Variant) -> bool: return is_instance_valid(m))
		for m: Mech in e.mechs:
			if m.alive():
				alive = true
				busy = busy or (m.pilot as AIPilot).awake
		if not alive and e.site.type in ["den", "rogue"] and not Game.world.done.has(k):
			Game.world.done[k] = 1
			hud.toast("%s cleared" % {"den": "Platoon", "rogue": "Rogue Reclaimer"}[e.site.type], Hud.GOOD)
			if remote:
				Net.send("cleared", k)
				Net.send("toast", ["%s cleared" % {"den": "Platoon", "rogue": "Rogue Reclaimer"}[e.site.type], Hud.GOOD.to_html()])
		if not near.call(e.site, 470.0) and not busy:
			for m: Mech in e.mechs:
				if not is_instance_valid(m) or m.towed_by != null or (chopper and is_instance_valid(chopper) and chopper.target == m):
					continue
				mechs.erase(m)
				m.queue_free()
			if e.node:
				e.node.queue_free()
			live.erase(k)
			if remote:
				Net.send("unsite", k)


func _open_site(s: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = s.seed
	var bio := gen.biome(s.pos.x, s.pos.y)
	var pool: Array = Biomes.DB[bio].wild
	var out: Array = []
	match s.type:
		"den":
			out = spawn_platoon(Spawner.platoon(s.ring, rng, ["medium", "medium", "light"] if s.ring == 0 else pool), s.pos, true)
		"rogue":
			out.append(spawn(Spawner.pilot(s.ring, rng), s.pos, true))
	for m: Mech in out:
		(m.pilot as AIPilot).no_go = NO_GO
	return out


## Scenery that marks a site.
func _dress(s: Dictionary) -> Node3D:
	var body := dress(s, gen)
	if body == null:
		return null
	add_child(body)
	body.global_position = Vector3(s.pos.x, s.y - 0.2, s.pos.y)
	body.rotation.y = float(s.seed % 628) / 100.0
	return body


## The same scenery for anyone with the same land, the online guest included.
static func dress(s: Dictionary, gen: WorldGen) -> Node3D:
	var k := MeshKit.new()
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var pal: Array = Biomes.DB[gen.biome(s.pos.x, s.pos.y)].pal
	match s.type:
		"cache":
			k.block(Vector3(0, 1.6, 0), Vector3(4.2, 3.2, 3.2), MeshKit.PALE)
			k.block(Vector3(0, 1.8, 0), Vector3(4.4, 0.8, 3.4), MeshKit.TRIM)
			k.block(Vector3(2.9, 0.9, 1.6), Vector3(1.8, 1.8, 1.8), MeshKit.MAIN, Vector3(0, 24, 0))
			k.tube(Vector3(-1.2, 7.5, 0), 0.14, 0.1, 9.0, MeshKit.DARK, Vector3.ZERO, 5)
			k.block(Vector3(-1.2, 12.2, 0), Vector3(0.9, 0.9, 0.9), MeshKit.GLOW)
			pal = ["#efe9da", "#ff5a36", "#2b323d", "#7dffcf", "#efe9da", "#8b95a1"]
			_box(body, Vector3(4.2, 3.2, 3.2), Vector3(0, 1.6, 0))
		"den":
			# where a drop pod came down: a scorched ring and the split shell of the pod
			var rng := RandomNumberGenerator.new()
			rng.seed = s.seed + 1
			k.tube(Vector3(0, 0.05, 0), 19.0, 19.0, 0.2, MeshKit.DARK, Vector3.ZERO, 14)
			for i in 6:
				var a := TAU * i / 6.0 + rng.randf() * 0.3
				var h := rng.randf_range(5, 9)
				k.block(Vector3(cos(a) * 5.5, h * 0.35, sin(a) * 5.5), Vector3(3.2, h, 0.5), MeshKit.ALIEN, Vector3(rad_to_deg(sin(a)) * 0.5, -rad_to_deg(a) + 90, -rad_to_deg(cos(a)) * 0.5 + 28), Vector2(0.4, 0.2), Vector2.ZERO, 0.3)
			k.ball(Vector3(0, 0.6, 0), Vector3(3.0, 1.2, 3.0), MeshKit.ALIEN)
			for i in 9:
				k.block(Vector3(rng.randf_range(-15, 15), 0.3, rng.randf_range(-15, 15)), Vector3(rng.randf_range(1, 3), 0.7, rng.randf_range(1, 2)), MeshKit.ALIEN, Vector3(rng.randf_range(-14, 14), rng.randf_range(0, 180), 0))
			pal = ["#6a9078", "#557a64", "#2a2a2a", "#dafff0", "#efe9da", "#8b95a1"]
		"bones":
			for i in 8:
				var f := 1.0 - absf(i - 3.2) * 0.12
				var z := (i - 3.5) * 12.0
				for side: float in [-1.0, 1.0]:
					k.block(Vector3(side * 17 * f, 8 * f, z), Vector3(3.2, 19 * f, 2.6), MeshKit.PALE, Vector3(0, 0, side * 14), Vector2(0.75, 0.8))
					k.block(Vector3(side * 10.5 * f, 22 * f, z), Vector3(2.6, 17 * f, 2.2), MeshKit.PALE, Vector3(0, 0, side * 58), Vector2(0.7, 0.8))
					_box(body, Vector3(3.2, 22 * f, 2.8), Vector3(side * 17 * f, 6, z))
				k.block(Vector3(0, 25.5 * f, z), Vector3(5, 4, 9.6), MeshKit.METAL)
			pal = ["#6a9078", "#557a64", "#2a332e", "#dafff0", "#a9c4b2", "#557a64"]
		_:
			body.free()
			return null
	var mi := MeshInstance3D.new()
	mi.mesh = k.commit()
	mi.material_override = MeshKit.material(pal)
	body.add_child(mi)
	return body


static func _box(b: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.position = at
	b.add_child(cs)


# ------------------------------------------------------------------ using things

func _find_use_for(who: Mech) -> Array:
	var p := Vector2(who.global_position.x, who.global_position.z)
	if who == player:
		if p.length() < PAD_R and (not haul.is_empty() or player.ratio() < 0.999 or calm > 1.0 and _been_out):
			return ["base", null]
		if p.length() > 60.0:
			_been_out = true
	elif p.length() < PAD_R and _guest_out:
		return ["base", null]
	elif p.length() > 60.0:
		_guest_out = true
	for k: String in live:
		var s: Dictionary = live[k].site
		if s.type == "cache" and not Game.world.done.has(k) and s.pos.distance_to(p) < 15.0:
			return ["cache", k]
	return ["", null]


var _guest_out := false


func _use_text_remote(mode: String) -> String:
	return {"base": "E  go home: bank your haul and leave the session", "cache": "E  repair and rearm"}.get(mode, "")


var _been_out := false


func use_text() -> String:
	return {"base": "E  enter the Oasis", "cache": "E  repair and rearm"}.get(use_mode, super())


func _use(mode: String, target: Variant, who: Mech) -> void:
	if mode == "cache":
		Game.world.done[target] = 1
		if remote:
			Net.send("cleared", target)
		who.patch_up(0.6)
		if randf() < 0.5:
			var pool := Parts.DB.keys().filter(func(i: String) -> bool: return Parts.DB[i].family == "human" and Parts.DB[i].get("price", 9999) < 1000)
			var id: String = pool[randi() % pool.size()]
			var part := {"id": id, "q": randf_range(0.6, 0.85)}
			if who == remote:
				Net.send("loot", {"parts": [part], "scrap": 0, "text": "Found a %s" % Parts.DB[id].name})
			else:
				haul.append(part)
				hud.toast("Found a %s" % Parts.DB[id].name, Hud.GOOD)
		else:
			tell(who, "Repaired and rearmed", Hud.GOOD)
	elif mode == "base" and who == remote:
		# the guest goes home: their haul is banked in their own game, and the trip ends for them
		Net.send("home")
		hud.banner("%s WENT HOME" % remote.title.to_upper(), "", Hud.INK, 2.5)
		mechs.erase(remote)
		remote.queue_free()
		remote = null
	elif mode == "base":
		if remote:
			Net.send("end", {"title": "HOST WENT HOME", "sub": "The trip is over. Your haul is banked", "good": true, "to": "hangar", "bank": true})
		bank()
		if not haul.is_empty() or scrap > 0 or reclaimed > 0:
			Game.record.hunts += 1
			end_mission({"good": true, "title": "HAUL SECURED", "sub": "%d parts, %d scrap%s" % [haul.size(), scrap, ("   %d Astra reclaimed" % reclaimed) if reclaimed else ""], "gained": haul}, 2.2)
		else:
			Game.go("hangar")


func _lost() -> void:
	if remote:
		Net.send("end", {"title": "HOST IS DOWN", "sub": "The trip is over. The convoy brings your haul home", "good": false, "to": "hangar", "bank": true})
	end_mission({"good": false, "title": "ASTRA DOWN", "sub": "A recovery crew drags you home. The haul stays where you fell" if not haul.is_empty() or scrap > 0 else "A recovery crew drags you home"})


func objective() -> Array:
	var far := roundi(Vector2(player.global_position.x, player.global_position.z).length())
	return [Biomes.DB[biome].name.to_upper(), haul_text(), "%d m from the Oasis     M  map" % far]


func marks() -> Array:
	var out: Array = [[Vector3.ZERO, "Oasis", Hud.SUN]]
	var p := Vector2(player.global_position.x, player.global_position.z)
	_near_sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.distance_to(p) < b.pos.distance_to(p))
	for s: Dictionary in _near_sites.slice(0, 5):
		var e: Variant = live.get(WorldGen.key(s.cell))
		if e and s.type not in ["cache", "bones"]:
			continue      # its machines are on the compass themselves
		out.append([Vector3(s.pos.x, 0, s.pos.y), SITE_NAMES[s.type], Hud.GOOD if s.type == "cache" else (Hud.INK if s.type == "bones" else Hud.HOT)])
	return out
