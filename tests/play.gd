extends Node
## End-to-end test through the real input actions. ASTRA_TEST=1 godot --headless --fixed-fps 60 tests/play.tscn
var tree: SceneTree
var bad := 0
func ok(c: bool, what: String) -> void:
	print(("  ok    " if c else "  FAIL  ") + what)
	if not c: bad += 1
func ticks(n: int) -> void:
	for i in n: await tree.physics_frame
func hold(a: String, n: int) -> void:
	Input.action_press(a); await ticks(n); Input.action_release(a); await ticks(2)
func tap(a: String) -> void:
	await hold(a, 1)
func sc() -> Node: return tree.current_scene
func scene(n: String) -> void:
	for i in 1200:
		await tree.physics_frame
		if sc() and sc().name == n: await ticks(3); return
	ok(false, "reached scene " + n + " (at " + str(sc()) + ")")
func calm_foes() -> void:
	for m in sc().mechs:
		if m != sc().player and m.pilot: m.pilot.idle = true
func any_key() -> void:
	var e := InputEventKey.new(); e.keycode = KEY_SPACE; e.physical_keycode = KEY_SPACE; e.pressed = true
	Input.parse_input_event(e); await tree.process_frame
	e = e.duplicate(); e.pressed = false; Input.parse_input_event(e); await tree.process_frame
## Bring a captain's core to the line and break its balance, as a player would.
func disable(m: Mech) -> void:
	m.take_hit("body", (m.hp.body - m.hp_max.body * 0.3) / (1.0 - m.st.plating), 0, Vector3.FORWARD, sc().player)
	m.stagger(9999)
	await ticks(3)

func _ready() -> void:
	tree = get_tree()
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree.current_scene = null
	reparent.call_deferred(tree.root)
	await tree.process_frame
	Game.options.seen_controls_3 = true

	print("new Reclaimer screen")
	Game._blank(); Game.go("menu"); await scene("Menu")
	ok(Game.pilot.is_empty(), "no Reclaimer yet: the menu offers a new one")
	Game.go("create"); await scene("Create")
	for i in 14: await any_key()
	await ticks(5)
	var cr := sc(); ok(cr.go != null, "prologue read, creation form up")
	cr.call_in.text = "Kestrel"; cr._pick("military"); cr._begin(); await ticks(3)
	for i in 4: await any_key()
	await scene("Manual")
	ok(Game.locked and Game.pilot.origin == "military", "military recruit: Astra locked")
	for i in 12:
		if sc() and sc().name == "Manual": sc()._turn(1)
		await tree.process_frame
	await scene("Explore")
	ok(Game.pilot.get("briefed", false), "manual read, reported for duty")

	print("moving")
	var w := sc(); var p: Mech = w.player
	calm_foes(); await ticks(60)
	ok(p.on_ground and absf(p.global_position.y) < 3.0, "stands on the Oasis pad")
	var spd := func() -> float: return Vector2(p.velocity.x, p.velocity.z).length()
	Input.action_press("move_forward"); await ticks(90)
	ok(p.gliding and spd.call() > p.st.speed * 1.2, "glide %.0f m/s" % spd.call())
	Input.action_release("move_forward"); await ticks(60); ok(spd.call() < 0.5, "stops")
	var e0 := p.energy; await tap("dash"); ok(p.energy < e0 and p.boosts == 1, "quick boost")
	await ticks(150); await hold("jump", 40); ok(not p.on_ground, "jump"); await ticks(200)
	var mag0: int = p.rack[0].mag; await hold("fire_left", 30); ok(p.rack[0].mag < mag0, "rifle fires")

	print("platoons")
	var den: Dictionary
	for s in w.gen.sites_near(Vector2.ZERO, 900):
		if s.type == "den" and (den.is_empty() or s.pos.length() < den.pos.length()): den = s
	w.land.warm(Vector3(den.pos.x, 0, den.pos.y))
	p.global_position = Vector3(den.pos.x + 30, den.y + 3, den.pos.y); await ticks(10)
	var plat: Array = w.mechs.filter(func(m: Mech) -> bool: return m != p and m.global_position.distance_to(p.global_position) < 80)
	for m in plat: m.pilot.idle = false
	await ticks(80)
	var caps := plat.filter(func(m: Mech) -> bool: return m.captain)
	ok(plat.size() >= 3 and plat.size() <= 5 and caps.size() == 1, "platoon of %d with %d captain" % [plat.size(), caps.size()])
	ok(plat.all(func(m: Mech) -> bool: return m.wild and m.rack.is_empty() and m.guns.arm_l.d.name == "Fist"), "Dolls are unarmed: fists only")
	await ticks(60)
	print("        awake: ", plat.map(func(m: Mech) -> String: return "%s %s %d" % [m.title, m.pilot.awake, m.global_position.distance_to(p.global_position)]), " den r ", den.pos.length())
	ok(plat.all(func(m: Mech) -> bool: return m.pilot.awake), "the whole platoon wakes together")
	calm_foes()
	var cap: Mech = caps[0]
	var grunt: Mech = plat.filter(func(m: Mech) -> bool: return not m.captain)[0]
	var h0: int = w.haul.size(); var s0: int = w.scrap
	grunt.take_hit("body", 1e6, 0, Vector3.FORWARD, p); await ticks(3)
	ok(w.haul.size() > h0 and w.scrap > s0 and not w.haul.any(func(x: Dictionary) -> bool: return x.id.ends_with("_body")), "a Doll gives limbs and scrap, never its body")
	await disable(cap)
	ok(cap.can_be_taken() and cap.state == Mech.DOWN, "captain disabled")
	await ticks(400); ok(cap.state == Mech.DOWN, "and it stays down")
	ok(not w.enemies(p).has(cap), "a disabled captain is not a target any more")
	p.global_position = cap.global_position + Vector3(8, 1, 0); await ticks(5)
	ok(w.use_mode == "tow", "tow offered next to it")
	await tap("use"); ok(p.towing == cap and cap.towed_by == p, "cable hooked")
	var free_v: float = p.st.speed; ok(p.tow_drag() < 1.0, "towing slows you to %d%%" % roundi(p.tow_drag() * 100))
	for m in plat: if m != cap and m.alive(): m.take_hit("body", 1e6, 0, Vector3.FORWARD, p)
	w.land.warm(Vector3(0, 0, 105)); p.global_position = Vector3(0, w.land.height(0, 105) + 2, 105)
	cap.global_position = Vector3(0, w.land.height(0, 121) + 1, 121)     # it trails on the cable, as in play
	calm_foes(); w.camera.yaw = 0.0
	Input.action_press("move_forward")
	var bays0: int = Game.bays.size()
	for i in 900:
		await tree.physics_frame
		if Game.bays.size() > bays0: break
	Input.action_release("move_forward")
	print("        player ", p.global_position.round(), " tow ", cap.global_position.round() if is_instance_valid(cap) else "gone", " towing ", p.towing != null)
	ok(Game.bays.size() == bays0 + 1 and not Game.locked, "towed home through the gates: a new Astra, and the military lock is lifted")
	var newbay: Dictionary = Game.bays[-1]
	ok(Parts.DB[Game.find_part(newbay.head).id].get("slit", false) and Game.find_part(newbay.reactor).id == "doll_core", "the new Astra keeps its slit eyes and Doll core")
	ok(free_v > 0.0, "")

	print("chopper")
	var den2: Dictionary
	for s in w.gen.sites_near(Vector2.ZERO, 1200):
		if s.type == "den" and not Game.world.done.has(WorldGen.key(s.cell)) and s.pos.distance_to(den.pos) > 300 and (den2.is_empty() or s.pos.length() < den2.pos.length()): den2 = s
	w.land.warm(Vector3(den2.pos.x, 0, den2.pos.y))
	p.global_position = Vector3(den2.pos.x + 30, den2.y + 3, den2.pos.y); await ticks(90)
	var plat2: Array = w.mechs.filter(func(m: Mech) -> bool: return m != p and m.alive() and m.global_position.distance_to(p.global_position) < 80)
	var cap2: Mech = plat2.filter(func(m: Mech) -> bool: return m.captain)[0]
	calm_foes(); await disable(cap2)
	Game.scrap = 100; await tap("call_chopper"); ok(w.chopper == null, "no chopper without the scrap")
	Game.scrap = 400; await tap("call_chopper"); ok(w.chopper != null and Game.scrap == 150, "chopper called for 250 scrap")
	await ticks(240); print("        chopper ", w.chopper._state, " danger ", w.chopper._danger(), " same ", w.chopper.target == cap2, " list ", w.enemies(p).map(func(m: Mech) -> String: return "%d/%d" % [m.state, roundi(m.global_position.distance_to(w.chopper.target.global_position))]), " waiting ", w.chopper._waiting, " near ", w.enemies(p).filter(func(m: Mech) -> bool: return m.global_position.distance_to(cap2.global_position) < 70).size()); ok(w.chopper.get("_state") in ["inbound", "hold"] and w.chopper._waiting, "it holds off while Dolls are near")
	for m in plat2: if m != cap2 and m.alive(): m.take_hit("body", 1e6, 0, Vector3.FORWARD, p)
	bays0 = Game.bays.size()
	for i in 2400:
		await tree.physics_frame
		if Game.bays.size() > bays0: break
	ok(Game.bays.size() == bays0 + 1, "chopper lifts the captain out: another Astra")

	print("workshop")
	w.land.warm(Vector3.ZERO); p.global_position = Vector3(0, 2, 5); await ticks(30)
	ok(w.use_mode == "base", "Oasis offers entry"); await tap("use")
	await scene("Hangar"); var hg := sc()
	ok(Game.parts.any(func(x: Dictionary) -> bool: return x.id.ends_with("_arm")), "stripped limbs are in the garage")
	Game.scrap = 900; hg.slot = "arm_r"; hg.refresh(); await ticks(2)
	hg._fit("breaker", "buy"); await ticks(2)
	ok(Game.scrap == 580 and Game.build().arm_r.id == "breaker", "bought a Breaker for 320 scrap and fitted it")
	hg._fit("farsight", "buy"); ok(Game.scrap == 580, "cannot buy what you cannot afford")
	hg.slot = "body"; hg.refresh(); ok(not Parts.DB.medium_body.has("price"), "bodies are never for sale")

	print("doll raid")
	Game.options.map = "crater"; Game.start_raid("raid", 1); await scene("Raid"); w = sc()
	bays0 = Game.bays.size()
	for n in 3:
		for i in 900:
			await tree.physics_frame
			if not w.enemies(w.player).is_empty(): break
		calm_foes(); await ticks(30)
		for m in w.enemies(w.player):
			if m.captain: await disable(m)
			else: m.take_hit("body", 1e6, 0, Vector3.FORWARD, w.player)
		await ticks(5)
	await scene("Hangar")
	ok(Game.bays.size() == bays0 + 3 and Game.raids_open == 2, "raid cleared: three captains recovered by the convoy")

	print("duel and 3 v 3 in the city")
	Game.options.map = "city"; Game.start_raid("duel"); await scene("Arena"); w = sc(); await ticks(260)
	for m in w.enemies(w.player): m.take_hit("body", 1e6, 0, Vector3.FORWARD, w.player)
	await scene("Hangar"); ok(Game.ladder == 1, "ladder moves up")
	Game.start_raid("skirmish"); await scene("Arena"); w = sc(); await ticks(1500)
	ok(true, "25 s of 3 v 3 ran, alive: %d" % w.mechs.filter(func(m: Mech) -> bool: return m.alive()).size())
	for m in w.mechs: if m.team == 0: m.take_hit("body", 1e6, 0, Vector3.FORWARD, null)
	await scene("Hangar")

	print("wealthy: design, reveal, training")
	Game.new_game("wealthy", "Ada", "Gilt", Color.GOLD); Game.go("hangar"); await scene("Hangar"); hg = sc()
	ok(Game.designing, "designer open")
	for f: Array in [["body", "light_body"], ["legs", "light_legs"], ["head", "light_slit"], ["booster", "kickstar"], ["held_2", "farsight"]]:
		hg.slot = f[0]; hg._fit(f[1])
	ok(Game.build().body.id == "light_body" and Game.build().head.id == "light_slit", "anything money can buy, for free")
	var n_parts: int = Game.parts.size()
	Game.finish_design(); ok(Game.parts.size() < n_parts and Game.scrap == 0 and not Game.designing, "only what is fitted is kept, from zero scrap")
	Game.go("reveal"); await scene("Reveal"); await ticks(60 * 12); await any_key()
	await scene("Training"); w = sc(); p = w.player
	ok(w.instruction() != "", "training gives instructions")
	var steps := 0
	for i in 8:
		var st: int = w.step
		match st:
			0, 1: var at: Vector2 = w.steps[st].at; p.global_position = Vector3(at.x, 1, at.y)
			2: p.boosts += 3
			3: p.global_position = TrainingYard.PLATFORM + Vector3(0, 9, 0)
			4: for m in w.husks: m.take_hit("body", 1e6, 0, Vector3.FORWARD, p)
			5: Input.action_press("vent"); await ticks(70); Input.action_release("vent")
			6: await disable(w.target)
			7:
				p.global_position = w.target.global_position + Vector3(6, 1, 0); await ticks(5); await tap("use")
				p.global_position = Vector3(TrainingYard.RING.x, 1, TrainingYard.RING.y); await ticks(90)
		await ticks(40)
		if w.step > st: steps += 1
		else: print("        stuck on step ", st, " ", w.instruction().left(40))
	ok(steps == 8, "all %d training steps can be completed" % steps)
	await scene("Hangar"); ok(Game.bays.size() == 1 and Game.pilot.started, "training done; its captain is not a free Astra")

	print("scavenger")
	Game.new_game("scavenger", "Rook", "Rook", Color.GRAY); Game.go("explore"); await scene("Explore"); w = sc(); p = w.player
	var far: float = Vector2(p.global_position.x, p.global_position.z).length()
	ok(far > 380 and w.hard, "starts far out (%d m) with no guidance screen" % far)
	ok(Game.build().values().filter(func(x: Dictionary) -> bool: return x.q < 0.7).size() >= 6, "the Astra is worn out")
	calm_foes(); await ticks(60 * 16); ok(w._hints.size() <= 2, "hints come one at a time, and only the basics")
	calm_foes(); w.land.warm(Vector3.ZERO); p.global_position = Vector3(0, 2, 40); await ticks(30)
	ok(Game.pilot.started and not w.hard, "made it home")

	print("save")
	Game.save_enabled = true; Game.save_game(); var n0: int = Game.parts.size(); Game.parts = []
	ok(Game.load_game() and Game.parts.size() == n0 and Game.pilot.callsign == "Rook", "save and load")
	var f := FileAccess.open(Game.SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"v": 3, "uid": 2, "parts": [{"uid": 1, "id": "drudge_body", "q": 1}], "bays": [], "ladder": 2}))
	f.close()
	ok(not Game.load_game() and Game.reset_note, "a save from before the Dolls is set aside")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE)); Game.save_enabled = false
	print("orphans ", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	print("RESULT: %d failures" % bad)
	tree.quit()
