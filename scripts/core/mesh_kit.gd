class_name MeshKit
extends RefCounted
## Builds hard-surface shapes in code and merges them into one mesh per part.
## Every vertex stores a palette slot (UV.x) and a smooth normal (COLOR) for the ink outline.

## ALIEN is the green Doll metal: it shows through on every Astra, whatever its paint.
enum { MAIN, TRIM, DARK, GLOW, PALE, METAL, ALIEN }
const ALIEN_GREEN := "#6a9078"

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()
## Applied to every shape that is added. Set mirror_x to build a mirrored copy of each shape.
var xf := Transform3D.IDENTITY
var mirror := false


static func rot(x := 0.0, y := 0.0, z := 0.0) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(x), deg_to_rad(y), deg_to_rad(z)))


## Chamfered block. taper scales the top face, shift slides it. The long axis is Y.
func block(pos: Vector3, size: Vector3, mat := MAIN, r := Vector3.ZERO, taper := Vector2.ONE, shift := Vector2.ZERO, cut := 0.18) -> MeshKit:
	var c := minf(size.x, size.z) * cut
	var bev := minf(size.y * 0.4, c * 0.7)
	var rings: Array[PackedVector3Array] = []
	for k in 4:
		var y: float = [-size.y * 0.5, -size.y * 0.5 + bev, size.y * 0.5 - bev, size.y * 0.5][k]
		var t := (y / size.y) + 0.5
		var inset: float = bev if (k == 0 or k == 3) else 0.0
		var hx := maxf(0.01, size.x * 0.5 * lerpf(1.0, taper.x, t) - inset)
		var hz := maxf(0.01, size.z * 0.5 * lerpf(1.0, taper.y, t) - inset)
		var cc := minf(c, minf(hx, hz) * 0.7)
		var o := Vector3(shift.x * t, y, shift.y * t)
		var ring := PackedVector3Array()
		for p in [Vector2(hx - cc, -hz), Vector2(hx, -hz + cc), Vector2(hx, hz - cc), Vector2(hx - cc, hz), Vector2(-hx + cc, hz), Vector2(-hx, hz - cc), Vector2(-hx, -hz + cc), Vector2(-hx + cc, -hz)]:
			ring.append(o + Vector3(p.x, 0, p.y))
		rings.append(ring)
	_loft(rings, Transform3D(rot(r.x, r.y, r.z), pos), mat)
	return self


## Ellipsoid, for ball joints and doll heads.
func ball(pos: Vector3, radii: Vector3, mat := ALIEN, r := Vector3.ZERO, rings := 6, sides := 10) -> MeshKit:
	var all: Array[PackedVector3Array] = []
	for k in rings + 1:
		var a := PI * (float(k) / rings - 0.5)
		var ring := PackedVector3Array()
		var rad := maxf(0.02, cos(a))
		for i in sides:
			var b := -TAU * i / sides
			ring.append(Vector3(cos(b) * rad * radii.x, sin(a) * radii.y, sin(b) * rad * radii.z))
		all.append(ring)
	_loft(all, Transform3D(rot(r.x, r.y, r.z), pos), mat)
	return self


## Cylinder or cone along Y.
func tube(pos: Vector3, r0: float, r1: float, h: float, mat := METAL, r := Vector3.ZERO, sides := 10) -> MeshKit:
	var rings: Array[PackedVector3Array] = []
	for k in 2:
		var ring := PackedVector3Array()
		var rad := maxf(0.005, r0 if k == 0 else r1)
		for i in sides:
			var a := -TAU * i / sides
			ring.append(Vector3(cos(a) * rad, (k - 0.5) * h, sin(a) * rad))
		rings.append(ring)
	# keep the winding identical to block()
	for ring in rings:
		ring.reverse()
	_loft(rings, Transform3D(rot(r.x, r.y, r.z), pos), mat)
	return self


func _loft(rings: Array[PackedVector3Array], t: Transform3D, mat: int) -> void:
	_loft_one(rings, xf * t, mat, false)
	if mirror:
		_loft_one(rings, xf * t, mat, true)


func _loft_one(rings: Array[PackedVector3Array], t: Transform3D, mat: int, flip: bool) -> void:
	var pts: Array[PackedVector3Array] = []
	var mid := Vector3.ZERO
	var cnt := 0
	for ring in rings:
		var o := PackedVector3Array()
		for p in ring:
			var q := t * p
			if flip:
				q.x = -q.x
			o.append(q)
			mid += q
			cnt += 1
		pts.append(o)
	mid /= cnt
	var m := pts[0].size()
	for k in pts.size() - 1:
		for i in m:
			var j := (i + 1) % m
			_quad(pts[k][i], pts[k][j], pts[k + 1][j], pts[k + 1][i], mid, mat)
	for i in range(1, m - 1):
		_tri(pts[0][0], pts[0][i], pts[0][i + 1], mid, mat)
		var e := pts.size() - 1
		_tri(pts[e][0], pts[e][i], pts[e][i + 1], mid, mat)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, mid: Vector3, mat: int) -> void:
	_tri(a, b, c, mid, mat)
	_tri(a, c, d, mid, mat)


## Shapes are convex, so facing is decided by the centre rather than by input winding.
func _tri(a: Vector3, b: Vector3, c: Vector3, mid: Vector3, mat: int) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if n.dot((a + b + c) / 3.0 - mid) < 0.0:
		n = -n
		var s := b
		b = c
		c = s
	for p: Vector3 in [a, c, b]: # Godot front faces are clockwise
		_v.append(p)
		_n.append(n)
		var sn := (p - mid).normalized() * 0.6 + n * 0.4
		sn = sn.normalized()
		_c.append(Color(sn.x * 0.5 + 0.5, sn.y * 0.5 + 0.5, sn.z * 0.5 + 0.5))
		_u.append(Vector2(mat, 0))


func commit() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_COLOR] = _c
	arr[Mesh.ARRAY_TEX_UV] = _u
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


static func material(palette: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/toon.gdshader")
	var p := palette.duplicate()
	while p.size() < 6:
		p.append(Color("#8b95a1"))
	if p.size() < 7:
		p.append(Color(ALIEN_GREEN))
	var cols := PackedColorArray(p)
	m.set_shader_parameter("pal", cols)
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/outline.gdshader")
	m.next_pass = ink
	return m
