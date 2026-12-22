extends Mission
## Raids against pilots: ranked duels and 3 v 3. The map is random every time.
## Pilots are AI for now. An online opponent would be a Pilot that fills cmd from the network.

var rival := {}
var countdown := 3.6
var _last_beep := 9


func _ready() -> void:
	bounds = 128.0 if Game.raid.get("map", "city") != "city" else 220.0
	var duel := Game.mode != "skirmish"
	_enter_mission(make_map(int(Game.raid.seed)), Vector2(0, 100), 0.0)
	if duel:
		rival = Parts.RIVALS[mini(Game.ladder, Parts.RIVALS.size() - 1)]
		var m := _fighter(Parts.instance(rival.loadout), Vector2(0, -100), PI, 1, rival.mech, rival.paint, rival.skill)
		pp.locked = m
		hud.banner("RANK %d  %s" % [rival.rank, rival.pilot.to_upper()], "\"%s\"" % rival.line, Hud.INK, 3.4)
	else:
		var names := Spawner.CALLSIGNS.duplicate()
		names.shuffle()
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		for i in 5:
			var team := 0 if i < 2 else 1
			var x: float = ([-26.0, 26.0, -26.0, 0.0, 26.0][i]) * (1.0 if bounds < 200 else 3.1)
			_fighter(Spawner.random_build(rng), Vector2(x, 100.0 if team == 0 else -100.0), 0.0 if team == 0 else PI, team, names[i], (["#f1ede2", "#3f8fd0"] if team == 0 else Spawner.PAINTS[rng.randi() % Spawner.PAINTS.size()]), randf_range(0.35, 0.65))
		hud.banner("PILOT RAID  3 V 3", "Two Reclaimers answer your call", Hud.INK, 3.4)
	for m in mechs:
		m.set_physics_process(false)


func _fighter(b: Dictionary, at: Vector2, yaw: float, team: int, title_: String, paint: Array, skill: float) -> Mech:
	var ai := AIPilot.make("duelist", skill)
	at = place(at)
	return add_mech(b, Vector3(at.x, terrain.height(at.x, at.y) + 0.5, at.y), yaw, {"team": team, "title": title_, "paint": paint, "pilot": ai})


func _physics_process(dt: float) -> void:
	super(dt)
	if countdown > 0.0:
		countdown -= dt
		var n := ceili(countdown)
		if n < _last_beep and n <= 3 and n > 0:
			Sfx.ui("lock", -4.0)
		_last_beep = n
		if countdown <= 0.0:
			Sfx.ui("roar", -6.0, 1.6)
			for m in mechs:
				m.set_physics_process(true)
		else:
			for m in mechs:
				m.velocity = Vector3.ZERO
				m._animate(dt)
		return
	if over:
		return
	var mine := 0
	var theirs := 0
	for m in mechs:
		if m.alive():
			if m.team == 0: mine += 1
			else: theirs += 1
	if theirs == 0:
		_won()
	elif mine == 0 or (rival and not player.alive()):
		Game.record.losses += 1
		end_mission({"good": false, "title": "DEFEAT", "sub": "%s stands" % (rival.mech if rival else "The other side")})


func _won() -> void:
	Game.record.wins += 1
	var gained: Array = []
	var sub := ""
	if rival:
		var first: bool = Game.ladder < Parts.RIVALS.size()
		if first:
			Game.ladder += 1
			gained.append({"id": rival.prize, "q": 1.0})
			sub = "You take the %s" % Parts.DB[rival.prize].name
		else:
			sub = "Still champion"
	else:
		var foes := mechs.filter(func(m: Mech) -> bool: return m.team == 1)
		var f: Mech = foes[randi() % foes.size()]
		var slots := ["head", "legs", "arm_l", "arm_r", "reactor", "booster"].filter(func(s: String) -> bool: return not f.hp.has(s) or not f.broken(s))
		var s: String = slots[randi() % slots.size()]
		gained.append({"id": f.build[s].id, "q": 0.85})
		sub = "Salvaged a %s" % Parts.DB[f.build[s].id].name
	for g in gained:
		Game.add_part(g.id, g.q)
	var pay: int = (150 + 100 * (5 - rival.rank)) if rival else 250
	Game.scrap += pay
	sub += "   +%d scrap" % pay
	end_mission({"good": true, "title": "VICTORY", "sub": sub, "gained": gained})


func objective() -> Array:
	if rival:
		return ["RANKED DUEL", "Rank %d: %s" % [rival.rank, rival.pilot], "Piloting \"%s\"" % rival.mech]
	var a := 0
	var b := 0
	for m in mechs:
		if m.alive():
			if m.team == 0: a += 1
			else: b += 1
	return ["PILOT RAID", "Allies %d   Enemies %d" % [a, b], ""]


func marks() -> Array:
	return []
