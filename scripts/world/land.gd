class_name Land
extends RefCounted
## Triangle collector for ground: crisp faceted cliffs, smooth flats, biome colour per vertex.
## COLOR is the flat-ground colour, UV and UV2.x carry the cliff colour.

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var u := PackedVector2Array()
var w := PackedVector2Array()
var solid := 0


func _put(p: Vector3, nor: Vector3, a: Color, b: Color) -> void:
	v.append(p)
	n.append(nor)
	c.append(a)
	u.append(Vector2(b.r, b.g))
	w.append(Vector2(b.b, 0))


## ia, ib, ic index the height grid `hs`, whose rows are `row` long and points `cell` apart.
func tri(pa: Vector3, pb: Vector3, pc: Vector3, ia: int, ib: int, ic: int, hs: PackedFloat32Array, fl: PackedColorArray, cl: PackedColorArray, row: int, cell: float) -> void:
	var f := (pc - pa).cross(pb - pa).normalized()
	for q: Array in [[pa, ia], [pb, ib], [pc, ic]]:
		var i: int = q[1]
		var nor := f
		if f.y >= 0.8:
			nor = Vector3(hs[i - 1] - hs[i + 1], 2.0 * cell, hs[i - row] - hs[i + row]).normalized()
		_put(q[0], nor, fl[i], cl[i])


func skirt(a: Vector3, b: Vector3, ca: Color, cb: Color) -> void:
	var d := Vector3.DOWN * 9.0
	for p: Vector3 in [a, b, b + d, a, b + d, a + d]:
		_put(p, Vector3.UP, ca, cb)


func add_to(body: Node3D, mat: Material, collide: bool) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_TEX_UV2] = w
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(v.slice(0, solid if solid > 0 else v.size()))
		cs.shape = shape
		body.add_child(cs)
