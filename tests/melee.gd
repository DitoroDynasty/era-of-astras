extends Battle
## Melee rules, then AI sword duels and Dolls against a test pilot.
## ASTRA_TEST=1 godot --headless --fixed-fps 60 tests/melee.tscn
const SWORD := {"body": "medium_body", "head": "medium_head", "legs": "medium_legs", "arm_l": "medium_arm", "arm_r": "medium_arm", "held_1": "carver", "reactor": "candle", "booster": "puffer"}
const MIXED := {"body": "medium_body", "head": "medium_head", "legs": "medium_legs", "arm_l": "rattler", "arm_r": "medium_arm", "held_1": "carver", "reactor": "candle", "booster": "puffer"}
var fails := 0

func ok(c: bool, s: String) -> void:
	print(("PASS " if c else "FAIL ") + s)
	if not c: fails += 1

func _ready() -> void:
	bounds = 128.0
	add_child(RaidMap.make(9))
	await get_tree().physics_frame
	await _rules()
	await _duels()
	await _dolls()
	print("RESULT: %d failures" % fails)
	get_tree().quit()

func _pair(a_load: Dictionary, b_load: Dictionary) -> Array:
	var a := add_mech(Parts.instance(a_load), Vector3(0, 1, 8), 0.0, {"team": 0, "title": "A"})
	var b := add_mech(Parts.instance(b_load), Vector3(0, 1, 0), PI, {"team": 1, "title": "B"})
	for i in 30: await get_tree().physics_frame
	a.cmd.aim = b.center(); b.cmd.aim = a.center()
	for i in 60: await get_tree().physics_frame
	return [a, b]

func _clear() -> void:
	for m in mechs: m.queue_free()
	mechs.clear(); shots.clear()
	await get_tree().physics_frame

## A attacks from `dir`; returns B's core damage taken and B's event.
func _exchange(a: Mech, b: Mech, dir: int, heavy: bool, b_guard: int, parry_at := -1.0) -> Array:
	var ev := [""]
	b.melee_event.connect(func(k: String, _o: Mech) -> void: ev[0] = k)
	b.guard = b_guard
	var hp0: float = b.hp.body
	a.cmd.guard = dir; a.cmd.light = not heavy; a.cmd.heavy = heavy
	await get_tree().physics_frame
	a.cmd.guard = -2; a.cmd.light = false; a.cmd.heavy = false
	var k := 0
	while not a.atk.is_empty() and k < 120:
		if parry_at >= 0.0 and a.atk.wind - a.atk.t <= parry_at:
			b.cmd.heavy = true
			parry_at = -1.0
		else:
			b.cmd.heavy = false
		await get_tree().physics_frame
		k += 1
	b.cmd.heavy = false
	for i in 50: await get_tree().physics_frame
	a.energy = a.st.energy; b.energy = b.st.energy; a.balance = a.st.balance; b.balance = b.st.balance
	a.reeling = false; b.reeling = false
	return [hp0 - b.hp.body, ev[0]]

func _rules() -> void:
	var p: Array = await _pair(SWORD, SWORD)
	var a: Mech = p[0]; var b: Mech = p[1]
	ok(a.melee_mode() == Mech.FULL, "sword in both hands is full melee")
	a.cmd.duel = b
	a.cmd.aim = a.center() + Vector3(30, 0, 0)
	for i in 40: await get_tree().physics_frame
	var face := rad_to_deg(Vector3(a.aim_dir().x, 0, a.aim_dir().z).angle_to(Vector3(b.global_position.x - a.global_position.x, 0, b.global_position.z - a.global_position.z)))
	ok(a.duel == b and face < 10.0, "locked on, the torso stays on the target (%.0f deg off) whatever the aim says" % face)
	b.global_position.z -= 60.0
	await get_tree().physics_frame
	ok(a.duel == null, "the lock lets go past %d m" % Mech.LOCK_RANGE)
	b.global_position.z += 60.0
	a.cmd.duel = null; a.cmd.aim = b.center()
	for i in 40: await get_tree().physics_frame
	var r: Array = await _exchange(a, b, Mech.RIGHT, false, Mech.LEFT)
	ok(r[0] < 1.0 and r[1] == "block", "attack from the right is blocked by a left guard (%.0f dmg, %s)" % [r[0], r[1]])
	r = await _exchange(a, b, Mech.RIGHT, false, Mech.TOP)
	ok(r[0] > 50.0, "wrong guard: a light lands for %.0f" % r[0])
	var light: float = r[0]
	r = await _exchange(a, b, Mech.TOP, true, Mech.LEFT)
	ok(r[0] > light * 1.8, "a heavy lands harder: %.0f" % r[0])
	r = await _exchange(a, b, Mech.LEFT, true, Mech.RIGHT, 0.15)
	ok(r[1] == "parry" and r[0] < 1.0 and a.opened > 0.0 or r[1] == "parry", "heavy into the attack's side at the end of its wind-up parries (%s)" % r[1])
	r = await _exchange(a, b, Mech.LEFT, true, Mech.RIGHT, 0.6)
	ok(r[1] != "parry", "too early is not a parry (%s, %.0f dmg)" % [r[1], r[0]])
	await _clear()
	p = await _pair(SWORD, MIXED)
	a = p[0]; b = p[1]
	b.switch_weapon(0)
	for i in 60: await get_tree().physics_frame
	ok(b.melee_mode() == Mech.SOFT, "a sword beside a gun arm is soft melee (mode %d)" % b.melee_mode())
	var bal0: float = b.balance
	r = await _exchange(a, b, Mech.LEFT, false, Mech.TOP)
	ok(r[1] == "soft" and r[0] > 0.0 and r[0] < light * 0.6, "a soft block on the blade's side blunts it to %.0f (light %.0f)" % [r[0], light])
	r = await _exchange(a, b, Mech.RIGHT, false, Mech.TOP)
	ok(r[1] == "" and r[0] > light * 0.9, "the other side is open: %.0f" % r[0])
	# soft attack: one press, one cut
	a.guard = Mech.TOP
	var hp0: float = a.hp.body
	b.cmd.fire.arm_r = true
	for i in 3: await get_tree().physics_frame
	b.cmd.fire.arm_r = false
	for i in 80: await get_tree().physics_frame
	ok(a.hp.body < hp0, "a soft attack lands (%.0f dmg)" % (hp0 - a.hp.body))
	# bullets ignore the guard
	a.guard = Mech.TOP
	hp0 = a.hp.body
	b.global_position.z -= 30.0
	var f0 := b.fired
	for i in 60:
		b.cmd.aim = a.center(); b.cmd.fire.arm_l = true
		await get_tree().physics_frame
	b.cmd.fire.arm_l = false
	for i in 30: await get_tree().physics_frame
	ok(a.hp.body < hp0, "a guard does nothing against gunfire (%.0f dmg, %d shots)" % [hp0 - a.hp.body, b.fired - f0])
	await _clear()

func _duels() -> void:
	for pair in [[0.3, 0.3], [0.9, 0.3], [0.9, 0.9]]:
		var st := {"block": 0, "parry": 0, "hit": 0, "atk": 0}
		var wins := 0
		var t := 0.0
		for i in 4:
			var a := add_mech(Parts.instance(SWORD), Vector3(0, 1, 30), 0.0, {"team": 0, "pilot": AIPilot.make("duelist", pair[0])})
			var b := add_mech(Parts.instance(SWORD), Vector3(0, 1, 0), PI, {"team": 1, "pilot": AIPilot.make("duelist", pair[1])})
			for m in [a, b]:
				m.melee_event.connect(func(k: String, _o: Mech) -> void: if st.has(k): st[k] += 1)
				m.landed_hit.connect(func(_t: Mech, _c: String, _d: float) -> void: st.hit += 1)
			var k := 0
			while a.alive() and b.alive() and k < 60 * 120:
				await get_tree().physics_frame
				k += 1
			st.atk += a.fired + b.fired
			if a.alive() and not b.alive(): wins += 1
			t += k / 60.0
			await _clear()
		print("duel skill %.1f vs %.1f: first wins %d/4, %3.0fs, %d attacks, %d hits, %d blocks, %d parries" % [pair[0], pair[1], wins, t / 4, st.atk, st.hit, st.block, st.parry])

func _dolls() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	for sp in ["light", "medium", "heavy"]:
		var hits := 0; var dmg := 0.0; var t := 0.0
		for i in 3:
			var info := Spawner.doll(sp, 2, rng)
			var p := add_mech(Parts.instance(Parts.MILITARY), Vector3(0, 1, 40), 0.0, {"team": 0, "pilot": HumanPilot.new()})
			var e := add_mech(info.build, Vector3(0, 1, 0), PI, {"team": 1, "wild": true, "tough": info.tough, "pilot": AIPilot.make("doll", info.skill)})
			var k := 0
			while p.alive() and e.alive() and k < 60 * 60 and not e.can_be_taken():
				await get_tree().physics_frame
				k += 1
			hits += e.landed; dmg += 1.0 - p.ratio(); t += k / 60.0
			await _clear()
		print("%s Doll vs test pilot: %d punches landed in 3 fights, player lost %.0f%% core on average, %.0fs" % [sp, hits, dmg / 3 * 100, t / 3])
