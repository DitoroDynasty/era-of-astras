class_name Spawner
extends RefCounted
## Rolls random opponents: Doll platoons, and rogue Reclaimers flying whatever they could build.

const CALLSIGNS := ["Tern", "Bricklayer", "Ninepin", "Dovetail", "Halfmast", "Quill", "Marrow", "Sixpence", "Oxbow", "Lantern", "Gristle", "Vesper", "Tallow", "Hobnail", "Magpie", "Cinder", "Plumb", "Wicket"]
const PAINTS := [["#5b7ea6", "#e8e4d8"], ["#8a9a5b", "#e6d7a8"], ["#a65b7e", "#f0e0e8"], ["#c9c2b4", "#3f6f6a"], ["#6f5f8f", "#e0b050"], ["#b86b3d", "#2f3d4d"], ["#39424e", "#e0633a"], ["#d8d2c2", "#a03c3c"]]


## One Doll. danger 0 (near the Oasis) to 5 (the far edge). Dolls never get better at fighting
## by much; out there they are just tougher, and there are more heavies.
static func doll(frame: String, danger: int, rng: RandomNumberGenerator, is_captain := false) -> Dictionary:
	var d: Dictionary = Parts.SPECIES[frame]
	var l: Dictionary = d.loadout.duplicate()
	if is_captain:
		l.head = frame + "_slit"
	var pal: Array = MechModel.DOLL_PAINT.duplicate()
	var c := Color(pal[0])
	pal[0] = "#" + Color.from_hsv(fposmod(c.h + rng.randf_range(-0.025, 0.025), 1.0), c.s * rng.randf_range(0.85, 1.15), c.v * rng.randf_range(0.9, 1.06)).to_html(false)
	return {"build": Parts.instance(l, clampf(rng.randf_range(0.72, 0.9) + danger * 0.02, 0.5, 1.0)), "title": ("%s Captain" % Parts.FRAME_NAMES[frame]) if is_captain else d.name,
		"paint": pal, "species": frame, "brain": "doll", "captain": is_captain,
		"skill": clampf(0.12 + danger * 0.06 + (0.06 if is_captain else 0.0), 0.0, 0.5),
		"tough": 0.85 + danger * 0.10, "scrap": int(d.scrap * (1.0 + danger * 0.25) * (1.5 if is_captain else 1.0))}


## A platoon: 3 to 5 Dolls, exactly one of them a captain. Bigger and heavier further out.
static func platoon(danger: int, rng: RandomNumberGenerator, pool: Array) -> Array:
	var n := 3 + mini(rng.randi_range(0, 1 + danger / 2), 2)
	var out: Array = []
	var cap := rng.randi() % n
	for i in n:
		var f: String = pool[rng.randi() % pool.size()]
		if danger >= 3 and rng.randf() < 0.2 * (danger - 2):
			f = "heavy"
		out.append(doll(f, danger, rng, i == cap))
	return out


## A rogue Reclaimer in a scavenged Astra.
static func pilot(danger: int, rng: RandomNumberGenerator) -> Dictionary:
	return {"build": random_build(rng, 0.7 + danger * 0.05), "title": CALLSIGNS[rng.randi() % CALLSIGNS.size()], "paint": PAINTS[rng.randi() % PAINTS.size()], "brain": "duelist", "skill": clampf(0.3 + danger * 0.11, 0.0, 0.95), "tough": 1.0, "scrap": 150 + danger * 60}


## A legal random Astra: Doll frame, human weapons, enough power, not overloaded, something to shoot.
static func random_build(rng: RandomNumberGenerator, q := 0.9, sane := true) -> Dictionary:
	var by := {}
	for id in Parts.DB:
		var p: Dictionary = Parts.DB[id]
		if id in ["siege_heart", "doll_core", "bare_back"] or p.get("slit", false):
			continue
		by.get_or_add(p.type, []).append(id)
	for _i in 600:
		var l := {}
		var frame: String = Parts.FRAMES[rng.randi() % 3]
		l.body = frame + "_body"
		l.head = frame + "_head" if rng.randf() < 0.7 else Parts.FRAMES[rng.randi() % 3] + "_head"
		l.legs = frame + "_legs" if rng.randf() < 0.7 else Parts.FRAMES[rng.randi() % 3] + "_legs"
		for s in ["arm_l", "arm_r"]:
			var arms: Array = by.arm
			l[s] = frame + "_arm" if rng.randf() < 0.45 else arms[rng.randi() % arms.size()]
		for s in ["back", "reactor", "booster"]:
			var pool: Array = by[s]
			l[s] = pool[rng.randi() % pool.size()]
		if rng.randf() < 0.5:
			l.back = "empty_back"
		var hands: bool = Parts.DB[l.arm_l].kind == "hand" or Parts.DB[l.arm_r].kind == "hand"
		if hands:
			l.held_1 = ["farsight", "marshal", "thumper", "marshal"][rng.randi() % 4]
			l.held_2 = ["carver", "empty_held"][rng.randi() % 2]
		var gun: bool = hands or not (Parts.DB[l.arm_l].kind == "melee" and Parts.DB[l.arm_r].kind == "melee")
		var st := Parts.stats(Parts.instance(l))
		if gun and st.ok and (st.load_ratio <= 1.0 or not sane):
			return Parts.instance(l, q)
	return Parts.instance(Parts.MILITARY, q)
