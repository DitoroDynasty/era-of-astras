class_name Biomes
extends RefCounted
## Everything that makes one region differ from another. Add a biome by adding an entry here
## and giving it a weight in WorldGen.weights().

const ORDER := ["dunes", "salt", "rust", "glass"]

const DB := {
	"dunes": {"name": "Ash Dunes", "flat": "#dcbd8e", "cliff": "#b9694a", "amp": 11.0, "mesa": 1.0, "wild": ["medium", "medium", "light"],
		"props": {"pillar": 2.2, "boulder": 3.0, "shard": 0.35}, "pal": ["#b9694a", "#cf8a5e", "#7d4238", "#7dffcf", "#e8d5b0", "#9a8f8a"]},
	"salt": {"name": "Salt Flats", "flat": "#c3c9c0", "cliff": "#7f979c", "amp": 3.5, "mesa": 0.3, "wild": ["heavy", "medium", "medium"],
		"props": {"slab": 1.5, "rib": 0.8, "boulder": 0.8}, "pal": ["#8fa7ab", "#b8c6c2", "#4c5f66", "#ffdf9a", "#e6e0cf", "#9fb0b0"]},
	"rust": {"name": "Dead Wood", "flat": "#8b8a62", "cliff": "#6b5240", "amp": 15.0, "mesa": 0.8, "wild": ["medium", "heavy", "light"],
		"props": {"tree": 5.0, "boulder": 1.6}, "pal": ["#7a4a36", "#b5673c", "#3f332f", "#ffd45a", "#c9b58a", "#8a7b70"]},
	"glass": {"name": "Glass Fields", "flat": "#a093bd", "cliff": "#57508c", "amp": 8.0, "mesa": 0.7, "wild": ["light", "light", "medium"],
		"props": {"shard": 4.0, "pillar": 0.5, "slab": 0.6}, "pal": ["#6f65ad", "#9a8fd0", "#3a3466", "#8dffe6", "#e2dcf5", "#8a86a8"]},
}

## kind -> collision box [size, offset]
const SOLID := {
	"pillar": [Vector3(5.5, 16, 5.5), Vector3(0, 7, 0)], "boulder": [Vector3(4, 3.4, 4), Vector3(0, 1.2, 0)],
	"shard": [Vector3(2.6, 9, 2.6), Vector3(0.5, 4, 0)], "slab": [Vector3(9, 5.6, 2.4), Vector3(0, 2.4, 0)],
	"rib": [Vector3(2.6, 14, 2.4), Vector3(0, 6, 0)], "tree": [Vector3(1.8, 14, 1.8), Vector3(0, 6, 0)],
	"wall": [Vector3(13, 6.4, 2.4), Vector3(0, 2.8, 0)],
}

static var _mesh := {}
static var _mat := {}


static func material(b: String) -> ShaderMaterial:
	if not _mat.has(b):
		_mat[b] = MeshKit.material(DB[b].pal)
	return _mat[b]


static func mesh(kind: String) -> ArrayMesh:
	if _mesh.has(kind):
		return _mesh[kind]
	var k := MeshKit.new()
	match kind:
		"pillar":
			k.block(Vector3(0, 3, 0), Vector3(7, 8, 6.4), MeshKit.MAIN, Vector3(0, 0, 2), Vector2(0.8, 0.8))
			k.block(Vector3(0.3, 9, 0), Vector3(6.4, 5, 5.8), MeshKit.TRIM, Vector3(0, 25, -3), Vector2(0.85, 0.85))
			k.block(Vector3(-0.2, 13.4, 0), Vector3(7.2, 4, 6.6), MeshKit.MAIN, Vector3(0, 48, 3), Vector2(0.7, 0.7))
		"boulder":
			k.block(Vector3(0, 1.1, 0), Vector3(4.6, 3.2, 4.2), MeshKit.TRIM, Vector3(8, 0, -6), Vector2(0.6, 0.65), Vector2.ZERO, 0.3)
			k.block(Vector3(2.0, 0.6, 1.2), Vector3(2.4, 1.8, 2.2), MeshKit.MAIN, Vector3(0, 30, 9), Vector2(0.6, 0.6), Vector2.ZERO, 0.3)
		"shard":
			k.block(Vector3(0.6, 4.4, 0), Vector3(2.4, 11, 1.8), MeshKit.GLOW, Vector3(4, 0, -12), Vector2(0.12, 0.2), Vector2.ZERO, 0.3)
			k.block(Vector3(-1.4, 2.4, 0.6), Vector3(1.6, 6, 1.3), MeshKit.MAIN, Vector3(-8, 0, 20), Vector2(0.1, 0.2), Vector2.ZERO, 0.3)
			k.block(Vector3(0.2, 1.8, -1.6), Vector3(1.3, 4.6, 1.2), MeshKit.TRIM, Vector3(-24, 0, 4), Vector2(0.1, 0.2), Vector2.ZERO, 0.3)
		"slab":
			k.block(Vector3(0, 2.2, 0), Vector3(9, 6, 2.6), MeshKit.TRIM, Vector3(-9, 0, 5), Vector2(0.8, 0.6))
			k.block(Vector3(3.4, 0.9, 2.4), Vector3(5, 2.8, 2.0), MeshKit.MAIN, Vector3(16, 12, -8), Vector2(0.8, 0.6))
		"rib":
			k.block(Vector3(0, 5, 0), Vector3(2.4, 12, 2.0), MeshKit.PALE, Vector3(0, 0, -10), Vector2(0.8, 0.8))
			k.block(Vector3(3.6, 13, 0), Vector3(1.9, 9, 1.6), MeshKit.PALE, Vector3(0, 0, -52), Vector2(0.35, 0.5))
		"tree":
			# iron trees: girder trunks with plate leaves
			k.block(Vector3(0, 6, 0), Vector3(1.5, 13, 1.5), MeshKit.DARK, Vector3(3, 0, 2), Vector2(0.55, 0.55))
			for i in 3:
				var a := i * 2.2
				k.block(Vector3(cos(a) * 1.8, 8.4 + i * 1.6, sin(a) * 1.8), Vector3(0.5, 4.2, 0.5), MeshKit.DARK, Vector3(rad_to_deg(sin(a)) * 0.9, 0, -rad_to_deg(cos(a)) * 0.9), Vector2(0.5, 0.5))
				k.block(Vector3(cos(a) * 3.0, 10.6 + i * 1.9, sin(a) * 3.0), Vector3(5.6 - i * 0.7, 1.1, 4.8 - i * 0.6), [MeshKit.TRIM, MeshKit.MAIN][i % 2], Vector3(sin(a) * 12, i * 40, -cos(a) * 12), Vector2(0.7, 0.7), Vector2.ZERO, 0.3)
			k.block(Vector3(0, 15.6, 0), Vector3(4.4, 1.6, 4.0), MeshKit.TRIM, Vector3(0, 20, 4), Vector2(0.5, 0.5), Vector2.ZERO, 0.3)
		"wall":
			k.block(Vector3(0, 2.6, 0), Vector3(13, 6.4, 2.6), MeshKit.MAIN, Vector3.ZERO, Vector2(0.96, 0.7))
			k.block(Vector3(0, 5.3, 0), Vector3(12.6, 0.5, 2.3), MeshKit.TRIM)
	_mesh[kind] = k.commit()
	return _mesh[kind]


## Adds a set of props [kind, Transform3D, biome] under `body`, batched by kind.
static func place(body: StaticBody3D, props: Array, solid: bool) -> void:
	var sets := {}
	for p: Array in props:
		sets.get_or_add([p[0], p[2]], []).append(p[1])
		if solid and p[1].basis.get_scale().x > 0.7:
			var s: float = p[1].basis.get_scale().x
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = SOLID[p[0]][0] * s
			cs.shape = bx
			cs.transform = Transform3D(p[1].basis.orthonormalized(), p[1] * SOLID[p[0]][1])
			body.add_child(cs)
	for key: Array in sets:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh(key[0])
		mm.instance_count = sets[key].size()
		for i in sets[key].size():
			mm.set_instance_transform(i, sets[key][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = material(key[1])
		body.add_child(mi)
