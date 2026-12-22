class_name CamRig
extends Node3D
## Chase or cockpit camera. Its yaw and pitch are the pilot's gaze; the torso follows at its own pace.

var mech: Mech
var yaw := 0.0
var pitch := -0.05
var cockpit := false
var cam: Camera3D
var _shake := 0.0
var _y := 0.0
var _dist := 15.0
var _side := 4.6
var zoom := 1.0               # > 1 while looking through a scope
var flick := Vector2.ZERO     # recent quick mouse movement, for choosing a melee guard
var lock: Mech = null         # melee lock-on: the view stays on this enemy, the mouse moves the guard
var stick := Vector2.ZERO     # while locked: the mouse as a guard stick


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 1600
	cam.near = 0.15
	add_child(cam)
	cam.make_current()


func attach(m: Mech) -> void:
	mech = m
	yaw = m.rotation.y
	_y = m.global_position.y


func shake_from(pos: Vector3, amount: float) -> void:
	_shake = minf(1.2, _shake + amount * clampf(1.4 - pos.distance_to(cam.global_position) / 70.0, 0.0, 1.0))


func kick(amount: float) -> void:
	_shake = minf(1.2, _shake + amount)


func turn(rel: Vector2) -> void:
	flick += rel
	if lock:
		stick = (stick + rel).limit_length(0.12)
		return
	rel *= tan(deg_to_rad(cam.fov * 0.5)) / tan(deg_to_rad(31.0))     # same hand movement, same distance on screen
	yaw = wrapf(yaw - rel.x, -PI, PI)
	pitch = clampf(pitch - rel.y, deg_to_rad(-38), deg_to_rad(48))


func _process(dt: float) -> void:
	if mech == null:
		return
	_shake = move_toward(_shake, 0.0, dt * 1.6)
	flick *= exp(-dt / 0.1)
	stick *= exp(-dt / 0.25)
	if lock and is_instance_valid(lock):
		# For Honor style: the view swings round to keep the locked enemy ahead, just off centre
		var to := lock.center() - (mech.global_position + Vector3.UP * 7.6)
		yaw = lerp_angle(yaw, atan2(-to.x, -to.z) + 0.1, 1.0 - exp(-dt * 9.0))
		pitch = lerpf(pitch, clampf(atan2(to.y, Vector2(to.x, to.z).length()) - 0.12, -0.45, 0.25), 1.0 - exp(-dt * 6.0))
	var rush := clampf((mech.velocity.length() - 14.0) / 40.0, 0.0, 1.0)
	var first := cockpit or zoom > 1.0
	cam.fov = lerpf(cam.fov, (62.0 + 12.0 * rush) / zoom, 1.0 - exp(-dt * (18.0 if zoom > 1.0 else 7.0)))
	var b := Basis.from_euler(Vector3(pitch, yaw, 0))
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * _shake * 0.5
	var p := mech.get_global_transform_interpolated().origin
	if first and mech.alive():
		var t := mech.model.torso.global_transform
		cam.global_transform = Transform3D(b, t * Vector3(0, 2.7, -2.4) + b * jitter * 0.4)
	else:
		_y = lerpf(_y, p.y, 1.0 - exp(-dt * 9.0))
		var pivot := Vector3(p.x, _y + 7.6, p.z)      # low, so the machine towers
		var off := Vector3(4.6, 1.5, 0)
		var want := 15.5
		# first out to the side, then back, keeping clear of walls both times
		var side := off.x
		var h := mech.battle.ray(pivot, pivot + b * Vector3(side + 1.4, off.y, 0), 1)
		if not h.is_empty():
			side = maxf(0.0, pivot.distance_to(h.position) - 1.6)
		_side = minf(side, lerpf(_side, side, 1.0 - exp(-dt * 6.0)))
		off.x = _side
		var root := pivot + b * off
		for lean: Vector3 in [Vector3.ZERO, Vector3(0.9, 0, 0), Vector3(-0.9, 0, 0), Vector3(0, 0.8, 0)]:
			h = mech.battle.ray(root, root + b * (Vector3(0, 0, want + 1.2) + lean), 1)
			if not h.is_empty():
				want = maxf(1.5, minf(want, root.distance_to(h.position) - 1.3))
		_dist = minf(want, lerpf(_dist, want, 1.0 - exp(-dt * 5.0)))
		cam.global_transform = Transform3D(b, pivot + b * (off + Vector3(0, 0, _dist)) + b * jitter)
	mech.model.torso.visible = not (first and mech.alive())


## The world point under the middle of the screen.
func gaze() -> Vector3:
	var from := cam.global_position
	var dir := -Basis.from_euler(Vector3(pitch, yaw, 0)).z
	var start := from + dir * (0.0 if cockpit or zoom > 1.0 else _dist + 3.0)
	var h := mech.battle.ray(start, from + dir * 500.0, 5, mech.hitboxes)
	return h.position if not h.is_empty() else from + dir * 260.0
