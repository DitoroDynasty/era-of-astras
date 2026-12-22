extends Battle
## How often do enemies hit someone who moves, and can a good aimer beat them?
## godot --headless --fixed-fps 60 tests/hitrate.tscn -- [fights]
func _ready() -> void:
	bounds = 128.0
	add_child(RaidMap.make(9))
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() else 6
	await get_tree().physics_frame
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for x in a:
		if x.begins_with("diff="): Game.options.difficulty = int(x.substr(5))
	for danger in [0, 2, 5]:
		for sp in ["light", "medium", "heavy"]:
			await _run("danger %d %s" % [danger, sp], func() -> Dictionary: return Spawner.doll(sp, danger, rng), true, n)
		await _platoon(danger, rng, n)
	for r in Parts.RIVALS:
		await _run("rank %d %s" % [r.rank, r.pilot], func() -> Dictionary: return {"build": Parts.instance(r.loadout), "brain": "duelist", "skill": r.skill, "tough": 1.0}, false, n)
	get_tree().quit()
## A whole platoon at once, which is how Dolls are actually met.
func _platoon(danger: int, rng: RandomNumberGenerator, n: int) -> void:
	var win := 0; var t := 0.0; var left := 0.0
	for i in n:
		var p := add_mech(Parts.instance(Parts.MILITARY), Vector3(0, 1, 70), 0.0, {"team": 0, "pilot": HumanPilot.new()})
		var foes: Array = []
		for info: Dictionary in Spawner.platoon(danger, rng, ["medium", "light", "heavy"]):
			foes.append(add_mech(info.build, Vector3(randf_range(-15, 15), 1, randf_range(-10, 10)), PI, {"team": 1, "wild": true, "captain": info.captain, "tough": info.tough, "pilot": AIPilot.make("doll", info.skill)}))
		var k := 0
		while p.alive() and foes.any(func(m: Mech) -> bool: return m.alive() and m.state == Mech.UP) and k < 60 * 180:
			await get_tree().physics_frame
			k += 1
		if p.alive() and k < 60 * 180: win += 1
		t += k / 60.0; left += p.ratio()
		mechs.clear(); shots.clear(); p.queue_free()
		for f in foes: f.queue_free()
		await get_tree().physics_frame
	print("%-20s player wins %d/%d in %3.0fs, core left %3.0f%%" % ["danger %d platoon" % danger, win, n, t / n, left / n * 100])


func _run(label: String, make: Callable, wild: bool, n: int) -> void:
	var win := 0; var t := 0.0; var ef := 0; var eh := 0; var pf := 0; var ph := 0; var left := 0.0
	for i in n:
		var info: Dictionary = make.call()
		var p := add_mech(Parts.instance(Parts.MILITARY), Vector3(0, 1, 70), 0.0, {"team": 0, "pilot": HumanPilot.new()})
		var e := add_mech(info.build, Vector3(0, 1, 0), PI, {"team": 1, "wild": wild, "tough": info.tough, "pilot": AIPilot.make(info.brain, info.skill)})
		var k := 0
		while p.alive() and e.alive() and k < 7200:
			await get_tree().physics_frame
			k += 1
			if e.can_be_taken(): break
		if p.alive() and k < 7200: win += 1
		t += k / 60.0; ef += e.fired; eh += e.landed; pf += p.fired; ph += p.landed; left += p.ratio()
		mechs.clear(); shots.clear(); p.queue_free(); e.queue_free()
		await get_tree().physics_frame
	print("%-20s player wins %d/%d in %3.0fs, core left %3.0f%%   enemy hits %2.0f%% of %4.0f shots   player hits %2.0f%%" % [label, win, n, t / n, left / n * 100, 100.0 * eh / maxf(1, ef), float(ef) / n, 100.0 * ph / maxf(1, pf)])
