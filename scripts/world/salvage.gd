class_name Salvage
extends Mission
## Missions where you fight for what you can carry home: limbs and scrap from destroyed Dolls,
## and whole Astras from captains you disable and bring back, on a tow cable or under a chopper.
## Online, the guest earns their own: whoever destroys or brings home gets it, in their own save.

const CHOPPER_PRICE := 250
const TOW_REACH := 18.0

var haul: Array = []          # [{id, q}] lost if you are destroyed
var scrap := 0                # also lost if you are destroyed
var reclaimed := 0            # Astras banked this mission
var chopper_free := false     # training
var use_mode := ""            # "" or an action from use_text()
var use_target: Variant
var chopper: Chopper
var remote: Mech              # online: the guest's machine, driven by their controls
var _cables := {}
var _remote_lost := false


func spawn(info: Dictionary, at: Vector2, roamer: bool) -> Mech:
	var ai := AIPilot.make(info.brain, info.skill)
	ai.roamer = roamer
	ai.awake = not roamer
	ai.home = Vector3(at.x, 0, at.y)
	if not info.has("species"):
		ai.notice = 130.0
	var m := add_mech(info.build, Vector3(at.x, terrain.height(at.x, at.y) + 1.0, at.y), randf() * TAU,
		{"team": 1, "wild": info.has("species"), "captain": info.get("captain", false), "species": info.get("species", ""), "title": info.title, "paint": info.paint, "tough": info.tough, "pilot": ai})
	m.set_meta("scrap", info.get("scrap", 0))
	m.finished.connect(_on_finished)
	m.fell.connect(func(f: Mech) -> void:
		if f.can_be_taken():
			tell_all("CAPTAIN DISABLED", "Hook it with E and tow it home, or call a chopper with B"))
	m.part_broken.connect(func(_m: Mech, c: String) -> void: hud.toast("%s: %s broken off" % [m.title, Parts.SLOT_NAMES[c].to_lower()]))
	return m


## Spawns a platoon around a point and ties them together so they wake as one.
func spawn_platoon(infos: Array, at: Vector2, roamer: bool, spread := 14.0) -> Array:
	var out: Array = []
	for i in infos.size():
		var p := at + Vector2.from_angle(TAU * i / infos.size() + randf() * 0.5) * (0.0 if infos[i].get("captain", false) else spread)
		out.append(spawn(infos[i], p, roamer))
	var squad: Array = out.map(func(m: Mech) -> AIPilot: return m.pilot)
	for m: Mech in out:
		(m.pilot as AIPilot).squad = squad
	return out


# ------------------------------------------------------------------ telling the right player

func tell(who: Mech, text: String, c := Hud.INK) -> void:
	if who != null and who == remote:
		Net.send("toast", [text, c.to_html()])
	else:
		hud.toast(text, c)


func tell_all(title: String, sub: String, c := Hud.GOOD, life := 3.0) -> void:
	hud.banner(title, sub, c, life)
	if remote:
		Net.send("banner", [title, sub, c.to_html(), life])


func _on_finished(m: Mech, by: Mech, taken: bool) -> void:
	if taken:
		return
	var parts: Array = []
	var slots := ["head", "legs", "arm_l", "arm_r"]
	if not m.wild:
		slots += ["back", "held_1", "held_2", "held_3", "reactor", "booster"]
	for s in slots:
		var id: String = m.build[s].id
		if id in ["empty_back", "empty_held", "bare_back"] or (s.begins_with("held") and m.hand_slot == "" and not m.rack.is_empty()) or (m.hp.has(s) and m.broken(s)):
			continue
		if s in ["reactor", "booster"] and randf() < 0.5:
			continue
		var q: float = 0.85 if not m.hp.has(s) else lerpf(0.6, 1.0, m.ratio(s))
		parts.append({"id": id, "q": q * m.build[s].q})
	var sc: int = m.get_meta("scrap", 0)
	var text := "Captain destroyed. Its frame is lost; %d parts and %d scrap survive" % [parts.size(), sc] if m.captain else "%s down: %d parts, %d scrap" % [m.title, parts.size(), sc]
	if by != null and by == remote:
		Net.send("loot", {"parts": parts, "scrap": sc, "text": text})
		hud.toast("%s took %s" % [remote.title, m.title])
		return
	haul.append_array(parts)
	scrap += sc
	hud.toast(text, Hud.SUN if m.captain else Hud.INK)


## A disabled captain becomes an Astra in the hangar of whoever brought it home, right now.
func capture(m: Mech, how: String, keep := false, who: Mech = null) -> void:
	if who == null:
		who = player
	var b := {}
	for s in Parts.SLOTS:
		var q: float = m.build[s].q
		if m.hp.has(s):
			q *= lerpf(0.55, 1.0, m.ratio(s)) if not m.broken(s) else 0.5
		b[s] = {"id": m.build[s].id, "q": q}
	if who == remote:
		Net.send("astra", {"build": b, "title": m.title, "how": how})
		hud.banner("%s RECLAIMED ONE" % remote.title.to_upper(), "%s, %s" % [m.title, how], Hud.GOOD, 3.0)
	else:
		Game.add_astra(b)
		reclaimed += 1
		Game.record.bodies += 1
		Game.save_game()
		Sfx.ui("sever", 0.0)
		hud.banner("ASTRA RECLAIMED", "%s, %s. It is waiting in the hangar" % [m.title, how], Hud.GOOD, 3.6)
		if remote:
			Net.send("banner", ["%s RECLAIMED ONE" % player.title.to_upper(), "%s, %s" % [m.title, how], Hud.GOOD.to_html(), 3.0])
	m.reclaim(who)
	if not keep:
		mechs.erase(m)
		m.queue_free()


# ------------------------------------------------------------------ the E and B keys

func _physics_process(dt: float) -> void:
	super(dt)
	if over or not is_inside_tree():
		return
	if not player.alive():
		_lost()
		return
	if remote and not _remote_lost and not remote.alive():
		_remote_lost = true
		Net.send("lost")
		hud.banner("%s IS DOWN" % remote.title.to_upper(), "A recovery crew drags them home", Hud.HOT, 3.0)
	var u := use_for(player)
	use_mode = u[0]
	use_target = u[1]
	if use_mode != "" and Input.is_action_just_pressed("use") and not Net.typing:
		_act(use_mode, use_target, player)
	if Input.is_action_just_pressed("call_chopper") and not Net.typing:
		_call_chopper(player)


## What E would do for this player right now: [mode, target].
func use_for(who: Mech) -> Array:
	if who.towing:
		return ["drop", who.towing]
	for m in mechs:
		if m.can_be_taken() and m.towed_by == null and m.global_position.distance_to(who.global_position) < TOW_REACH:
			return ["tow", m]
	return _find_use_for(who)


func _act(mode: String, target: Variant, who: Mech) -> void:
	match mode:
		"tow":
			var m: Mech = target
			who.towing = m
			m.towed_by = who
			Sfx.play_at("reload", m.global_position, 4.0, 0.6)
			tell(who, "Cable on. Bring it home", Hud.GOOD)
		"drop":
			var m: Mech = target
			m.towed_by = null
			who.towing = null
			Sfx.play_at("click", m.global_position, 2.0, 0.6)
		_:
			_use(mode, target, who)


func _call_chopper(who: Mech) -> void:
	if chopper and is_instance_valid(chopper):
		tell(who, "A chopper is already on its way")
		return
	var m: Mech = who.towing
	if m == null:
		for o in mechs:
			if o.can_be_taken() and o.global_position.distance_to(who.global_position) < 60.0:
				m = o
	if m == null:
		tell(who, "Nothing here to retrieve. Disable a captain first", Hud.SUN)
		if who == player:
			Sfx.ui("deny")
		return
	if who == player:
		if not chopper_free and Game.scrap < CHOPPER_PRICE:
			hud.toast("Retrieval costs %d scrap. You have %d in the bank" % [CHOPPER_PRICE, Game.scrap], Hud.HOT)
			Sfx.ui("deny")
			return
		if not chopper_free:
			Game.scrap -= CHOPPER_PRICE
	else:
		Net.send("chopper_ok")      # the guest checked and pays from their own bank
	chopper = Chopper.new()
	chopper.mission = self
	chopper.target = m
	chopper.caller = who
	add_child(chopper)
	tell(who, "Chopper inbound. Keep the area clear", Hud.GOOD)


func use_text() -> String:
	return use_text_for(use_mode)


func use_text_for(mode: String) -> String:
	match mode:
		"tow": return "E  hook the tow cable      B  chopper (%s)" % ("free" if chopper_free else "%d scrap" % CHOPPER_PRICE)
		"drop": return "E  drop the cable      B  chopper (%s)" % ("free" if chopper_free else "%d scrap" % CHOPPER_PRICE)
	return ""


func _process(dt: float) -> void:
	super(dt)
	if not is_inside_tree() or player == null:
		return
	for who in players():
		var m: Mech = who.towing
		var c: MeshInstance3D = _cables.get(who)
		if m and is_instance_valid(m):
			if c == null:
				c = MeshInstance3D.new()
				c.mesh = BoxMesh.new()
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color("#1d222b")
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				c.material_override = mat
				add_child(c)
				_cables[who] = c
			var a: Vector3 = who.model.back.global_position
			var b: Vector3 = m.center()
			var mid := (a + b) * 0.5 + Vector3.DOWN * 0.8
			c.visible = true
			c.global_transform = Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP) * Basis.from_scale(Vector3(0.18, 0.18, a.distance_to(b))), mid)
		elif c:
			c.visible = false


# ------------------------------------------------------------------ online, host side

## A request from the guest: E or B.
func net_request(kind: String, _data: Variant) -> void:
	if remote == null or not remote.alive() or over:
		return
	match kind:
		"use":
			var u := use_for(remote)
			if u[0] != "":
				_act(u[0], u[1], remote)
		"chopper":
			_call_chopper(remote)


## What the guest's HUD should show that only the host knows.
func net_info() -> Dictionary:
	var u: Array = use_for(remote) if remote and remote.alive() else ["", null]
	return {"use": use_text_for(u[0]) if u[0] in ["tow", "drop"] else _use_text_remote(u[0])}


func _use_text_remote(_mode: String) -> String:
	return ""


func net_left() -> void:
	if remote and is_instance_valid(remote):
		hud.banner("%s LEFT" % remote.title.to_upper(), "", Hud.SUN, 2.5)
		if remote.towing:
			remote.towing.towed_by = null
		mechs.erase(remote)
		remote.queue_free()
	remote = null


func _find_use_for(_who: Mech) -> Array:
	return ["", null]


func _use(_mode: String, _target: Variant, _who: Mech) -> void:
	pass


func _lost() -> void:
	pass


func bank() -> void:
	for p in haul:
		Game.add_part(p.id, p.q)
	Game.scrap += scrap


func haul_text() -> String:
	return "Haul: %d parts, %d scrap%s" % [haul.size(), scrap, ("   %d reclaimed" % reclaimed) if reclaimed > 0 else ""]
