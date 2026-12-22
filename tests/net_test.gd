extends Node
## Two copies of the game talking over 127.0.0.1. Run a host and a guest at the same time:
##   ASTRA_TEST=1 godot --headless tests/net_test.tscn -- role=host mode=duel
##   ASTRA_TEST=1 godot --headless tests/net_test.tscn -- role=guest mode=duel
## Both are driven by AI pilots. Every two seconds each prints what it believes, so the logs can be
## compared: the guest's puppets should sit where the host's machines really are.
var role := "host"
var mode := "duel"
var port := 24777
var t0 := 0
var limit := 60.0
var _log := 0.0
var _t := 0.0

class Walk extends Pilot:
	var dir := Vector3.FORWARD
	func think(m: Mech, _dt: float) -> void:
		m.cmd.move = dir
		m.cmd.glide = true
		m.cmd.aim = m.eye() + dir * 50.0
		m.cmd.dash = false
		for s in m.cmd.fire:
			m.cmd.fire[s] = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for x in OS.get_cmdline_user_args():
		if x.begins_with("role="): role = x.substr(5)
		if x.begins_with("mode="): mode = x.substr(5)
		if x.begins_with("time="): limit = float(x.substr(5))
	seed(11 if role == "host" else 12)
	Game.new_game("military", role.capitalize(), "Anvil" if role == "host" else "Kite", Color("#d9572f") if role == "host" else Color("#3f8fd0"))
	Game.locked = false
	Game.options.seen_controls_3 = true
	if mode == "melee":
		Game.add_part("carver", 0.9)
		Game.equip("held_1", "carver")
		Game.equip("held_2", "empty_held")
	reparent.call_deferred(get_tree().root)
	await get_tree().process_frame
	get_tree().current_scene = null
	Game.go("online")
	await get_tree().process_frame
	await get_tree().process_frame
	if role == "host":
		Net.host(port)
		while not Net.online:
			await get_tree().process_frame
		print("[host] guest joined: ", Net.other.callsign)
		await get_tree().create_timer(0.5).timeout
		get_tree().current_scene._start("explore" if mode == "explore" else "duel")
	else:
		await get_tree().create_timer(4.0 if OS.has_environment("LATE") else 1.0).timeout
		Net.join("127.0.0.1", port)
		while get_tree().current_scene == null or get_tree().current_scene.name != "net_view":
			await get_tree().process_frame
		print("[guest] in the session")
	await get_tree().process_frame
	await get_tree().process_frame
	var sc: Node = get_tree().current_scene
	while sc.get("player") == null:
		await get_tree().process_frame
	if mode == "explore":
		var w := Walk.new()
		w.dir = Vector3(1, 0, 0) if role == "guest" else Vector3(-1, 0, 0)
		sc.player.pilot = w
	elif not OS.has_environment("NOAI"):
		sc.player.pilot = AIPilot.make("duelist", 0.6)
	print("[%s] driving %s, net id %d" % [role, sc.player.title, sc.player.net_id])

func _physics_process(dt: float) -> void:
	var sc: Node = get_tree().current_scene
	_t += dt
	if _t > limit:
		print("[%s] time up" % role)
		get_tree().quit()
		return
	if role == "guest" and mode == "explore" and not has_meta("b0"):
		set_meta("b0", [Game.bays.size(), Game.scrap, Game.parts.size()])
	if role == "guest" and mode == "explore" and sc and sc.name == "Hangar" and not get_meta("done", false):
		set_meta("done", true)
		var b: Array = get_meta("b0")
		print("[guest] home in the hangar: Astras %d -> %d, scrap %d -> %d, parts %d -> %d, still online %s" % [b[0], Game.bays.size(), b[1], Game.scrap, b[2], Game.parts.size(), Net.online])
	if sc == null or not sc.has_method("by_net_id"):
		if sc and sc.name == "online" and _t > 8.0 and not get_meta("back", false):
			set_meta("back", true)
			print("[%s] back in the lobby, still online: %s" % [role, Net.online])
		return
	if mode == "explore" and role == "host" and _t > 8.0 and not get_meta("tp", false) and sc.get("remote"):
		set_meta("tp", true)
		var l: OpenTerrain = sc.land
		l.warm(Vector3(-600, 0, 0))
		sc.player.global_position = Vector3(-600, l.height(-600, 0) + 3.0, 0)
		sc.remote.global_position = Vector3(600, l.height(600, 0) + 3.0, 0)
		print("[host] teleported both: host west, guest east")
	if mode == "explore" and _t > 10.0 and fmod(_t, 6.0) < dt:
		var info: Array = []
		var land: OpenTerrain = sc.land
		for m: Mech in sc.mechs:
			if is_instance_valid(m) and (m == sc.get("player") or m == sc.get("remote")):
				var near := 0
				for o: Mech in sc.mechs:
					if is_instance_valid(o) and o.team == 1 and o.global_position.distance_to(m.global_position) < 320.0:
						near += 1
				info.append("%s y%.1f ground%.1f solid=%s dolls_near=%d" % [m.title, m.global_position.y, land.height(m.global_position.x, m.global_position.z), land.solid_at(m.global_position), near])
		print("[%s] %s" % [role, "   ".join(info)])
	if mode == "explore" and role == "host" and sc.get("remote") and not "calm" in OS.get_cmdline_user_args():
		var r: Mech = sc.remote
		if _t > 20.0 and not get_meta("loot", false):
			set_meta("loot", true)
			for o: Mech in sc.mechs:
				if o.team == 1 and o.alive() and not o.captain:
					o.take_hit("body", 1e6, 0, Vector3.FORWARD, r)
					print("[host] guest destroyed %s" % o.title)
					break
			for o: Mech in sc.mechs:
				if o.captain and o.alive() and o.state == Mech.UP:
					o.hp.body = o.hp_max.body * 0.3
					o.stagger(9999)
					r.global_position = o.global_position + Vector3(8, 1, 0)
					sc._act("tow", o, r)
					print("[host] guest disabled %s and hooked it: %s" % [o.title, r.towing == o])
					break
		if _t > 20.5 and _t < 23.5 and fmod(_t, 0.5) < dt:
			var c: Variant = get_meta("cap", null)
			print("[host] t%.1f towing=%s" % [_t, r.towing.title + " " + str(r.towing.state) if r.towing else "none"])
		if _t > 23.0 and not get_meta("home", false) and r.towing:
			set_meta("home", true)
			var l: OpenTerrain = sc.land
			l.warm(Vector3(20, 0, 20))
			r.global_position = Vector3(20, l.height(20, 20) + 2.0, 20)
			r.towing.global_position = Vector3(32, l.height(32, 26) + 2.0, 26)
			print("[host] guest dragged it to the Oasis")
		if _t > 27.0 and not get_meta("bye", false):
			set_meta("bye", true)
			sc._use("base", null, r)
			print("[host] guest went home; remote now %s" % sc.remote)
	if role == "guest" and "typing" in OS.get_cmdline_user_args() and _t > 9.0 and not has_meta("typed") and sc.get("hud"):
		set_meta("typed", true)
		sc.hud._open_chat()
		sc.hud._chat_edit.text = "pull back to the bridge"
	for x in OS.get_cmdline_user_args():
		if x.begins_with("shots="):
			for v in x.substr(6).split(","):
				if absf(_t - float(v)) < dt * 0.6 and not has_meta("s" + v):
					set_meta("s" + v, true)
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_jpg("/tmp/net_%s_%s.jpg" % [role, v], 0.9)
	if _t > 7.0 and role == "guest" and not has_meta("said") and not "nochat" in OS.get_cmdline_user_args():
		set_meta("said", true)
		Net.say("hello from the guest, follow me east")
	if role == "host" and Net.chat_log.size() == 1 and not has_meta("said"):
		set_meta("said", true)
		Net.say("on my way. watch the captain")
	if _t > 9.0 and not has_meta("log"):
		set_meta("log", true)
		print("[%s] chat: %s" % [role, str(Net.chat_log.map(func(l: Array) -> String: return "%s: %s" % [l[0], l[1]]))])
	if "trace" in OS.get_cmdline_user_args() and fmod(_t, 0.25) < dt:
		print("[%s] t=%.2f clock=%.2f scene=%s" % [role, _t, Time.get_ticks_msec() / 1000.0, sc.name if sc else "-"])
	_log -= dt
	if _log <= 0.0:
		_log = 2.0
		var parts: Array = []
		for m: Mech in sc.mechs:
			if is_instance_valid(m):
				if m == sc.get("player") or m.team == 0 or mode != "explore":
					parts.append("%d:%s@(%.0f,%.0f,y%.0f) hp%.0f %s" % [m.net_id, m.title.left(10), m.global_position.x, m.global_position.z, m.global_position.y, m.hp.body, ["UP", "DOWN", "DEAD", "TAKEN"][m.state]])
		if mode == "explore":
			parts.append("machines %d" % sc.mechs.size())
		var me: Mech = sc.get("player")
		print("[%s %4.1f] %s %s" % [role, _t, "  ".join(parts), ("mode%d atk%s guard%d" % [me.melee_mode(), str(me.atk.get("dir", "-")), me.guard]) if me else ""])
