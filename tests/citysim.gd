extends Node
## Do AI pilots find each other in the streets? godot --headless --fixed-fps 60 tests/citysim.tscn
func _ready() -> void:
	var tree := get_tree(); process_mode = Node.PROCESS_MODE_ALWAYS; tree.current_scene = null
	reparent.call_deferred(tree.root); await tree.process_frame
	Game.options.seen_controls_3 = true; Game.options.map = "city"
	for i in 6:
		Game.ladder = i % 5; Game.bay = i % 2
		Game.raid = {"tier": 1, "seed": 100 + i * 7, "map": "city"}; Game.go("duel")
		await tree.process_frame; await tree.process_frame
		var s := tree.current_scene; s.player.pilot = AIPilot.make("duelist", 0.6)
		var foe: Mech = s.enemies(s.player)[0]
		var met := -1.0; var k := 0; var stuck := 0; var last := foe.global_position
		while k < 60 * 100 and foe.alive() and s.player.alive():
			await tree.physics_frame; k += 1
			if met < 0 and s.clear_line(foe.eye(), s.player.center()) and foe.global_position.distance_to(s.player.global_position) < 120: met = k / 60.0
			if k % 300 == 0:
				if foe.global_position.distance_to(last) < 3.0: stuck += 1
				last = foe.global_position
		print("seed %d: %s  met at %.0fs, over at %.0fs, stood still %d times, %d buildings down, %d props crushed, bodies under map %d" % [Game.raid.seed, foe.title, met, k / 60.0, stuck, s.terrain._blds.filter(func(b: Dictionary) -> bool: return b.hp <= 0.0).size(), s.terrain._gone.size(), s.mechs.filter(func(m: Mech) -> bool: return m.global_position.y < -3).size()])
	tree.quit()
