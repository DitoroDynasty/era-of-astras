class_name MechModel
extends Node3D
## The visible body: builds part meshes, walks on planted feet, and owns the hitboxes.
## Forward is -Z. The node sits at ground level.

signal footfall(pos: Vector3, heavy: float)

## Doll colours: alien green metal. Round eyes glow pale, a captain's slits glow red.
const DOLL_PAINT := ["#7ea38b", "#557a64", "#22302a", "#dafff0"]
const CAPTAIN_EYES := "#ff5a46"

## Every machine is a Doll frame underneath: light, medium or heavy.
const LEGS := {
	"light": {"n": 2, "hip": Vector3(0.85, 0, 0), "home": Vector3(1.25, 0, 0.05), "ride": 5.6, "a": 3.0, "b": 3.1, "bend": Vector3(0, 0.1, -1), "lift": 1.6, "w": 0.75},
	"medium": {"n": 2, "hip": Vector3(1.1, 0, 0), "home": Vector3(1.6, 0, 0.05), "ride": 5.0, "a": 2.65, "b": 2.75, "bend": Vector3(0, 0.1, -1), "lift": 1.15, "w": 1.0},
	"heavy": {"n": 2, "hip": Vector3(1.5, 0, 0), "home": Vector3(2.1, 0, 0.1), "ride": 4.6, "a": 2.45, "b": 2.55, "bend": Vector3(0, 0.1, -1), "lift": 0.85, "w": 1.45},
}

const MOUNTS := {
	"light": {"head": Vector3(0, 3.25, -0.15), "arm": Vector3(1.55, 2.55, 0.0), "back": Vector3(0, 2.3, 1.0), "box": [Vector3(0, 1.7, 0), Vector3(2.4, 3.2, 2.0)], "w": 0.78},
	"medium": {"head": Vector3(0, 3.6, -0.15), "arm": Vector3(2.0, 2.65, 0.0), "back": Vector3(0, 2.3, 1.25), "box": [Vector3(0, 1.8, 0), Vector3(3.2, 3.4, 2.4)], "w": 1.0},
	"heavy": {"head": Vector3(0, 3.55, -0.6), "arm": Vector3(2.7, 2.6, -0.1), "back": Vector3(0, 2.5, 1.65), "box": [Vector3(0, 1.9, 0.1), Vector3(4.4, 3.6, 3.2)], "w": 1.35},
}

var hip: Node3D
var torso: Node3D
var head: Node3D
var arm := {}          # "arm_l"/"arm_r" -> Node3D
var muzzle := {}       # slot -> Node3D
var back: Node3D
var comp_nodes := {}   # component -> Array of nodes hidden when it breaks
var mats := {}         # component -> ShaderMaterial
var legs: Array[Dictionary] = []
var spec: Dictionary
var fam_body: String
var kinds := {}
var slit := false

var torso_yaw := 0.0
var torso_pitch := 0.0
var aim_range := 60.0
var down := 0.0        # 0 standing, 1 on the ground
var crouch := 0.0
var velocity := Vector3.ZERO
var skating := false
var airborne := false
var lean := Vector2.ZERO
var hand_slot := ""
var held_nodes: Array[Node3D] = []
var held_muzzles: Array[Node3D] = []
var held_i := -1
var raise_held := 1.0
# melee stance, copied from the mech every tick (see Mech._melee)
var mel_mode := 0      # 0 none, 1 soft, 2 full
var guard := 0         # -1 left, 0 top, 1 right
var mel_open := 0.0    # parried open
var atk_dir := 0
var atk_slot := ""
var atk_p := -1.0      # wind-up progress 0..1, -1 when not attacking
var atk_heavy := false
var rec := 0.0
var _last_dir := 0
var _aim := {}         # each arm's current pointing direction, eased toward the stance
const G_POSE := {-1: Vector3(-0.55, 0.6, -0.6), 0: Vector3(0.0, 0.88, -0.45), 1: Vector3(0.55, 0.6, -0.6)}
const W_POSE := {-1: Vector3(-0.85, 0.45, 0.3), 0: Vector3(0.0, 0.9, 0.4), 1: Vector3(0.85, 0.45, 0.3)}
const S_POSE := {-1: Vector3(0.6, -0.3, -0.75), 0: Vector3(0.0, -0.5, -0.85), 1: Vector3(-0.6, -0.3, -0.75)}
var kick := {"arm_l": 0.0, "arm_r": 0.0}
var ragged := false    # legs broken: limp
var live := true       # false in the hangar: no ground probing
var _dip := 0.0
var _bob := 0.0


func build(b: Dictionary, paint: Array, owner_mech: Node = null) -> void:
	for c in get_children():
		c.queue_free()
	held_nodes.clear(); held_muzzles.clear(); hand_slot = ""; held_i = -1
	legs.clear(); comp_nodes.clear(); mats.clear(); arm.clear(); muzzle.clear()
	fam_body = Parts.DB[b.body.id].family
	spec = LEGS[Parts.DB[b.legs.id].family]
	slit = Parts.DB[b.head.id].get("slit", false)
	var eyes: Color = Color(paint[3] if paint.size() > 3 else "#7fe9ff")
	if slit:
		eyes = Color(CAPTAIN_EYES)
	var pal := [Color(paint[0]), Color(paint[1]), Color(paint[2] if paint.size() > 2 else "#2b323d"), eyes, Color("#efe9da"), Color("#8b95a1"), Color(MeshKit.ALIEN_GREEN)]
	for comp in ["body", "head", "legs", "arm_l", "arm_r", "back"]:
		mats[comp] = MeshKit.material(pal)
		comp_nodes[comp] = []

	hip = Node3D.new()
	add_child(hip)
	hip.position.y = spec.ride
	_mesh(hip, _pelvis(), "legs")
	torso = Node3D.new()
	hip.add_child(torso)
	torso.position.y = 0.45
	_mesh(torso, _body(fam_body), "body")
	var mt: Dictionary = MOUNTS[fam_body]

	head = Node3D.new()
	head.position = mt.head
	torso.add_child(head)
	_mesh(head, _head(Parts.DB[b.head.id].family, slit), "head")

	for s in ["arm_l", "arm_r"]:
		var side := -1.0 if s == "arm_l" else 1.0
		var n := Node3D.new()
		n.position = Vector3(mt.arm.x * side, mt.arm.y, mt.arm.z)
		torso.add_child(n)
		arm[s] = n
		var m := Node3D.new()
		n.add_child(m)
		muzzle[s] = m
		kinds[s] = Parts.DB[b[s].id].kind
		_mesh(n, _weapon(b[s].id, side, m, mt.w), s)

	back = Node3D.new()
	back.position = mt.back
	torso.add_child(back)
	var bm := Node3D.new()
	back.add_child(bm)
	muzzle["back"] = bm
	if b.back.id != "empty_back":
		_mesh(back, _back(b.back.id, bm), "back")

	for s in ["arm_r", "arm_l"]:
		if kinds[s] == "hand" and hand_slot == "":
			hand_slot = s
	if hand_slot != "":
		for h in Parts.HELD:
			if Parts.DB[b[h].id].kind != "none":
				var hn := Node3D.new()
				var hm := Node3D.new()
				var mi := MeshInstance3D.new()
				mi.mesh = _held(b[h].id, hm).commit()
				mi.material_override = mats[hand_slot]
				hn.add_child(mi)
				hn.add_child(hm)
				torso.add_child(hn)
				held_nodes.append(hn)
				held_muzzles.append(hm)
		if held_nodes.size() > 0:
			show_held(0, "")

	_build_legs(Parts.DB[b.legs.id].family)

	if owner_mech:
		_hitbox(owner_mech, torso, "body", mt.box[0], mt.box[1])
		_hitbox(owner_mech, head, "head", Vector3(0, 0.4, -0.3), Vector3(1.7, 1.7, 2.0))
		_hitbox(owner_mech, arm["arm_l"], "arm_l", Vector3(-0.2, -0.9, -1.0), Vector3(1.5, 2.8, 4.2))
		_hitbox(owner_mech, arm["arm_r"], "arm_r", Vector3(0.2, -0.9, -1.0), Vector3(1.5, 2.8, 4.2))
		if b.back.id != "empty_back":
			_hitbox(owner_mech, back, "back", Vector3(0, 0.6, 0.6), Vector3(2.4, 2.0, 1.8))
		var w: float = spec.home.x * 2.0 + 1.0
		_hitbox(owner_mech, hip, "legs", Vector3(0, -spec.ride * 0.5, 0), Vector3(w, spec.ride, maxf(2.4, spec.home.z * 1.7)))


func _mesh(parent: Node3D, kit: MeshKit, comp: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = kit.commit()
	mi.material_override = mats[comp]
	parent.add_child(mi)
	comp_nodes[comp].append(mi)
	return mi


func _hitbox(m: Node, parent: Node3D, comp: String, pos: Vector3, size: Vector3) -> void:
	var a := Area3D.new()
	a.collision_layer = 4
	a.collision_mask = 0
	a.monitoring = false
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.position = pos
	a.add_child(cs)
	a.set_meta("mech", m)
	a.set_meta("comp", comp)
	parent.add_child(a)
	comp_nodes[comp].append(a)
	m.hitboxes.append(a.get_rid())


## Put weapon i in the hand and the rest on the back.
func show_held(i: int, kind: String) -> void:
	held_i = i
	var base: Vector3 = MOUNTS[fam_body].back
	for j in held_nodes.size():
		var n := held_nodes[j]
		var home: Node3D = arm[hand_slot] if j == i else torso
		if n.get_parent() != home:
			n.get_parent().remove_child(n)
			home.add_child(n)
		if j == i:
			n.transform = Transform3D(Basis.IDENTITY, Vector3((-0.25 if hand_slot == "arm_l" else 0.25), -1.6, -1.9))
		else:
			n.transform = Transform3D(MeshKit.rot(84, 0, (j - 1) * 14.0), base + Vector3((j - 1) * 1.1, -2.2, 0.9))
	if i >= 0 and i < held_muzzles.size():
		muzzle[hand_slot] = held_muzzles[i]
	if kind != "":
		kinds[hand_slot] = kind


func drop_held(i: int) -> void:
	if i >= 0 and i < held_nodes.size():
		held_nodes[i].visible = false


# ------------------------------------------------------------------ shapes

func _pelvis() -> MeshKit:
	var k := MeshKit.new()
	var w: float = spec.w
	k.block(Vector3(0, 0.05, 0), Vector3(1.9 * w + 0.4, 1.0, 1.5 * w), MeshKit.MAIN, Vector3.ZERO, Vector2(0.8, 0.85), Vector2.ZERO, 0.32)
	k.ball(Vector3(0, 0.55, 0), Vector3(0.55, 0.45, 0.55) * w)
	k.mirror = true
	k.ball(Vector3(spec.hip.x, -0.05, 0), Vector3(0.55, 0.55, 0.55) * w)
	return k


## The torso of a Doll. Smooth, seamed, faceless, ball-jointed. Captains look the same from the neck down.
func _body(f: String) -> MeshKit:
	var k := MeshKit.new()
	var mt: Dictionary = MOUNTS[f]
	var w: float = mt.w
	var sh: Vector3 = mt.arm
	match f:
		"light":
			for i in 3:          # a visible spine
				k.ball(Vector3(0, 0.25 + i * 0.42, 0.05), Vector3(0.42, 0.24, 0.38))
			k.block(Vector3(0, 2.05, 0), Vector3(2.0, 1.75, 1.35), MeshKit.MAIN, Vector3.ZERO, Vector2(1.08, 0.82), Vector2.ZERO, 0.36)
			k.block(Vector3(0, 1.38, -0.12), Vector3(1.2, 0.55, 0.9), MeshKit.TRIM, Vector3.ZERO, Vector2(1.2, 1), Vector2.ZERO, 0.4)
			k.block(Vector3(0, 2.2, -0.7), Vector3(1.0, 0.06, 0.08), MeshKit.DARK)
			k.tube(Vector3(0, 2.98, 0), 0.32, 0.28, 0.4, MeshKit.ALIEN, Vector3.ZERO, 8)
		"medium":
			k.tube(Vector3(0, 0.5, 0), 0.62, 0.7, 1.0, MeshKit.ALIEN, Vector3.ZERO, 10)
			for i in 3:
				k.tube(Vector3(0, 0.2 + i * 0.32, 0), 0.74, 0.74, 0.08, MeshKit.DARK, Vector3.ZERO, 10)
			k.block(Vector3(0, 2.15, 0), Vector3(2.7, 2.1, 1.85), MeshKit.MAIN, Vector3.ZERO, Vector2(1.12, 0.84), Vector2.ZERO, 0.34)
			k.block(Vector3(0, 1.08, -0.08), Vector3(1.7, 0.75, 1.35), MeshKit.TRIM, Vector3(-4, 0, 0), Vector2(1.18, 1.05), Vector2.ZERO, 0.38)
			k.block(Vector3(0, 2.35, -0.92), Vector3(0.08, 1.5, 0.06), MeshKit.DARK)
			k.tube(Vector3(0, 3.3, 0), 0.4, 0.34, 0.45, MeshKit.ALIEN, Vector3.ZERO, 8)
			k.mirror = true
			k.block(Vector3(0.78, 2.5, -0.9), Vector3(0.9, 0.06, 0.06), MeshKit.DARK, Vector3(0, 0, -12))
		"heavy":
			k.tube(Vector3(0, 0.5, 0.05), 0.9, 1.0, 1.0, MeshKit.ALIEN, Vector3.ZERO, 10)
			k.block(Vector3(0, 2.2, 0.15), Vector3(3.7, 2.5, 2.7), MeshKit.MAIN, Vector3.ZERO, Vector2(1.06, 0.82), Vector2.ZERO, 0.3)
			k.block(Vector3(0, 2.15, -1.2), Vector3(2.9, 2.0, 0.7), MeshKit.TRIM, Vector3(-6, 0, 0), Vector2(1.1, 0.9), Vector2.ZERO, 0.32)
			k.block(Vector3(0, 1.0, -0.2), Vector3(2.4, 0.9, 1.9), MeshKit.TRIM, Vector3.ZERO, Vector2(1.15, 1.05), Vector2.ZERO, 0.34)
			k.block(Vector3(0, 3.35, 0.7), Vector3(2.6, 0.8, 1.6), MeshKit.MAIN, Vector3(14, 0, 0), Vector2(0.8, 0.7), Vector2.ZERO, 0.35)
			k.block(Vector3(0, 2.4, -1.56), Vector3(2.1, 0.07, 0.06), MeshKit.DARK)
			k.block(Vector3(0, 1.9, -1.56), Vector3(1.7, 0.07, 0.06), MeshKit.DARK)
	# shoulder joints
	k.mirror = true
	k.ball(Vector3(sh.x, sh.y, sh.z), Vector3(0.72, 0.72, 0.72) * w)
	return k


## An egg with a face. Two round eyes, or a captain's two slits.
func _head(f: String, captain: bool) -> MeshKit:
	var k := MeshKit.new()
	var s: float = {"light": 0.82, "medium": 1.0, "heavy": 0.95}[f]
	k.tube(Vector3(0, -0.15, 0.05), 0.32 * s, 0.3 * s, 0.6, MeshKit.ALIEN, Vector3.ZERO, 8)
	match f:
		"light":
			k.ball(Vector3(0, 0.62, 0), Vector3(0.62, 0.9, 0.72), MeshKit.MAIN, Vector3(-8, 0, 0), 7, 12)
		"medium":
			k.ball(Vector3(0, 0.66, 0), Vector3(0.78, 0.92, 0.86), MeshKit.MAIN, Vector3.ZERO, 7, 12)
			k.block(Vector3(0, 0.12, -0.52), Vector3(0.7, 0.35, 0.3), MeshKit.TRIM, Vector3(-18, 0, 0), Vector2(0.8, 1), Vector2.ZERO, 0.4)
		"heavy":
			k.ball(Vector3(0, 0.5, -0.1), Vector3(0.88, 0.78, 0.92), MeshKit.MAIN, Vector3.ZERO, 7, 12)
			k.block(Vector3(0, 0.25, -0.3), Vector3(1.9, 0.9, 1.6), MeshKit.TRIM, Vector3.ZERO, Vector2(0.75, 0.7), Vector2.ZERO, 0.35)
	var ey := {"light": 0.68, "medium": 0.72, "heavy": 0.62}[f] as float
	var ez := -0.74 * s - (0.08 if f == "heavy" else 0.0)
	k.mirror = true
	if captain:
		k.block(Vector3(0.28 * s, ey, ez), Vector3(0.46 * s, 0.07, 0.12), MeshKit.GLOW, Vector3(0, 0, 14))
		k.block(Vector3(0.0, ey + 0.55, -0.05), Vector3(0.06, 0.5, 1.3), MeshKit.DARK, Vector3(8, 0, 0))
	else:
		k.ball(Vector3(0.27 * s, ey, ez), Vector3(0.15, 0.15, 0.08) * s, MeshKit.GLOW, Vector3.ZERO, 4, 8)
	return k


func _weapon(id: String, side: float, m: Node3D, w := 1.0) -> MeshKit:
	var k := MeshKit.new()
	# every arm hangs from a Doll shoulder: upper arm and elbow, then either a hand or a human weapon
	k.block(Vector3(side * 0.2, -0.65, 0), Vector3(0.72, 1.4, 0.72) * Vector3(w, 1, w), MeshKit.MAIN, Vector3.ZERO, Vector2(0.85, 1.0), Vector2.ZERO, 0.4)
	k.ball(Vector3(side * 0.25, -1.55, 0.05), Vector3(0.48, 0.48, 0.48) * w)
	var x := side * 0.25
	var y := -1.6
	var L := -3.6
	match id:
		"rattler":
			k.block(Vector3(x, y, -0.6), Vector3(0.95, 0.95, 2.2), MeshKit.MAIN)
			for a in 3:
				var o := Vector2.from_angle(TAU * a / 3.0) * 0.2
				k.tube(Vector3(x + o.x, y + o.y, -2.6), 0.12, 0.12, 2.0, MeshKit.METAL, Vector3(90, 0, 0), 6)
			k.tube(Vector3(x, y, -3.2), 0.36, 0.36, 0.25, MeshKit.DARK, Vector3(90, 0, 0))
			k.tube(Vector3(x + side * 0.65, y - 0.1, -0.4), 0.5, 0.5, 0.6, MeshKit.TRIM, Vector3(0, 0, 90))
		"breaker":
			k.block(Vector3(x, y, -0.5), Vector3(1.1, 1.05, 2.0), MeshKit.MAIN)
			k.tube(Vector3(x, y + 0.12, -2.2), 0.34, 0.46, 1.8, MeshKit.METAL, Vector3(-90, 0, 0), 8)
			k.block(Vector3(x, y - 0.45, -1.9), Vector3(0.7, 0.4, 1.0), MeshKit.TRIM)
			L = -3.1
		"longshot":
			k.block(Vector3(x, y, -0.4), Vector3(1.0, 1.2, 2.4), MeshKit.MAIN, Vector3.ZERO, Vector2(0.8, 0.9))
			k.block(Vector3(x, y + 0.28, -3.5), Vector3(0.26, 0.3, 4.6), MeshKit.METAL)
			k.block(Vector3(x, y - 0.2, -3.3), Vector3(0.26, 0.3, 4.2), MeshKit.METAL)
			k.block(Vector3(x, y + 0.04, -2.6), Vector3(0.12, 0.18, 2.4), MeshKit.GLOW)
			k.tube(Vector3(x, y + 0.85, -0.4), 0.2, 0.2, 1.3, MeshKit.TRIM, Vector3(90, 0, 0))
			k.block(Vector3(x, y - 0.05, 1.3), Vector3(0.7, 0.8, 1.2), MeshKit.DARK)
			L = -5.8
		"heat_edge":
			k.block(Vector3(x, y, -0.3), Vector3(0.8, 0.8, 1.7), MeshKit.MAIN)
			k.block(Vector3(x, y, -1.4), Vector3(1.2, 0.4, 0.4), MeshKit.TRIM)
			k.block(Vector3(x, y, -5.0), Vector3(0.2, 7.0, 1.0), MeshKit.METAL, Vector3(-90, 0, 0), Vector2(1, 0.45), Vector2(0, 0.2))
			k.block(Vector3(x, y - 0.46, -4.9), Vector3(0.14, 6.7, 0.17), MeshKit.GLOW, Vector3(-90, 0, 0), Vector2(1, 0.5), Vector2(0, 0.22))
			L = -5.4
		"needler":
			k.block(Vector3(x, y, -0.3), Vector3(0.6, 0.7, 1.7), MeshKit.MAIN, Vector3.ZERO, Vector2(0.7, 0.8))
			k.block(Vector3(x, y, -2.4), Vector3(0.42, 3.2, 0.42), MeshKit.PALE, Vector3(-90, 0, 0), Vector2(0.4, 0.4))
			for i in 4:
				k.block(Vector3(x, y + 0.5, 0.4 - i * 0.55), Vector3(0.12, 0.9, 0.3), MeshKit.TRIM, Vector3(40, 0, 0), Vector2(1, 0.2))
			L = -4.0
		"pile_driver":
			k.block(Vector3(x, y + 0.1, -0.4), Vector3(1.6, 1.5, 2.6), MeshKit.MAIN, Vector3.ZERO, Vector2(0.85, 0.9))
			k.tube(Vector3(x, y, -1.95), 0.72, 0.6, 0.6, MeshKit.METAL, Vector3(-90, 0, 0), 8)
			k.block(Vector3(x, y, -3.3), Vector3(0.95, 2.7, 0.95), MeshKit.PALE, Vector3(-90, 0, 0), Vector2(0.1, 0.1), Vector2.ZERO, 0.3)
			k.tube(Vector3(x, y + 0.2, 1.3), 0.45, 0.6, 0.7, MeshKit.DARK, Vector3(90, 0, 0))
			L = -4.4
		"light_arm", "medium_arm", "heavy_arm":
			k.block(Vector3(x, y, -0.75), Vector3(0.62 * w, 0.66 * w, 1.6), MeshKit.MAIN, Vector3.ZERO, Vector2(0.82, 0.82), Vector2.ZERO, 0.4)
			k.ball(Vector3(x, y, -1.62), Vector3(0.3, 0.3, 0.3) * w)
			k.block(Vector3(x, y - 0.05, -2.0), Vector3(0.62 * w, 0.58 * w, 0.6), MeshKit.TRIM, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.35)
			for f in 3:
				k.block(Vector3(x - side * 0.05, y + (0.14 - f * 0.18) * w, -2.45), Vector3(0.36 * w, 0.13 * w, 0.62), MeshKit.ALIEN, Vector3(-10, 0, 0))
			k.block(Vector3(x - side * 0.34 * w, y - 0.05, -2.15), Vector3(0.14 * w, 0.18 * w, 0.55), MeshKit.ALIEN, Vector3(0, side * 25, 0))
			L = -2.4
		"arc_lance":
			k.block(Vector3(x, y, -0.4), Vector3(0.95, 1.1, 2.3), MeshKit.MAIN, Vector3.ZERO, Vector2(0.75, 0.9))
			k.block(Vector3(x, y, -3.0), Vector3(0.5, 3.0, 0.5), MeshKit.TRIM, Vector3(-90, 0, 0), Vector2(0.6, 0.6))
			for a in 4:
				var an := TAU * a / 4.0 + PI / 4.0
				k.block(Vector3(x + cos(an) * 0.42, y + sin(an) * 0.42, -3.6), Vector3(0.16, 2.4, 0.16), MeshKit.PALE, Vector3(-90, 0, 0), Vector2(0.4, 0.4))
			k.tube(Vector3(x, y, -4.55), 0.2, 0.26, 0.35, MeshKit.GLOW, Vector3(-90, 0, 0), 8)
			L = -4.9
	m.position = Vector3(x, y, L)
	return k


## A carried weapon, gripped at the origin and pointing along -Z.
func _held(id: String, m: Node3D) -> MeshKit:
	var k := MeshKit.new()
	k.block(Vector3(0, -0.35, 0), Vector3(0.28, 1.0, 0.4), MeshKit.DARK, Vector3(-14, 0, 0))
	m.position = Vector3(0, 0.2, -4.0)
	match id:
		"farsight":
			k.block(Vector3(0, 0.25, -0.2), Vector3(0.55, 0.75, 3.4), MeshKit.MAIN)
			k.block(Vector3(0, 0.05, 2.0), Vector3(0.45, 0.95, 1.7), MeshKit.TRIM, Vector3.ZERO, Vector2(1, 0.8))
			k.tube(Vector3(0, 0.28, -4.6), 0.17, 0.13, 5.8, MeshKit.METAL, Vector3(-90, 0, 0), 8)
			k.block(Vector3(0, 0.28, -7.6), Vector3(0.42, 0.42, 0.8), MeshKit.DARK)
			k.tube(Vector3(0, 1.0, -0.5), 0.26, 0.26, 1.9, MeshKit.DARK, Vector3(90, 0, 0), 8)
			k.tube(Vector3(0, 1.0, -1.47), 0.22, 0.22, 0.08, MeshKit.GLOW, Vector3(90, 0, 0), 8)
			k.block(Vector3(0, -0.45, -1.1), Vector3(0.4, 0.9, 0.8), MeshKit.DARK)
			m.position = Vector3(0, 0.28, -8.1)
		"marshal":
			k.block(Vector3(0, 0.25, -0.5), Vector3(0.6, 0.75, 2.8), MeshKit.MAIN)
			k.block(Vector3(0, 0.1, 1.4), Vector3(0.42, 0.7, 1.1), MeshKit.DARK)
			k.tube(Vector3(0, 0.3, -2.8), 0.15, 0.15, 2.0, MeshKit.METAL, Vector3(90, 0, 0), 8)
			k.block(Vector3(0, -0.55, -0.9), Vector3(0.36, 1.2, 0.6), MeshKit.TRIM, Vector3(12, 0, 0))
			k.block(Vector3(0, 0.82, -0.5), Vector3(0.24, 0.3, 0.8), MeshKit.GLOW)
			m.position = Vector3(0, 0.3, -3.9)
		"thumper":
			k.tube(Vector3(0, 0.3, -1.9), 0.42, 0.42, 1.9, MeshKit.METAL, Vector3(90, 0, 0), 9)
			k.tube(Vector3(0, 0.2, -0.4), 0.75, 0.75, 1.1, MeshKit.MAIN, Vector3(90, 0, 0), 9)
			k.block(Vector3(0, 0.1, 1.0), Vector3(0.45, 0.8, 1.5), MeshKit.DARK)
			k.tube(Vector3(0, 0.3, -2.9), 0.5, 0.5, 0.25, MeshKit.TRIM, Vector3(90, 0, 0), 9)
			m.position = Vector3(0, 0.3, -3.1)
		"carver":
			k.tube(Vector3(0, 0, 0.3), 0.15, 0.15, 2.0, MeshKit.DARK, Vector3(90, 0, 0), 6)
			k.block(Vector3(0, 0, -0.8), Vector3(0.4, 1.9, 0.35), MeshKit.TRIM)
			k.block(Vector3(0, 0, -4.7), Vector3(0.2, 7.6, 1.0), MeshKit.PALE, Vector3(-90, 0, 0), Vector2(1, 0.5), Vector2(0, 0.18))
			k.block(Vector3(0, -0.46, -4.6), Vector3(0.14, 7.2, 0.15), MeshKit.GLOW, Vector3(-90, 0, 0), Vector2(1, 0.6), Vector2(0, 0.2))
			m.position = Vector3(0, 0, -8.3)
	return k


func _back(id: String, m: Node3D) -> MeshKit:
	var k := MeshKit.new()
	m.position = Vector3(0, 1.4, -0.4)
	match id:
		"swarm_pod":
			k.block(Vector3(0, 0.2, 0.3), Vector3(1.4, 0.7, 0.9), MeshKit.DARK)
			k.mirror = true
			k.block(Vector3(1.0, 1.2, 0.3), Vector3(1.3, 1.5, 1.9), MeshKit.MAIN, Vector3(12, 0, 0))
			for i in 4:
				k.tube(Vector3(0.72 + (i % 2) * 0.56, 1.05 + (i / 2) * 0.55, -0.62), 0.19, 0.19, 0.3, MeshKit.GLOW, Vector3(78, 0, 0), 6)
		"cooling_fins":
			k.block(Vector3(0, 0.3, 0.2), Vector3(1.2, 1.2, 0.6), MeshKit.DARK)
			k.mirror = true
			for i in 3:
				k.block(Vector3(0.6 + i * 0.5, 1.2 - i * 0.25, 0.7 + i * 0.1), Vector3(0.1, 2.6 - i * 0.4, 1.0), MeshKit.TRIM, Vector3(24, 0, -24 - i * 18), Vector2(1, 0.35))
				k.block(Vector3(0.62 + i * 0.5, 0.9 - i * 0.25, 0.55 + i * 0.1), Vector3(0.13, 1.1, 0.14), MeshKit.GLOW, Vector3(24, 0, -24 - i * 18))
		"hammer_mortar":
			k.block(Vector3(0, 0.3, 0.2), Vector3(1.9, 0.9, 1.7), MeshKit.DARK)
			k.tube(Vector3(0, 1.3, -0.1), 0.65, 0.85, 2.0, MeshKit.MAIN, Vector3(-24, 0, 0), 9)
			k.tube(Vector3(0, 2.2, -0.5), 0.72, 0.72, 0.25, MeshKit.GLOW, Vector3(-24, 0, 0), 9)
			m.position = Vector3(0, 2.6, -0.7)
	return k


func _build_legs(f: String) -> void:
	for i in spec.n:
		var sx := -1.0 if i % 2 == 0 else 1.0
		var sz := 1.0 if spec.n == 2 else (-1.0 if i < 2 else 1.0)
		var L := {"hip": Vector3(spec.hip.x * sx, 0, spec.hip.z * sz), "home": Vector3(spec.home.x * sx, 0, spec.home.z * sz),
			"foot": Vector3.ZERO, "from": Vector3.ZERO, "to": Vector3.ZERO, "t": 1.0, "dur": 0.3, "side": sx,
			"group": (i % 2) if spec.n == 2 else (0 if i == 0 or i == 3 else 1)}
		var bend: Vector3 = spec.bend
		L["bend"] = Vector3(bend.x * sx, bend.y, bend.z * sz if spec.n == 4 else bend.z).normalized()
		var th := MeshKit.new()
		var sh := MeshKit.new()
		var ft := MeshKit.new()
		var a: float = spec.a
		var b: float = spec.b
		var w: float = spec.w
		th.block(Vector3(0, -a * 0.48, 0), Vector3(0.95, a * 0.92, 1.05) * Vector3(w, 1, w), MeshKit.MAIN, Vector3.ZERO, Vector2(0.78, 0.8), Vector2.ZERO, 0.4)
		th.block(Vector3(0, -a * 0.45, -0.5 * w), Vector3(0.6 * w, a * 0.5, 0.12), MeshKit.TRIM)
		sh.ball(Vector3.ZERO, Vector3(0.5, 0.5, 0.5) * w)
		sh.block(Vector3(0, -b * 0.5, 0), Vector3(0.78, b * 0.9, 0.86) * Vector3(w, 1, w), MeshKit.MAIN, Vector3.ZERO, Vector2(1.18, 1.15), Vector2.ZERO, 0.4)
		sh.block(Vector3(0, -b * 0.35, -0.42 * w), Vector3(0.5 * w, b * 0.55, 0.12), MeshKit.TRIM)
		ft.ball(Vector3(0, 0.45, 0), Vector3(0.36, 0.36, 0.36) * w)
		ft.block(Vector3(0, 0.22, -0.35 * w), Vector3(1.0, 0.42, 2.1) * Vector3(w, 1, w), MeshKit.MAIN, Vector3.ZERO, Vector2(0.8, 0.75), Vector2(0, -0.1), 0.4)
		ft.block(Vector3(0, 0.12, -1.32 * w), Vector3(0.9 * w, 0.26, 0.4), MeshKit.ALIEN, Vector3.ZERO, Vector2(0.9, 0.9), Vector2.ZERO, 0.4)
		L["th"] = _mesh(self, th, "legs")
		L["sh"] = _mesh(self, sh, "legs")
		L["ft"] = _mesh(self, ft, "legs")
		for n in [L.th, L.sh, L.ft]:
			n.top_level = true
		legs.append(L)
	plant()


## Put every foot at its resting place at once (spawn, hangar).
func plant() -> void:
	if not is_inside_tree():
		return
	for L in legs:
		L.foot = _ground(global_transform * (L.home as Vector3))
		L.t = 1.0


func _ground(p: Vector3) -> Vector3:
	if not live:
		return Vector3(p.x, global_position.y, p.z)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p + Vector3.DOWN * 9.0, 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return h.position if h else Vector3(p.x, global_position.y, p.z)


## Advance the walk cycle and pose. Call once per physics tick.
func pose(dt: float) -> void:
	var flat := Vector3(velocity.x, 0, velocity.z)
	var speed := flat.length()
	_dip = move_toward(_dip, 0.0, dt * 3.5)
	var breathe := sin(Time.get_ticks_msec() * 0.0016 + get_instance_id() % 7) * 0.05
	var h: float = spec.ride * (1.0 - 0.60 * down) - crouch * 0.7 - _dip + breathe
	if ragged:
		h -= 0.5
	hip.position.y = lerpf(hip.position.y, h, 1.0 - exp(-dt * 14.0))
	var pitch_down := down * 0.45
	hip.rotation = Vector3(lerp_angle(hip.rotation.x, lean.y - pitch_down, dt * 8.0), 0, lerp_angle(hip.rotation.z, lean.x + down * 0.22, dt * 8.0))
	torso.rotation.y = torso_yaw
	head.rotation.x = clampf(torso_pitch, -0.6, 0.6)
	for s in arm:
		_pose_arm(s, dt)

	var stepping := [false, false]
	for L in legs:
		if L.t < 1.0:
			stepping[L.group] = true
	var dur: float = clampf(0.46 - speed * 0.013, 0.15, 0.46) * (0.8 + spec.ride * 0.04)
	var reach: float = 0.45 + speed * 0.075
	for L in legs:
		var home: Vector3 = global_transform * (L.home as Vector3)
		if airborne:
			var tuck: Vector3 = home + Vector3.UP * (0.4 + 0.3 * L.side) - flat * 0.03
			tuck.y = maxf(tuck.y, hip.global_position.y - (spec.a + spec.b) * 0.93)
			L.foot = (L.foot as Vector3).lerp(tuck, 1.0 - exp(-dt * 12.0))
			L.t = 1.0
		elif skating or down > 0.5:
			L.foot = (L.foot as Vector3).lerp(_ground(home), 1.0 - exp(-dt * 22.0))
			L.t = 1.0
		elif L.t < 1.0:
			L.t = minf(1.0, L.t + dt / L.dur)
			var land := _ground(home + flat * L.dur * 0.55 * (1.0 - L.t) + flat * dur * 0.30) if live else home
			var k: float = smoothstep(0.0, 1.0, L.t)
			L.foot = (L.from as Vector3).lerp(land, k) + Vector3.UP * sin(L.t * PI) * spec.lift * clampf(0.5 + speed * 0.05, 0.5, 1.2)
			if L.t >= 1.0:
				_dip = maxf(_dip, 0.10 + speed * 0.006)
				footfall.emit(L.foot, clampf(speed / 18.0, 0.25, 1.0))
		else:
			var d: float = Vector2(home.x - L.foot.x, home.z - L.foot.z).length()
			if d > reach and not stepping[1 - L.group]:
				L.from = L.foot
				L.t = 0.0
				L.dur = dur
				stepping[L.group] = true
			elif d > spec.a + spec.b:
				L.foot = _ground(home)
		_solve(L)


func _solve(L: Dictionary) -> void:
	var a: float = spec.a
	var b: float = spec.b
	var H: Vector3 = hip.global_transform * (L.hip as Vector3)
	var T: Vector3 = L.foot + Vector3.UP * 0.35
	var d := T - H
	var len := clampf(d.length(), absf(a - b) + 0.05, (a + b) * 0.995)
	var dir := d.normalized()
	var pole: Vector3 = global_transform.basis * (L.bend as Vector3)
	pole = (pole - dir * pole.dot(dir)).normalized()
	var ca := (a * a + len * len - b * b) / (2.0 * a * len)
	var knee := H + dir * a * ca + pole * a * sqrt(maxf(0.0, 1.0 - ca * ca))
	var ankle := H + dir * len
	var fwd := -global_transform.basis.z
	L.th.global_transform = _bone(H, knee, fwd)
	L.sh.global_transform = _bone(knee, ankle, fwd)
	L.ft.global_transform = Transform3D(global_transform.basis.orthonormalized(), ankle - Vector3.UP * 0.35)


func _bone(from: Vector3, to: Vector3, fwd: Vector3) -> Transform3D:
	var y := (from - to).normalized()
	var x := fwd.cross(y)
	x = x.normalized() if x.length_squared() > 1e-4 else Vector3.RIGHT
	return Transform3D(Basis(-x, y, (-x).cross(y)), from)


func _pose_arm(s: String, dt: float) -> void:
	var n: Node3D = arm[s]
	var side := -1.0 if s == "arm_l" else 1.0
	kick[s] = move_toward(kick[s], 0.0, dt * 5.0)
	var base: Vector3 = MOUNTS[fam_body].arm
	var rx := torso_pitch
	var ry := 0.0
	var off := Vector3(0, 0, kick[s] * 0.7)
	var sword: bool = mel_mode == 2 and hand_slot != "" and kinds.get(hand_slot, "") == "melee"
	var fists: bool = mel_mode == 2 and not sword and kinds[s] == "melee"
	var want := Vector3.ZERO
	if sword:
		# both hands on the hilt: guard, wind-up and cut all come from the stance
		want = _swing(atk_dir, guard)
		off.x = -side * base.x * 0.35
		off.z = -0.5
	elif fists:
		want = Vector3(-side * 0.12, 0.3 + (0.35 if guard == int(side) else 0.0) + (0.3 if guard == 0 else 0.0), -0.94)
		if mel_open > 0.0:
			want = Vector3(side * 0.3, 0.9, 0.25)
		elif atk_slot == s and atk_p >= 0.0:
			if atk_dir == 0:
				want = _swing(0, 0)
			else:
				want = Vector3(-side * 0.1, 0.12, -1.0)
				off.z = 1.3 * smoothstep(0.0, 1.0, atk_p / 0.75) if atk_p < 0.82 else lerpf(1.3, -2.6, smoothstep(0.82, 1.0, atk_p))
		elif atk_slot == s and rec > 0.0:
			off.z = -2.6 * clampf(rec / 0.35, 0.0, 1.0)
	elif kinds[s] == "melee":
		# a blade beside a gun: held out along the aim, cuts from its own side
		if atk_slot == s and (atk_p >= 0.0 or rec > 0.0) or mel_open > 0.0:
			want = _swing(atk_dir, int(side))
		else:
			rx = torso_pitch
			ry = side * atan(base.x / aim_range)
	elif kinds[s] == "hand":
		ry = side * 0.55 if hand_slot != s else 0.0      # the free hand reaches across to steady the weapon
	elif s == hand_slot:
		ry = side * atan(base.x / aim_range)
	if want != Vector3.ZERO:
		var cur: Vector3 = _aim.get(s, want)
		cur = cur.lerp(want.normalized(), 1.0 - exp(-dt * 20.0)).normalized()
		_aim[s] = cur
		rx = asin(clampf(cur.y, -1.0, 1.0)) + torso_pitch * 0.4
		ry = atan2(-cur.x, -cur.z)
	else:
		_aim.erase(s)
	if s == hand_slot:
		rx -= (1.0 - smoothstep(0.0, 1.0, raise_held)) * 1.1
	n.rotation = Vector3(rx, ry, 0)
	n.position = Vector3(base.x * side, base.y, base.z) + off


## Where a melee weapon points: the guard, then the wind-up drawn back to the attack's side,
## a short held moment, the cut across, and the recovery back into guard.
func _swing(dir: int, gd: int) -> Vector3:
	if mel_open > 0.0:
		return Vector3(0.15, 0.95, 0.35)
	var g: Vector3 = G_POSE[gd]
	if atk_p >= 0.0:
		_last_dir = dir
		var w: Vector3 = W_POSE[dir]
		var e: Vector3 = S_POSE[dir]
		if atk_p < 0.7:
			return g.lerp(w, smoothstep(0.0, 1.0, atk_p / 0.7))
		if atk_p < 0.86:
			return w
		return w.lerp(e, smoothstep(0.86, 1.0, atk_p))
	if rec > 0.0:
		return g.lerp(S_POSE[_last_dir], clampf(rec / 0.35, 0.0, 1.0))
	return g


func set_hurt(comp: String, amount: float) -> void:
	mats[comp].set_shader_parameter("hurt", amount)


func flash(comp: String, v: float) -> void:
	mats[comp].set_shader_parameter("flash", v)


func break_part(comp: String) -> void:
	if comp == "legs":
		ragged = true
		return
	for n in comp_nodes[comp]:
		if n is Area3D:
			n.collision_layer = 0
		else:
			n.visible = false


func kill_glow() -> void:
	for c in mats:
		mats[c].set_shader_parameter("glow_power", 0.0)
