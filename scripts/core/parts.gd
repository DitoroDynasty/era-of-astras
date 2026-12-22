class_name Parts
extends RefCounted
## Every part in the game. This is the file to edit for balancing or adding content.
## Units: mass in tonnes, speed in m/s, turn in degrees/s, heat and energy in points.
##
## Two kinds of parts exist:
##  - Doll parts (family light / medium / heavy): alien frames. Bodies and slit-eyed heads only come
##    from a captured captain. Limbs and round-eyed heads are stripped from destroyed Dolls, or bought.
##  - Human parts (family human): weapons, reactors, backpacks. Made in the Oasis workshop.
## "price" is in scrap. Parts without one cannot be bought.

const SLOTS := ["body", "head", "legs", "arm_l", "arm_r", "held_1", "held_2", "held_3", "back", "reactor", "booster"]
const HELD := ["held_1", "held_2", "held_3"]
## Slots that may be left empty, and the stand-in part for each.
const EMPTY := {"back": "empty_back", "held_1": "empty_held", "held_2": "empty_held", "held_3": "empty_held"}
const SLOT_NAMES := {
	"body": "Body", "head": "Head", "legs": "Legs", "arm_l": "Left arm", "arm_r": "Right arm",
	"back": "Back", "reactor": "Reactor", "booster": "Backpack", "held_1": "Weapon 1", "held_2": "Weapon 2", "held_3": "Weapon 3",
}
const FRAMES := ["light", "medium", "heavy"]
const FRAME_NAMES := {"light": "Light", "medium": "Medium", "heavy": "Heavy"}

const DB := {
	# ---- Doll bodies: only a captured captain gives one
	"light_body": {"type": "body", "family": "light", "name": "Light Doll Frame", "mass": 10.0, "hp": 1000.0, "draw": 7, "torso_rate": 215.0, "torso_arc": 120.0, "heat_cap": 90.0, "plating": 0.0, "note": "Thin alien shell. Quick to aim, quick to fold."},
	"medium_body": {"type": "body", "family": "medium", "name": "Medium Doll Frame", "mass": 14.0, "hp": 1530.0, "draw": 8, "torso_rate": 150.0, "torso_arc": 120.0, "heat_cap": 100.0, "plating": 0.12, "note": "The first Doll ever dragged home. Average at everything."},
	"heavy_body": {"type": "body", "family": "heavy", "name": "Heavy Doll Frame", "mass": 22.0, "hp": 2400.0, "draw": 10, "torso_rate": 105.0, "torso_arc": 95.0, "heat_cap": 140.0, "plating": 0.28, "note": "Thick green plate. Slow to turn, slow to die."},

	# ---- Doll heads. Round eyes are common, slit eyes belong to captains
	"light_head": {"type": "head", "family": "light", "name": "Light Doll Head", "mass": 1.2, "hp": 300.0, "draw": 4, "sensor": 260.0, "cone": 18.0, "lead": true, "aim_help": 0.0, "price": 520, "note": "Long sight. Its range computer marks where to lead."},
	"medium_head": {"type": "head", "family": "medium", "name": "Medium Doll Head", "mass": 1.5, "hp": 370.0, "draw": 3, "sensor": 170.0, "cone": 14.0, "lead": false, "aim_help": 0.0, "price": 280, "note": "Sees far enough to regret it."},
	"heavy_head": {"type": "head", "family": "heavy", "name": "Heavy Doll Head", "mass": 3.0, "hp": 760.0, "draw": 3, "sensor": 140.0, "cone": 11.0, "lead": false, "aim_help": 0.0, "price": 450, "note": "Hard to break. Hard to see out of."},
	"light_slit": {"type": "head", "family": "light", "slit": true, "name": "Light Captain Head", "mass": 1.2, "hp": 330.0, "draw": 5, "sensor": 310.0, "cone": 24.0, "lead": true, "aim_help": 0.5, "note": "Slit eyes. Widest cone, a trace of aim help."},
	"medium_slit": {"type": "head", "family": "medium", "slit": true, "name": "Medium Captain Head", "mass": 1.5, "hp": 420.0, "draw": 5, "sensor": 230.0, "cone": 20.0, "lead": true, "aim_help": 0.35, "note": "Slit eyes. What the platoon looks through."},
	"heavy_slit": {"type": "head", "family": "heavy", "slit": true, "name": "Heavy Captain Head", "mass": 3.0, "hp": 820.0, "draw": 5, "sensor": 190.0, "cone": 16.0, "lead": true, "aim_help": 0.2, "note": "Slit eyes behind a wall of plate."},

	# ---- Doll legs
	"light_legs": {"type": "legs", "family": "light", "name": "Light Doll Legs", "mass": 7.0, "hp": 700.0, "draw": 8, "load": 38.0, "speed": 24.0, "turn": 115.0, "balance": 85.0, "jump": 18.0, "price": 560, "note": "Fastest legs there are. Easy to knock over."},
	"medium_legs": {"type": "legs", "family": "medium", "name": "Medium Doll Legs", "mass": 9.0, "hp": 1050.0, "draw": 6, "load": 48.0, "speed": 14.0, "turn": 80.0, "balance": 100.0, "jump": 13.0, "price": 320, "note": "Two honest legs."},
	"heavy_legs": {"type": "legs", "family": "heavy", "name": "Heavy Doll Legs", "mass": 17.0, "hp": 1800.0, "draw": 9, "load": 84.0, "speed": 11.5, "turn": 56.0, "balance": 170.0, "jump": 8.0, "price": 600, "note": "Pillars. Carries anything, dodges nothing."},

	# ---- Doll arms: hands that hold weapons from the rack, or punch when the rack is empty
	"light_arm": {"type": "arm", "family": "light", "name": "Light Doll Arm", "mass": 2.2, "hp": 480.0, "draw": 2, "kind": "hand", "steady": 1.15, "punch": 0.75, "reach": 5.4, "price": 260, "note": "Light grip. Weapons climb a little more in it."},
	"medium_arm": {"type": "arm", "family": "medium", "name": "Medium Doll Arm", "mass": 3.0, "hp": 700.0, "draw": 3, "kind": "hand", "steady": 1.0, "punch": 1.0, "reach": 5.8, "price": 200, "note": "Holds whatever is in the rack. Two hands hold it steadier."},
	"heavy_arm": {"type": "arm", "family": "heavy", "name": "Heavy Doll Arm", "mass": 6.0, "hp": 1250.0, "draw": 5, "kind": "hand", "steady": 0.65, "punch": 1.6, "reach": 6.2, "price": 420, "note": "A grip like a vice. Recoil climbs a third less, and it punches like a truck."},

	# ---- human weapon arms: replace a Doll arm entirely
	"rattler": {"type": "arm", "family": "human", "name": "Rattler Autocannon", "mass": 4.5, "hp": 580.0, "draw": 4, "kind": "gun", "dmg": 15.0, "stagger": 1.2, "heat": 1.5, "energy": 0.0, "mag": 36, "ammo": 432, "rate": 0.12, "reload": 2.2, "speed": 260.0, "spread": 0.0, "recoil": 0.7, "range": 220.0, "kick": 1.1, "feed": "mag", "belt": 0.040, "price": 300, "note": "Steady fire that climbs. On a belt it never reloads, only runs hot."},
	"breaker": {"type": "arm", "family": "human", "name": "Breaker Scattergun", "mass": 6.0, "hp": 650.0, "draw": 4, "kind": "gun", "dmg": 13.0, "pellets": 10, "stagger": 1.5, "heat": 9.0, "energy": 0.0, "mag": 6, "ammo": 60, "rate": 0.75, "reload": 0.55, "speed": 200.0, "spread": 0.0, "recoil": 9.0, "range": 80.0, "kick": 5.0, "feed": "shell", "belt": 0.22, "price": 320, "note": "Loads one shell at a time, and can fire between them. Fixed pellet pattern."},
	"needler": {"type": "arm", "family": "human", "name": "Needler", "mass": 3.5, "hp": 440.0, "draw": 5, "kind": "gun", "dmg": 25.0, "burst": 3, "stagger": 2.8, "heat": 3.0, "energy": 3.0, "mag": 18, "ammo": 216, "rate": 0.55, "reload": 1.9, "speed": 320.0, "spread": 0.0, "recoil": 1.6, "range": 260.0, "kick": 0.8, "feed": "mag", "belt": 0.055, "price": 380, "note": "Three-round bursts, light and exact."},
	"longshot": {"type": "arm", "family": "human", "name": "Longshot Rail", "mass": 9.5, "hp": 510.0, "draw": 9, "kind": "rail", "dmg": 244.0, "stagger": 23.1, "heat": 30.0, "energy": 42.0, "mag": 1, "ammo": 24, "rate": 0.4, "reload": 2.6, "charge": 0.9, "speed": 900.0, "spread": 0.0, "recoil": 30.0, "range": 420.0, "kick": 7.0, "feed": "mag", "price": 900, "note": "Hold to charge, let go when you like. More charge, more damage. Brace for it."},
	"arc_lance": {"type": "arm", "family": "human", "name": "Arc Lance", "mass": 8.5, "hp": 710.0, "draw": 12, "kind": "gun", "dmg": 130.0, "splash": 8.0, "stagger": 14.3, "heat": 12.0, "energy": 20.0, "mag": 1, "ammo": 0, "rate": 0.6, "reload": 2.6, "speed": 185.0, "spread": 0.0, "recoil": 7.0, "range": 280.0, "kick": 2.6, "feed": "cell", "price": 1300, "note": "Fed by the reactor. Built from a Doll's own power lines. No ammunition, only energy and heat."},
	"heat_edge": {"type": "arm", "family": "human", "name": "Heat Edge", "mass": 5.0, "hp": 780.0, "draw": 6, "kind": "melee", "dmg": 300.0, "stagger": 36.8, "heat": 8.0, "reach": 9.5, "pace": 0.9, "price": 450, "note": "A blade on the arm. Beside a gun it can only make simple cuts and blunt an attack."},
	"pile_driver": {"type": "arm", "family": "human", "name": "Pile Driver", "mass": 11.0, "hp": 1220.0, "draw": 5, "kind": "melee", "dmg": 560.0, "stagger": 100.0, "heat": 12.0, "reach": 7.0, "pace": 1.25, "thrust": true, "price": 650, "note": "A slow punch on the arm. Up to twice as hard when you hit it at full boost."},

	# ---- held weapons. handling scales how fast the torso can aim while the weapon is up
	"empty_held": {"type": "held", "family": "none", "name": "Empty rack", "mass": 0.0, "hp": 1.0, "draw": 0, "kind": "none", "note": "Saves weight. Hands with nothing to hold punch."},
	"farsight": {"type": "held", "family": "human", "name": "Farsight Sniper", "mass": 7.0, "hp": 0.0, "draw": 6, "kind": "gun", "feed": "mag", "two": true, "zoom": 4.0, "handling": 0.38, "dmg": 430.0, "stagger": 26.0, "heat": 15.0, "energy": 6.0, "mag": 4, "ammo": 32, "rate": 1.25, "reload": 3.0, "speed": 1100.0, "spread": 0.0, "recoil": 16.0, "range": 700.0, "kick": 6.0, "price": 800, "note": "Scoped and dead straight. Swings like a fence post, so aim before they move."},
	"marshal": {"type": "held", "family": "human", "name": "Marshal Rifle", "mass": 4.0, "hp": 0.0, "draw": 4, "kind": "gun", "feed": "mag", "zoom": 1.7, "handling": 0.9, "dmg": 34.0, "stagger": 3.0, "heat": 2.2, "energy": 0.0, "mag": 24, "ammo": 288, "rate": 0.2, "reload": 1.9, "speed": 430.0, "spread": 0.0, "recoil": 1.2, "range": 320.0, "kick": 0.9, "price": 400, "note": "The one that is never wrong. Fast rounds, little climb."},
	"thumper": {"type": "held", "family": "human", "name": "Thumper", "mass": 5.0, "hp": 0.0, "draw": 3, "kind": "mortar", "feed": "shell", "handling": 0.8, "dmg": 105.0, "splash": 7.0, "stagger": 22.0, "heat": 8.0, "energy": 0.0, "mag": 5, "ammo": 45, "rate": 0.5, "reload": 0.8, "speed": 72.0, "spread": 0.0, "recoil": 5.0, "range": 230.0, "kick": 2.0, "low": true, "price": 500, "note": "Lobs grenades over cars and round corners. Loads one at a time."},
	"carver": {"type": "held", "family": "human", "name": "Carver Sword", "mass": 4.5, "hp": 0.0, "draw": 4, "kind": "melee", "handling": 1.15, "dmg": 340.0, "stagger": 40.0, "heat": 7.0, "reach": 11.0, "pace": 1.0, "price": 380, "note": "Long, honest steel. In both hands: guard left, top or right, light and heavy cuts, and parries."},

	# ---- back
	"empty_back": {"type": "back", "family": "none", "name": "No back unit", "mass": 0.0, "hp": 1.0, "draw": 0, "kind": "none", "note": "Saves weight."},
	"swarm_pod": {"type": "back", "family": "human", "name": "Swarm Pod", "mass": 5.0, "hp": 410.0, "draw": 6, "kind": "missile", "dmg": 36.0, "splash": 4.0, "burst": 6, "stagger": 4.4, "heat": 16.0, "energy": 8.0, "mag": 6, "ammo": 60, "rate": 1.0, "reload": 5.5, "speed": 62.0, "spread": 0.0, "recoil": 4.0, "range": 300.0, "feed": "mag", "price": 700, "note": "Six missiles. They follow only while you keep the target inside your tracking cone."},
	"cooling_fins": {"type": "back", "family": "human", "name": "Cooling Fins", "mass": 3.0, "hp": 340.0, "draw": 2, "kind": "none", "cooling": 7.0, "price": 300, "note": "Passive. Sheds more heat until they are shot off."},
	"hammer_mortar": {"type": "back", "family": "human", "name": "Hammerhead Mortar", "mass": 9.0, "hp": 710.0, "draw": 6, "kind": "mortar", "dmg": 141.0, "splash": 11.0, "stagger": 24.8, "heat": 20.0, "energy": 6.0, "mag": 2, "ammo": 24, "rate": 1.1, "reload": 2.0, "speed": 62.0, "spread": 0.0, "recoil": 12.0, "range": 200.0, "kick": 2.0, "feed": "shell", "price": 650, "note": "Lobs shells over cover."},

	# ---- reactors: output must cover the draw of every other part
	"candle": {"type": "reactor", "family": "human", "name": "Candle R-9", "mass": 4.0, "hp": 0.0, "draw": 0, "output": 42, "energy": 100.0, "regen": 24.0, "cooling": 11.0, "price": 200, "note": "Small, cool and tired."},
	"furnace": {"type": "reactor", "family": "human", "name": "Furnace R-14", "mass": 7.5, "hp": 0.0, "draw": 0, "output": 60, "energy": 125.0, "regen": 31.0, "cooling": 10.0, "price": 600, "note": "Plenty of power, runs warm."},
	"coldheart": {"type": "reactor", "family": "human", "name": "Coldheart R-11", "mass": 6.0, "hp": 0.0, "draw": 0, "output": 50, "energy": 90.0, "regen": 27.0, "cooling": 17.0, "price": 750, "note": "For pilots who never stop shooting."},
	"siege_heart": {"type": "reactor", "family": "human", "name": "Siege Heart", "mass": 8.0, "hp": 0.0, "draw": 0, "output": 76, "energy": 150.0, "regen": 38.0, "cooling": 13.0, "price": 2200, "note": "Oasis defence grade. Nobody sells these twice."},
	"doll_core": {"type": "reactor", "family": "doll", "name": "Doll Core", "mass": 6.0, "hp": 0.0, "draw": 0, "output": 52, "energy": 115.0, "regen": 29.0, "cooling": 9.0, "note": "The alien heart a captain carries. Strong, and it never quite cools."},

	# ---- backpacks: a jetpack to move, an ammunition drum to keep shooting, or nothing
	"bare_back": {"type": "booster", "family": "none", "name": "No backpack", "mass": 0.0, "hp": 0.0, "draw": 0, "jets": false, "dash": 18.0, "cost": 14.0, "heat": 2.0, "hover": 0.0, "glide": 1.15, "note": "How Dolls move: walking, and lunging off the legs."},
	"belt_pack": {"type": "booster", "family": "human", "name": "Ammo Drum", "mass": 5.0, "hp": 0.0, "draw": 2, "jets": false, "belt": true, "dash": 21.0, "cost": 14.0, "heat": 2.0, "hover": 0.0, "glide": 1.3, "price": 400, "note": "Belts feed both arm guns: no reloading, but barrels overheat. No jets: you run, and lunge on your legs."},
	"puffer": {"type": "booster", "family": "human", "name": "Puffer Jetpack", "mass": 3.0, "hp": 0.0, "draw": 3, "dash": 34.0, "cost": 22.0, "heat": 7.0, "hover": 15.0, "glide": 1.5, "jets": true, "price": 300, "note": "An honest jetpack. Gets you off the ground."},
	"kickstar": {"type": "booster", "family": "human", "name": "Kickstar Jetpack", "mass": 3.0, "hp": 0.0, "draw": 6, "dash": 46.0, "cost": 25.0, "heat": 10.0, "hover": 18.0, "glide": 1.9, "jets": true, "price": 700, "note": "For light Astras that live by moving."},
	"hauler": {"type": "booster", "family": "human", "name": "Hauler Jetpack", "mass": 5.5, "hp": 0.0, "draw": 7, "dash": 44.0, "cost": 30.0, "heat": 12.0, "hover": 30.0, "glide": 1.6, "jets": true, "price": 650, "note": "Made to move heavy frames."},
}

## What a hand does with nothing to hold. Scaled by the arm's "punch" and "reach".
const FIST := {"type": "held", "family": "none", "name": "Fist", "kind": "melee", "dmg": 140.0, "stagger": 32.0, "heat": 3.0, "reach": 5.6, "pace": 0.85, "fist": true, "note": "Better than nothing."}

## Dolls. Unarmed, slow, and not very good at fighting. They come in platoons of 3 to 5,
## and every platoon has exactly one slit-eyed captain.
const SPECIES := {
	"light": {"name": "Light Doll", "threat": 1, "scrap": 50, "loadout": {"body": "light_body", "head": "light_head", "legs": "light_legs", "arm_l": "light_arm", "arm_r": "light_arm", "reactor": "doll_core", "booster": "bare_back"}},
	"medium": {"name": "Doll", "threat": 1, "scrap": 70, "loadout": {"body": "medium_body", "head": "medium_head", "legs": "medium_legs", "arm_l": "medium_arm", "arm_r": "medium_arm", "reactor": "doll_core", "booster": "bare_back"}},
	"heavy": {"name": "Heavy Doll", "threat": 2, "scrap": 120, "loadout": {"body": "heavy_body", "head": "heavy_head", "legs": "heavy_legs", "arm_l": "heavy_arm", "arm_r": "heavy_arm", "reactor": "doll_core", "booster": "bare_back"}},
}

## Issued to military recruits: balanced, and locked until they reclaim an Astra of their own.
const MILITARY := {"body": "medium_body", "head": "medium_head", "legs": "medium_legs", "arm_l": "medium_arm", "arm_r": "medium_arm", "held_1": "marshal", "held_2": "carver", "reactor": "candle", "booster": "puffer"}
## What a wealthy recruit starts designing from.
const STARTER := MILITARY

## The ranked ladder of Reclaimers, lowest first. Winning takes one part from the loser.
const RIVALS := [
	{"rank": 5, "pilot": "Oddment", "mech": "Second Hand", "skill": 0.2, "prize": "thumper", "paint": ["#d9a441", "#4b5563"], "line": "I only lose to people who show up. So, hi.", "loadout": {"body": "medium_body", "head": "medium_head", "legs": "medium_legs", "arm_l": "breaker", "arm_r": "rattler", "reactor": "candle", "booster": "belt_pack"}},
	{"rank": 4, "pilot": "Pell", "mech": "Long Goodbye", "skill": 0.65, "prize": "longshot", "paint": ["#5b8c85", "#e8e4d8"], "line": "Stand still. It's quicker for both of us.", "loadout": {"body": "light_body", "head": "light_slit", "legs": "medium_legs", "arm_l": "medium_arm", "arm_r": "medium_arm", "held_1": "farsight", "held_2": "marshal", "reactor": "furnace", "booster": "puffer"}},
	{"rank": 3, "pilot": "Mama Voss", "mech": "Cathedral", "skill": 0.55, "prize": "swarm_pod", "paint": ["#7a3b4e", "#d8c9a8"], "line": "I built this one around the noise it makes.", "loadout": {"body": "heavy_body", "head": "heavy_head", "legs": "heavy_legs", "arm_l": "pile_driver", "arm_r": "breaker", "back": "hammer_mortar", "reactor": "furnace", "booster": "hauler"}},
	{"rank": 2, "pilot": "Isk", "mech": "Paper Wasp", "skill": 0.5, "prize": "coldheart", "paint": ["#e6e1f2", "#5a4a9c"], "line": "You'll hear me after.", "loadout": {"body": "light_body", "head": "light_head", "legs": "light_legs", "arm_l": "light_arm", "arm_r": "light_arm", "held_1": "carver", "reactor": "coldheart", "booster": "kickstar"}},
	{"rank": 1, "pilot": "Corvina", "mech": "Noon", "skill": 1.0, "prize": "siege_heart", "paint": ["#20242e", "#ffc53d"], "line": "Nobody has made me change a part in two years.", "loadout": {"body": "medium_body", "head": "medium_slit", "legs": "medium_legs", "arm_l": "arc_lance", "arm_r": "heat_edge", "back": "swarm_pod", "reactor": "siege_heart", "booster": "kickstar"}},
]


static func get_part(id: String) -> Dictionary:
	return DB[id]


static func slot_accepts(slot: String, id: String) -> bool:
	var t: String = DB[id].type
	return t == slot or (t == "arm" and slot.begins_with("arm")) or (t == "held" and slot.begins_with("held"))


## Turns {slot: id} into the {slot: {id, q}} form a mech is built from. q is condition, 0.5 to 1.
static func instance(loadout: Dictionary, q := 1.0) -> Dictionary:
	var out := {}
	for s in SLOTS:
		out[s] = {"id": loadout.get(s, EMPTY.get(s, "")), "q": q}
	return out


static func has_hand(build: Dictionary) -> bool:
	return DB[build.arm_l.id].kind == "hand" or DB[build.arm_r.id].kind == "hand"


static func is_doll(id: String) -> bool:
	return DB[id].family in FRAMES


## A frame's own fist, from the arm it is on.
static func fist(arm_id: String) -> Dictionary:
	var a: Dictionary = DB[arm_id]
	var f := FIST.duplicate()
	f.dmg = FIST.dmg * a.get("punch", 1.0)
	f.stagger = FIST.stagger * a.get("punch", 1.0)
	f.reach = a.get("reach", FIST.reach)
	return f


## All derived numbers for a build. The hangar and the live mech both use this, so they always agree.
static func stats(build: Dictionary) -> Dictionary:
	var p := {}
	var mass := 0.0
	var draw := 0
	for s in SLOTS:
		p[s] = DB[build[s].id]
		mass += p[s].mass
		draw += p[s].draw
	var carried: float = mass - p.legs.mass
	var ratio: float = carried / p.legs.load
	var over := maxf(0.0, ratio - 1.0)
	var jets: bool = p.booster.jets
	# thrust against weight decides whether a machine dances or stomps
	var agility: float = clampf((p.booster.dash / mass - 0.85) / 0.6, 0.0, 1.0) if jets else 0.0
	var imbalance: float = absf(p.arm_l.mass - p.arm_r.mass) / 12.0
	var st := {
		"mass": mass, "carried": carried, "load": p.legs.load, "load_ratio": ratio,
		"output": p.reactor.output, "draw": draw,
		"speed": p.legs.speed * (1.12 - 0.27 * minf(ratio, 1.0)) * maxf(0.4, 1.0 - over * 2.5),
		"turn": p.legs.turn * (1.1 - 0.25 * minf(ratio, 1.0)) * maxf(0.5, 1.0 - over * 2.0),
		"accel": lerpf(34.0, 46.0, agility) * sqrt(30.0 / maxf(mass, 12.0)),
		"agility": agility, "jets": jets, "belt": p.booster.get("belt", false), "plating": p.body.plating,
		"jump": p.legs.jump * (1.1 - 0.3 * minf(ratio, 1.0)),
		"dash": p.booster.dash * clampf(sqrt(42.0 / mass), 0.7, 1.15) * (lerpf(0.78, 1.08, agility) if jets else 1.0),
		"balance": p.legs.balance, "balance_regen": 26.0 * (1.0 - 0.5 * clampf(imbalance, 0.0, 1.0)),
		"imbalance": imbalance,
		"energy": p.reactor.energy, "regen": p.reactor.regen,
		"cooling": p.reactor.cooling + p.back.get("cooling", 0.0), "heat_cap": p.body.heat_cap,
		"torso_rate": p.body.torso_rate, "torso_arc": p.body.torso_arc,
		"sensor": p.head.sensor, "cone": p.head.cone, "lead": p.head.lead, "aim_help": p.head.aim_help,
		"glide": 1.0 + (p.booster.glide - 1.0) * (lerpf(0.62, 1.05, agility) if jets else 1.0),
	}
	var hp := 0.0
	for s in ["body", "head", "legs", "arm_l", "arm_r", "back"]:
		hp += p[s].hp * build[s].q
	st["hp"] = hp
	st["idle_rack"] = not has_hand(build) and HELD.any(func(h: String) -> bool: return p[h].kind != "none")
	st["ok"] = draw <= p.reactor.output and ratio <= 1.2
	st["why"] = "" if st.ok else ("Reactor can't power this build" if draw > p.reactor.output else "Too heavy for these legs")
	return st
