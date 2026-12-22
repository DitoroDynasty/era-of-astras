extends Mission
## Practice range in the city: standing and moving targets that never fire. Nothing is at stake.

const TARGETS := [["medium", Vector2(0, 30), false], ["heavy", Vector2(80, 10), false], ["light", Vector2(0, -60), true], ["medium", Vector2(-80, -30), true], ["heavy", Vector2(0, -150), false]]

var downed := 0


func _ready() -> void:
	Game.raid.map = "city"
	bounds = 290.0
	_enter_mission(make_map(int(Game.raid.seed)), Vector2(0, 100), 0.0)
	for i in TARGETS.size():
		_target(i)
	hud.banner("PRACTICE RANGE", "Doll husks on strings. Two of them move, none of them hit back", Hud.INK, 3.5)


func _target(i: int) -> void:
	var t: Array = TARGETS[i]
	var d: Dictionary = Parts.SPECIES[t[0]]
	var at := place(t[1])
	var ai := AIPilot.make("skirmisher", 0.3)
	ai.idle = not t[2]
	ai.drill = t[2]
	var m := add_mech(Parts.instance(d.loadout), Vector3(at.x, terrain.height(at.x, at.y) + 0.5, at.y), PI, {"team": 1, "title": d.name, "wild": true, "paint": MechModel.DOLL_PAINT, "pilot": ai})
	m.finished.connect(func(_m: Mech, _by: Mech, _taken: bool) -> void:
		downed += 1
		player.patch_up(1.0)
		hud.toast("Target down", Hud.GOOD)
		await get_tree().create_timer(3.0).timeout
		if is_inside_tree() and not over:
			mechs.erase(m)
			m.queue_free()
			_target(i))


func objective() -> Array:
	return ["PRACTICE RANGE", "Targets down: %d" % downed, "Accuracy %d%%     Esc to leave" % roundi(100.0 * player.landed / maxf(1.0, player.fired))]


func marks() -> Array:
	return []
