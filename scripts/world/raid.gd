extends Salvage
## Doll raid: a random map and three waves of platoons. Everything you salvage is yours only if
## you clear it; any captain you disabled is hauled home by the convoy.

var tier := 1
var wave := 0
var waves: Array = []         # arrays of spawn info
var pause := 3.2
var gen_rng := RandomNumberGenerator.new()


func _ready() -> void:
	bounds = 130.0 if Game.raid.get("map", "city") != "city" else 250.0
	tier = Game.raid.tier
	gen_rng.seed = int(Game.raid.seed)
	var map := make_map(int(Game.raid.seed))
	_enter_mission(map, Vector2(0, 100), 0.0)
	var pool: Array = map.wild_pool
	var d := tier - 1
	for w in 3:
		var platoons: Array = []
		for i in (1 if w < 2 else 1 + tier / 3):
			platoons.append(Spawner.platoon(d + (1 if w == 2 else 0), gen_rng, pool if tier > 1 else ["medium", "light"]))
		waves.append(platoons)
	hud.banner("DOLL RAID  TIER %d" % tier, map.title, Hud.INK, 3.0)


func _physics_process(dt: float) -> void:
	super(dt)
	if over:
		return
	if not enemies(player).is_empty():
		return
	pause -= dt
	if pause > 0.0:
		return
	if wave >= waves.size():
		_won()
		return
	pause = 4.0
	if wave > 0:
		player.patch_up(0.35)
		hud.toast("Supply drop: patched and rearmed", Hud.GOOD)
	var w: Array = waves[wave]
	wave += 1
	hud.banner("LAST WAVE" if wave == waves.size() else "WAVE %d" % wave, "%d %s inbound" % [w.size(), "platoon" if w.size() == 1 else "platoons"], Hud.HOT, 2.2)
	Sfx.ui("roar", -4.0)
	var from := -1.0 if player.global_position.z > 0.0 else 1.0
	for i in w.size():
		spawn_platoon(w[i], place(Vector2((i - (w.size() - 1) * 0.5) * (40.0 if bounds < 200 else 90.0), 100.0 * from)), false)


func _won() -> void:
	Game.record.wins += 1
	for m in mechs.duplicate():
		if m.can_be_taken():
			capture(m, "recovered by the convoy")
	var prize: Array = [["heat_edge", "cooling_fins", "kickstar"], ["longshot", "furnace", "hauler"], ["swarm_pod", "coldheart", "hammer_mortar"], ["arc_lance", "pile_driver", "coldheart"], ["siege_heart", "arc_lance", "farsight"]][tier - 1]
	haul.append({"id": prize[randi() % prize.size()], "q": 1.0})
	scrap += 200 * tier
	bank()
	Game.raids_open = maxi(Game.raids_open, mini(5, tier + 1))
	end_mission({"good": true, "title": "RAID CLEARED", "sub": "Tier %d, %d scrap%s" % [tier, scrap, ("  %d Astra reclaimed" % reclaimed) if reclaimed else ""] + ("  Tier %d unlocked" % (tier + 1) if tier < 5 and Game.raids_open == tier + 1 else ""), "gained": haul})


func _lost() -> void:
	Game.record.losses += 1
	end_mission({"good": false, "title": "RAID FAILED", "sub": "The haul stays in the crater"})


func objective() -> Array:
	return ["DOLL RAID", "Wave %d of %d" % [maxi(1, wave), waves.size()], haul_text()]


func marks() -> Array:
	return []
