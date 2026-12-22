class_name NetPilot
extends Pilot
## The guest's hands on the host's copy of their machine. Sticks and triggers arrive every tick
## (and may be lost on the way, which only means the last ones are kept a moment longer);
## presses like a quick boost or an attack arrive once each, reliably.

var c := {}                 # latest controls
var edges: Array = []       # presses not yet used


func think(m: Mech, _dt: float) -> void:
	var k := m.cmd
	k.dash = false; k.light = false; k.heavy = false; k.reload = false; k.swap = -1; k.guard = -2
	if not c.is_empty():
		k.move = c.mv
		k.aim = c.aim
		k.glide = c.gl
		k.assault = c["as"]
		k.jump = c.jp
		k.brace = c.br
		k.vent = c.vt
		var f: int = c.f
		k.fire.arm_l = f & 1 != 0
		k.fire.arm_r = f & 2 != 0
		k.fire.back = f & 4 != 0
		k.focus = m.battle.by_net_id(c.fo)
		k.duel = m.battle.by_net_id(c.du)
		k.guard = c.gd
	for e: Array in edges:
		match e[0]:
			"dash":
				k.dash = true
				k.dash_dir = e[1]
			"light":
				k.guard = e[1]
				k.light = true
			"heavy":
				k.guard = e[1]
				k.heavy = true
			"reload":
				k.reload = true
			"swap":
				k.swap = e[1]
	edges.clear()


## The guest side: what to send for this tick's controls. `guard` is the guard last chosen.
static func pack(k: Mech.Cmd, guard: int) -> Dictionary:
	return {"mv": k.move, "aim": k.aim, "gl": k.glide, "as": k.assault, "jp": k.jump, "br": k.brace, "vt": k.vent,
		"f": int(k.fire.arm_l) | int(k.fire.arm_r) << 1 | int(k.fire.back) << 2,
		"fo": k.focus.net_id if k.focus and is_instance_valid(k.focus) else -1,
		"du": k.duel.net_id if k.duel and is_instance_valid(k.duel) else -1, "gd": guard}
