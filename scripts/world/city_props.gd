class_name CityProps
extends RefCounted
## Street furniture and vehicles at true size. A machine is about 9 metres tall; a car is 1.5.

const PAL := {
	"car0": ["#8f5a44", "#1f2732"], "car1": ["#a8a294", "#1f2732"], "car2": ["#55687a", "#1f2732"], "car3": ["#9c7f45", "#1f2732"],
}

## Distance at which small things stop being drawn, in metres.
const SEEN := {"bench": 190.0, "hedge": 260.0, "signal": 260.0, "lamp": 330.0, "husk": 600.0, "car0": 330.0, "car1": 330.0, "car2": 330.0, "car3": 330.0}

static var _mesh := {}
static var _mat := {}


static func material(kind: String) -> ShaderMaterial:
	if not _mat.has(kind):
		var p: Array = ["#7d8791", "#c94f36", "#262d38", "#ffdf9a", "#e6e0d0", "#98a1ab"]
		if kind.begins_with("car"):
			p[0] = PAL[kind][0]; p[1] = PAL[kind][0]
		elif kind == "husk":
			p = MechModel.DOLL_PAINT.duplicate()
			p[0] = "#6d8576"; p[3] = "#1c2420"
		elif kind == "tree":
			p = ["#6d9c4c", "#86b35c", "#6a4a35", "#ffffff", "#e6e0d0", "#98a1ab"]
		elif kind == "pine":
			p = ["#3f6e4b", "#4f8156", "#5a4030", "#ffffff", "#e6e0d0", "#98a1ab"]
		elif kind == "house":
			p = ["#e4d6bd", "#a5533f", "#3a4350", "#ffe3a3", "#f0eadb", "#8b7f74"]
		elif kind == "house2":
			p = ["#b9c7c9", "#55606e", "#3a4350", "#ffe3a3", "#f0eadb", "#8b7f74"]
		_mat[kind] = MeshKit.material(p)
		if kind in ["tree", "pine"]:
			_mat[kind].next_pass.set_shader_parameter("width", 0.03)
	return _mat[kind]


static func mesh(kind: String) -> ArrayMesh:
	if _mesh.has(kind):
		return _mesh[kind]
	var k := MeshKit.new()
	match kind:
		"car0", "car1", "car2", "car3":
			k.block(Vector3(0, 0.62, 0), Vector3(1.8, 0.6, 4.4), MeshKit.MAIN, Vector3.ZERO, Vector2(0.96, 0.98))
			k.block(Vector3(0, 1.16, 0.2), Vector3(1.6, 0.55, 2.3), MeshKit.DARK, Vector3.ZERO, Vector2(0.82, 0.74))
			k.block(Vector3(0, 1.45, 0.2), Vector3(1.3, 0.08, 1.6), MeshKit.MAIN)
			k.block(Vector3(0, 0.68, -2.2), Vector3(1.5, 0.16, 0.08), MeshKit.GLOW)
			k.mirror = true
			for z: float in [-1.4, 1.4]:
				k.tube(Vector3(0.82, 0.34, z), 0.34, 0.34, 0.26, MeshKit.DARK, Vector3(0, 0, 90), 8)
		"husk":
			# a Doll that came down years ago and never got up: lying face down, overgrown
			k.ball(Vector3(0, 1.6, -6.2), Vector3(0.8, 0.95, 0.9), MeshKit.MAIN, Vector3(-80, 0, 0))
			k.block(Vector3(0, 1.4, -2.6), Vector3(2.7, 1.9, 3.0), MeshKit.MAIN, Vector3(0, 0, 4), Vector2(1, 0.8), Vector2.ZERO, 0.34)
			k.tube(Vector3(0, 1.1, 0), 0.7, 0.75, 1.6, MeshKit.ALIEN, Vector3(90, 0, 0), 8)
			k.block(Vector3(0, 1.0, 1.4), Vector3(1.9, 1.0, 1.4), MeshKit.MAIN)
			k.ball(Vector3(-2.0, 1.8, -3.6), Vector3(0.7, 0.7, 0.7))
			k.block(Vector3(-3.6, 0.7, -5.0), Vector3(0.7, 0.7, 3.4), MeshKit.MAIN, Vector3(0, 40, 0))
			k.block(Vector3(2.4, 0.6, -1.2), Vector3(0.7, 0.6, 3.6), MeshKit.MAIN, Vector3(0, -20, 0))
			k.mirror = true
			k.block(Vector3(1.2, 0.8, 4.2), Vector3(0.9, 0.85, 5.0), MeshKit.MAIN, Vector3(0, 8, 0))
			k.ball(Vector3(1.3, 0.6, 7.2), Vector3(0.6, 0.5, 0.9))
		"bus":
			k.block(Vector3(0, 1.75, 0), Vector3(2.5, 2.7, 11.5), MeshKit.TRIM, Vector3.ZERO, Vector2(0.96, 0.99), Vector2.ZERO, 0.12)
			k.block(Vector3(0, 2.05, 0), Vector3(2.56, 0.9, 10.6), MeshKit.DARK)
			k.mirror = true
			for z: float in [-3.8, 3.4]:
				k.tube(Vector3(1.12, 0.5, z), 0.5, 0.5, 0.3, MeshKit.DARK, Vector3(0, 0, 90), 8)
		"truck":
			k.block(Vector3(0, 1.6, -4.0), Vector3(2.4, 2.6, 2.2), MeshKit.TRIM, Vector3.ZERO, Vector2(0.94, 0.8))
			k.block(Vector3(0, 2.0, -5.0), Vector3(2.1, 0.8, 0.3), MeshKit.DARK)
			k.block(Vector3(0, 2.2, 1.2), Vector3(2.5, 2.9, 7.8), MeshKit.PALE, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.05)
			k.mirror = true
			for z: float in [-3.9, 2.4, 3.8]:
				k.tube(Vector3(1.05, 0.5, z), 0.5, 0.5, 0.35, MeshKit.DARK, Vector3(0, 0, 90), 8)
		"container":
			k.block(Vector3(0, 1.3, 0), Vector3(2.44, 2.6, 6.1), MeshKit.TRIM, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.04)
			for i in 5:
				k.block(Vector3(0, 1.3, -2.4 + i * 1.2), Vector3(2.52, 2.3, 0.12), MeshKit.DARK)
		"lamp":
			k.tube(Vector3(0, 4.0, 0), 0.12, 0.08, 8.0, MeshKit.DARK, Vector3.ZERO, 6)
			k.block(Vector3(0, 7.95, -1.0), Vector3(0.14, 2.1, 0.14), MeshKit.DARK, Vector3(90, 0, 0))
			k.block(Vector3(0, 7.86, -1.9), Vector3(0.34, 0.14, 0.8), MeshKit.GLOW)
		"signal":
			k.tube(Vector3(0, 2.6, 0), 0.11, 0.09, 5.2, MeshKit.DARK, Vector3.ZERO, 6)
			k.block(Vector3(0, 5.1, -2.0), Vector3(0.12, 4.0, 0.12), MeshKit.DARK, Vector3(90, 0, 0))
			k.block(Vector3(0, 4.7, -3.7), Vector3(0.4, 1.1, 0.35), MeshKit.DARK)
			k.block(Vector3(0, 5.0, -3.9), Vector3(0.22, 0.22, 0.1), MeshKit.TRIM)
		"tree":
			k.tube(Vector3(0, 1.6, 0), 0.24, 0.16, 3.4, MeshKit.DARK, Vector3.ZERO, 6)
			k.block(Vector3(0, 4.4, 0), Vector3(4.0, 3.2, 3.8), MeshKit.MAIN, Vector3(4, 20, 3), Vector2(0.72, 0.72), Vector2.ZERO, 0.32)
			k.block(Vector3(0.5, 6.2, 0.3), Vector3(2.9, 2.0, 2.8), MeshKit.TRIM, Vector3(-6, 50, 5), Vector2(0.55, 0.55), Vector2.ZERO, 0.32)
		"pine":
			k.tube(Vector3(0, 1.4, 0), 0.32, 0.24, 3.0, MeshKit.DARK, Vector3.ZERO, 6)
			for i in 4:
				k.tube(Vector3(0, 3.8 + i * 2.5, 0), 2.9 - i * 0.6, 0.35, 3.9, [MeshKit.MAIN, MeshKit.TRIM][i % 2], Vector3(0, i * 25, 0), 7)
		"house", "house2":
			k.block(Vector3(0, 1.9, 0), Vector3(9.0, 3.8, 7.0), MeshKit.MAIN, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.02)
			k.block(Vector3(0, 5.0, 0), Vector3(9.8, 2.6, 8.0), MeshKit.TRIM, Vector3.ZERO, Vector2(0.94, 0.06), Vector2.ZERO, 0.02)
			k.block(Vector3(2.8, 6.0, 1.4), Vector3(0.8, 2.4, 0.8), MeshKit.METAL)
			k.block(Vector3(-0.6, 1.1, -3.52), Vector3(1.0, 2.1, 0.1), MeshKit.DARK)
			for x: float in [-3.0, 2.0, 3.4]:
				k.block(Vector3(x, 1.9, -3.52), Vector3(1.1, 1.2, 0.08), MeshKit.GLOW)
				k.block(Vector3(x, 1.9, 3.52), Vector3(1.1, 1.2, 0.08), MeshKit.DARK)
		"bench":
			k.block(Vector3(0, 0.45, 0), Vector3(1.8, 0.1, 0.5), MeshKit.METAL)
			k.block(Vector3(0, 0.8, 0.24), Vector3(1.8, 0.5, 0.08), MeshKit.METAL)
		"hedge":
			k.block(Vector3(0, 0.55, 0), Vector3(7.0, 1.1, 0.8), MeshKit.MAIN)
		"silo":
			k.tube(Vector3(0, 7, 0), 2.8, 2.8, 14, MeshKit.METAL, Vector3.ZERO, 12)
			k.tube(Vector3(0, 14.8, 0), 2.9, 0.4, 1.8, MeshKit.TRIM, Vector3.ZERO, 12)
		"pylon":
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					k.block(Vector3(sx * 1.6, 12, sz * 1.6), Vector3(0.28, 24.4, 0.28), MeshKit.METAL, Vector3(sz * -5.5, 0, sx * 5.5))
			for y: float in [19.0, 23.0]:
				k.block(Vector3(0, y, 0), Vector3(11, 0.4, 0.5), MeshKit.METAL)
			for y: float in [5.0, 10.0, 15.0]:
				k.block(Vector3(0, y, 0), Vector3(3.6 - y * 0.12, 0.2, 3.6 - y * 0.12), MeshKit.METAL)
	_mesh[kind] = k.commit()
	return _mesh[kind]


## How something gives way: "flat" under a foot, "fall" over, or "" for things that stay.
static func gives(kind: String) -> String:
	if kind in ["lamp", "signal", "tree", "pine", "pylon"]:
		return "fall"
	return "flat"
