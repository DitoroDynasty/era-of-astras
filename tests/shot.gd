extends Node
## Dev tool. ASTRA_TEST=1 godot tests/shot.tscn -- <menu|hangar|explore|raid|duel|skirmish> <seconds,seconds,...> [bot] [cockpit] [help] [at=x,z] [yaw=deg] [seed=n] [page=raids] [map]
## Plays a scene (optionally with an AI at the player's controls) and saves screenshots.
var a: PackedStringArray
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	a = OS.get_cmdline_user_args()
	Game.options.seen_controls_3 = not ("help" in a)
	seed(3)
	var origin := "military"
	for x in a:
		if x.begins_with("origin="): origin = x.substr(7)
	if not "fresh" in a:
		Game.new_game(origin, "Test Pilot", "Kestrel", Color("#d9572f"))
		Game.scrap = 1800
		if origin == "scavenger" and not "hard" in a: Game.pilot.started = true
		if "unlocked" in a: Game.locked = false
	if "rich" in a:
		Game.locked = false
		for id in Parts.DB: Game.add_part(id, 0.9)
		var fit := {"body": "heavy_body", "head": "heavy_slit", "legs": "heavy_legs", "arm_l": "heat_edge" if "blade" in a else "pile_driver", "arm_r": "longshot", "back": "swarm_pod", "reactor": "siege_heart", "booster": "hauler"}
		for s in fit: Game.equip(s, fit[s])
		for h in Parts.HELD: Game.equip(h, "empty_held")
	Game.world.seed = 77
	Game.raid = {"tier": 3, "seed": 21}
	for x in a:
		if x.begins_with("seed="): Game.world.seed = int(x.substr(5)); Game.raid.seed = int(x.substr(5))
		if x.begins_with("page="): Game.menu_page = x.substr(5)
	var tree := get_tree()
	reparent.call_deferred(tree.root)
	await tree.process_frame
	tree.current_scene = null
	Game.go(a[0])
	await tree.process_frame
	await tree.process_frame
	var sc := tree.current_scene
	if "host" in a:
		Net.host(24781)
	if "bot" in a:
		var ai := AIPilot.make("duelist", 0.8)
		var rig: CamRig = sc.camera
		sc.player.pilot = ai
		tree.physics_frame.connect(func() -> void:
			if is_instance_valid(sc) and sc.player.alive() and is_instance_valid(ai.target) and ai.target:
				var to: Vector3 = ai.target.center() - rig.cam.global_position
				rig.yaw = lerp_angle(rig.yaw, atan2(-to.x, -to.z), 0.08)
				rig.pitch = lerpf(rig.pitch, atan2(to.y, Vector2(to.x, to.z).length()), 0.08))
	for x in a:
		if x.begins_with("at="):
			var q := x.substr(3).split(",")
			if sc.get("land"): sc.land.warm(Vector3(float(q[0]), 0, float(q[1])))
			sc.player.global_position = Vector3(float(q[0]), sc.terrain.height(float(q[0]), float(q[1])) + 2.0, float(q[1]))
			sc.player.model.plant()
		if x.begins_with("pitch="): sc.camera.pitch = deg_to_rad(float(x.substr(6)))
		if x.begins_with("yaw="):
			sc.camera.yaw = deg_to_rad(float(x.substr(4)))
		if x.begins_with("keys="):
			for k in x.substr(5).split(","): Input.action_press(k)
	if "map" in a: sc.map.toggle.call_deferred()
	if "chopper" in a:
		for m in sc.mechs:
			if m != sc.player:
				m.pilot.idle = true
				if m.captain:
					m.take_hit("body", m.hp.body * 0.75, 0, Vector3.FORWARD, sc.player); m.stagger(9999)
					sc.player.global_position = m.global_position + Vector3(14, 2, 10)
		await tree.physics_frame
		for m in sc.mechs:
			if m != sc.player and not m.captain: m.take_hit("body", 1e6, 0, Vector3.FORWARD, sc.player)
		Game.scrap = 999
		sc._call_chopper(sc.player)
	if "sword" in a:
		sc.pp.swap = 1
	if "fence" in a:
		# a two-handed sword duel up close, for looking at guards and swings
		for m in sc.mechs.duplicate():
			if m != sc.player:
				sc.mechs.erase(m)
				m.queue_free()
		sc.player.switch_weapon(1)
		var f: Vector3 = -sc.player.global_basis.z
		var e: Mech = sc.add_mech(Parts.instance({"body": "light_body", "head": "light_head", "legs": "light_legs", "arm_l": "light_arm", "arm_r": "light_arm", "held_1": "carver", "reactor": "coldheart", "booster": "kickstar"}),
			sc.player.global_position + f * 16.0 + Vector3.UP, sc.player.rotation.y + PI, {"team": 1, "title": "Isk", "paint": ["#e6e1f2", "#5a4a9c"], "pilot": AIPilot.make("duelist", 0.7)})
		e.pilot.target = sc.player
		sc.camera.lock = e
	if "cockpit" in a: sc.camera.cockpit = true
	var t0 := 0.0
	var n := 0
	for s in a[1].split(","):
		var ticks := int((float(s) - t0) * 60)
		for i in ticks: await tree.physics_frame
		t0 = float(s)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("/tmp/shot_%s_%d.jpg" % [a[0], n], 0.9)
		n += 1
		print("draw calls %d, triangles %dk" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	tree.quit()
