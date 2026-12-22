class_name HomeBase
extends StaticBody3D
## The Oasis: the one place that never changes. Walls and guns the Dolls will not approach,
## farms and water inside, and the hangar where Astras are rebuilt. The pad sits at the centre.

const WALL_R := 78.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var k := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 41

	# the pad
	k.tube(Vector3(0, 0.15, 0), 13.0, 12.4, 0.9, MeshKit.MAIN, Vector3.ZERO, 8)
	k.tube(Vector3(0, 0.62, 0), 5.0, 5.0, 0.12, MeshKit.TRIM, Vector3.ZERO, 8)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4
		k.block(Vector3(cos(a) * 11, 1.6, sin(a) * 11), Vector3(1.2, 3.0, 1.2), MeshKit.DARK, Vector3.ZERO, Vector2(0.7, 0.7))
		k.block(Vector3(cos(a) * 11, 3.4, sin(a) * 11), Vector3(0.8, 0.7, 0.8), MeshKit.GLOW)
	_solid(Vector3(17, 1.2, 17), Vector3(0, 0, 0))

	# the hangar, off to one side so every gate has a clear way in
	var hx := Transform3D(Basis(Vector3.UP, deg_to_rad(-45)), Vector3.ZERO)
	k.xf = hx
	k.block(Vector3(0, 0.1, 25), Vector3(12, 0.5, 26), MeshKit.METAL, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.03)
	k.block(Vector3(0, 9, 52), Vector3(44, 18, 28), MeshKit.MAIN, Vector3.ZERO, Vector2(0.86, 0.9), Vector2.ZERO, 0.1)
	k.block(Vector3(0, 19.4, 52), Vector3(30, 4, 20), MeshKit.TRIM, Vector3.ZERO, Vector2(0.8, 0.8))
	k.block(Vector3(0, 7, 38.2), Vector3(18, 14, 2.4), MeshKit.DARK, Vector3.ZERO, Vector2(0.92, 1))
	k.block(Vector3(0, 13.4, 37.2), Vector3(15, 0.7, 0.6), MeshKit.GLOW)
	k.xf = Transform3D.IDENTITY
	_solid(Vector3(44, 22, 28), hx * Vector3(0, 9, 52), deg_to_rad(-45))

	# farms: fields in strips with crop rows, the reason anyone is still alive
	for f: Array in [[Vector2(-44, -8), 0.2], [Vector2(-34, 34), -0.1], [Vector2(40, -30), 0.15], [Vector2(-18, -50), 1.4]]:
		k.xf = Transform3D(Basis(Vector3.UP, f[1]), Vector3(f[0].x, 0, f[0].y))
		k.block(Vector3(0, 0.05, 0), Vector3(26, 0.3, 20), MeshKit.PALE, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.02)
		for row in 8:
			k.block(Vector3(0, 0.45, -8.4 + row * 2.4), Vector3(24, 0.7, 0.9), MeshKit.ALIEN if row % 3 else MeshKit.GLOW, Vector3.ZERO, Vector2(0.98, 0.6))
	k.xf = Transform3D.IDENTITY

	# water: a tank and a pond with a pump
	k.tube(Vector3(44, 0.1, 14), 10.0, 10.0, 0.3, MeshKit.DARK, Vector3.ZERO, 12)
	k.tube(Vector3(44, 0.22, 14), 9.2, 9.2, 0.25, MeshKit.TRIM, Vector3.ZERO, 12)
	k.tube(Vector3(-56, 6, -36), 5.0, 5.0, 12, MeshKit.METAL, Vector3.ZERO, 10)
	k.tube(Vector3(-56, 12.6, -36), 5.0, 2.6, 1.6, MeshKit.MAIN, Vector3.ZERO, 10)
	_solid(Vector3(9, 13, 9), Vector3(-56, 6, -36))

	# homes: patched sheds and tents in rows
	for i in 16:
		var a := rng.randf_range(-2.6, -0.5) if i < 8 else rng.randf_range(0.6, 2.4)
		var r := rng.randf_range(52, 68)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if p.distance_to(hx * Vector3(0, 0, 52)) < 32.0 or absf(p.x) < 10.0 or absf(p.z) < 10.0:
			continue
		var y := rng.randf() * 180.0
		var w := rng.randf_range(4, 7)
		if i % 3 == 0:
			k.block(p + Vector3(0, 1.4, 0), Vector3(w, 2.8, w * 0.9), MeshKit.PALE, Vector3(0, y, 0), Vector2(0.15, 1.0), Vector2.ZERO, 0.05)
		else:
			k.block(p + Vector3(0, 1.6, 0), Vector3(w, 3.2, w * 0.8), MeshKit.MAIN, Vector3(0, y, 0), Vector2.ONE, Vector2.ZERO, 0.05)
			k.block(p + Vector3(0, 3.5, 0), Vector3(w * 1.15, 0.4, w * 0.95), MeshKit.TRIM, Vector3(rng.randf_range(-6, 6), y, 0))

	# the wall: thick, patched, with four gates and a gun tower beside each
	var seg := 28
	for i in seg:
		var a := TAU * (i + 0.5) / seg
		if absf(fposmod(a + PI / 4.0, PI / 2.0) - PI / 4.0) < 0.12:       # gates on the four axes
			continue
		var p := Vector3(cos(a), 0, sin(a)) * WALL_R
		k.block(p + Vector3(0, 4.5, 0), Vector3(3.6, 9.0, TAU * WALL_R / seg + 0.6), MeshKit.MAIN, Vector3(0, -rad_to_deg(a), 0), Vector2(0.75, 1.0))
		k.block(p + Vector3(0, 9.2, 0), Vector3(2.0, 0.6, TAU * WALL_R / seg + 0.4), MeshKit.TRIM, Vector3(0, -rad_to_deg(a), 0))
		if i % 2 == 0:
			k.block(p + Vector3(0, 4.0, 0) - p.normalized() * 1.9, Vector3(0.4, 7.0, 3.0), MeshKit.ALIEN, Vector3(0, -rad_to_deg(a), 0))
		_solid(Vector3(3.6, 9.0, TAU * WALL_R / seg + 0.6), p + Vector3(0, 4.5, 0), -a)
	for g in 4:
		for side: float in [-1.0, 1.0]:
			var a := TAU * g / 4.0 + side * 0.17
			var p := Vector3(cos(a), 0, sin(a)) * WALL_R
			k.block(p + Vector3(0, 7, 0), Vector3(6, 14, 6), MeshKit.DARK, Vector3(0, -rad_to_deg(a), 0), Vector2(0.8, 0.8))
			k.tube(p + Vector3(0, 15, 0), 3.2, 3.6, 2.4, MeshKit.MAIN, Vector3.ZERO, 8)
			var out := Vector3(cos(a), 0, sin(a))
			for b: float in [-0.6, 0.6]:
				var barrel := p + Vector3(0, 15.6, 0) + out * 4.5 + out.cross(Vector3.UP) * b
				k.tube(barrel, 0.32, 0.32, 7.0, MeshKit.METAL, Vector3(90 - 6, -rad_to_deg(a) - 90, 0), 6)
			_solid(Vector3(6, 16, 6), p + Vector3(0, 8, 0), -a)

	# mast, visible from far away
	k.tube(Vector3(-24, 36, 52), 1.3, 0.5, 44, MeshKit.DARK, Vector3.ZERO, 6)
	for i in 3:
		k.block(Vector3(-24, 30 + i * 11, 52), Vector3(9 - i * 2.4, 0.6, 1.2), MeshKit.METAL)
	k.block(Vector3(-24, 59, 52), Vector3(2.2, 2.6, 2.2), MeshKit.GLOW, Vector3(0, 45, 0), Vector2(0.4, 0.4))
	var mi := MeshInstance3D.new()
	mi.mesh = k.commit()
	mi.material_override = MeshKit.material(["#c9bea5", "#ff5a36", "#2f3a4a", "#ffc53d", "#9c8a63", "#7f8b99", "#6f9a4a"])
	add_child(mi)


func _solid(size: Vector3, at: Vector3, yaw := 0.0) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = at
	cs.rotation.y = yaw
	add_child(cs)
