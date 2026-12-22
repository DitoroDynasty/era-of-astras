class_name TrainingYard
extends StaticBody3D
## Flat ground behind the Oasis walls, with a platform, gates, target posts and a drop ring.

const PLATFORM := Vector3(60, 0, -55)
const RING := Vector2(0, 75)
var title := "Training Yard"
var wild_pool := ["medium"]


func height(_x: float, _z: float) -> float:
	return 0.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var k := MeshKit.new()
	k.block(Vector3(0, -1, 0), Vector3(420, 2, 420), MeshKit.PALE, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.0)
	_solid(Vector3(420, 2, 420), Vector3(0, -1, 0))
	for i in 12:
		k.block(Vector3(-150 + i * 27, 0.02, 0), Vector3(1.2, 0.06, 360), MeshKit.TRIM)
	k.block(PLATFORM + Vector3(0, 4, 0), Vector3(18, 8, 18), MeshKit.MAIN, Vector3.ZERO, Vector2(0.95, 0.95))
	k.block(PLATFORM + Vector3(0, 8.1, 0), Vector3(15, 0.3, 15), MeshKit.GLOW)
	_solid(Vector3(18, 8, 18), PLATFORM + Vector3(0, 4, 0))
	k.tube(Vector3(RING.x, 0.05, RING.y), 15.0, 15.0, 0.12, MeshKit.ALIEN, Vector3.ZERO, 16)
	k.tube(Vector3(RING.x, 0.08, RING.y), 13.5, 13.5, 0.12, MeshKit.PALE, Vector3.ZERO, 16)
	# the wall of the Oasis behind, and a fence round the yard
	for i in 18:
		var x := -170 + i * 20.0
		k.block(Vector3(x, 4.5, 175), Vector3(20.5, 9, 3.6), MeshKit.MAIN, Vector3.ZERO, Vector2(1, 0.75))
		k.block(Vector3(x, 1.5, -175), Vector3(0.3, 3.0, 0.3), MeshKit.DARK)
		k.block(Vector3(-175, 1.5, x), Vector3(0.3, 3.0, 0.3), MeshKit.DARK)
		k.block(Vector3(175, 1.5, x), Vector3(0.3, 3.0, 0.3), MeshKit.DARK)
	_solid(Vector3(360, 9, 3.6), Vector3(0, 4.5, 175))
	for p: Vector3 in [Vector3(-40, 0, -70), Vector3(0, 0, -90), Vector3(40, 0, -70)]:
		k.tube(p + Vector3(-5, 6, 0), 0.25, 0.25, 12, MeshKit.DARK, Vector3.ZERO, 6)
		k.tube(p + Vector3(5, 6, 0), 0.25, 0.25, 12, MeshKit.DARK, Vector3.ZERO, 6)
		k.block(p + Vector3(0, 12, 0), Vector3(10.5, 0.4, 0.4), MeshKit.DARK)
	var mi := MeshInstance3D.new()
	mi.mesh = k.commit()
	mi.material_override = MeshKit.material(["#a9a18c", "#8b836d", "#2f3a4a", "#ffc53d", "#c9bea5", "#7f8b99"])
	add_child(mi)


func _solid(size: Vector3, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = at
	add_child(cs)
