extends Battle
## Balance runs: godot --headless --fixed-fps 60 tests/sim.tscn -- [fights per matchup]
var results := {}
func _ready() -> void:
	bounds = 128.0
	var t := RaidMap.make(9)
	add_child(t)
	var n := 6
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: n = int(args[0])
	await get_tree().physics_frame
	print("--- starter mech, decent pilot (0.6), against wild machines")
	for sp in Parts.SPECIES:
		await _match("starter vs " + sp, Parts.STARTER, 0.6, "duelist", Parts.SPECIES[sp].loadout, 0.35 if sp != "regent" else 0.8, Parts.SPECIES[sp].brain, true, n)
	print("--- starter mech (0.6) against the ladder")
	for r in Parts.RIVALS:
		await _match("starter vs #%d" % r.rank, Parts.STARTER, 0.6, "duelist", r.loadout, r.skill, "duelist", false, n)
	print("--- each rival against the next one up, equal pilots")
	for i in 4:
		await _match("#%d vs #%d" % [5 - i, 4 - i], Parts.RIVALS[i].loadout, 0.6, "duelist", Parts.RIVALS[i + 1].loadout, 0.6, "duelist", false, n)
	get_tree().quit()

func _match(label: String, la: Dictionary, sa: float, ba: String, lb: Dictionary, sb: float, bb: String, wild: bool, n: int) -> void:
	var win := 0; var lose := 0; var time := 0.0; var falls := [0, 0]; var shuts := [0, 0]; var cap := 0; var hpl := 0.0; var brk := 0
	for i in n:
		var a := add_mech(Parts.instance(la), Vector3(0, 1, 80), 0.0, {"team": 0, "pilot": AIPilot.make(ba, sa)})
		var pb := AIPilot.make(bb, sb)
		var b := add_mech(Parts.instance(lb), Vector3(0, 1, -10), PI, {"team": 1, "pilot": pb, "wild": wild, "tough": 1.4 if "regent" in label else 1.0})
		a.fell.connect(func(_m: Mech) -> void: falls[0] += 1)
		var st := {"cap": false, "sa": false, "sb": false, "brk": 0}
		b.fell.connect(func(_m: Mech) -> void: falls[1] += 1)
		b.part_broken.connect(func(_m: Mech, _c: String) -> void: st.brk += 1)
		var k := 0
		while a.alive() and b.alive() and k < 60 * 150:
			await get_tree().physics_frame
			k += 1
			if b.can_be_taken() and a.global_position.distance_to(b.global_position) < 40: st.cap = true
			if a.over_limit() and not st.sa: shuts[0] += 1
			st.sa = a.over_limit()
			if b.over_limit() and not st.sb: shuts[1] += 1
			st.sb = b.over_limit()
			if not is_finite(a.global_position.x) or a.global_position.y < -30: push_error("mech left the world"); break
		if a.alive() and not b.alive(): win += 1
		elif b.alive() and not a.alive(): lose += 1
		if st.cap: cap += 1
		brk += st.brk
		time += k / 60.0
		hpl += a.ratio()
		mechs.clear(); shots.clear()
		a.queue_free(); b.queue_free()
		await get_tree().physics_frame
	print("%-20s win %d/%d lose %d  avg %3.0fs  falls %d:%d  overheats %d:%d  capture chances %d  parts broken %.1f  hp left %.0f%%" % [label, win, n, lose, time / n, falls[0], falls[1], shuts[0], shuts[1], cap, float(brk) / n, hpl / n * 100])
