class_name Chopper
extends Node3D
## Oasis retrieval. Flies in, holds off while Dolls are close, hooks the disabled captain,
## and carries it home. The Astra is banked the moment it leaves the ground.

const SPEED := 48.0
const HOVER := 24.0

var mission: Salvage
var target: Mech
var caller: Mech              # whose Astra it becomes
var ghost := false            # online guest: only shows where the host's chopper is
var net_to := Vector3.ZERO
var net_yaw := 0.0
var _state := "inbound"
var _t := 0.0
var _rotor: Node3D
var _waiting := false


func _ready() -> void:
	var k := MeshKit.new()
	k.block(Vector3(0, 0, 0), Vector3(3.4, 3.0, 8.0), MeshKit.MAIN, Vector3.ZERO, Vector2(0.85, 0.8), Vector2(0, 0.3), 0.3)
	k.block(Vector3(0, 0.3, -3.6), Vector3(2.6, 1.9, 1.6), MeshKit.GLOW, Vector3(18, 0, 0), Vector2(0.8, 0.7))
	k.block(Vector3(0, 0.6, 6.5), Vector3(0.9, 1.0, 7.5), MeshKit.MAIN, Vector3.ZERO, Vector2(0.5, 0.6))
	k.block(Vector3(0, 1.8, 9.8), Vector3(0.3, 2.6, 1.4), MeshKit.TRIM)
	k.tube(Vector3(0, 1.9, 0), 0.4, 0.4, 0.8, MeshKit.DARK, Vector3.ZERO, 6)
	k.mirror = true
	k.block(Vector3(1.4, -2.0, 0), Vector3(0.2, 0.2, 6.0), MeshKit.DARK)
	k.block(Vector3(1.4, -1.5, 1.6), Vector3(0.15, 1.0, 0.15), MeshKit.DARK)
	k.block(Vector3(1.4, -1.5, -1.6), Vector3(0.15, 1.0, 0.15), MeshKit.DARK)
	k.block(Vector3(1.85, -0.2, 0.5), Vector3(0.3, 1.4, 2.6), MeshKit.TRIM)
	var mi := MeshInstance3D.new()
	mi.mesh = k.commit()
	mi.material_override = MeshKit.material(["#5d6b55", "#ff5a36", "#262d36", "#bfe6ff", "#efe9da", "#8b95a1"])
	add_child(mi)
	_rotor = Node3D.new()
	_rotor.position.y = 2.35
	add_child(_rotor)
	var r := MeshKit.new()
	r.block(Vector3.ZERO, Vector3(17, 0.12, 0.7), MeshKit.DARK)
	r.block(Vector3.ZERO, Vector3(0.7, 0.12, 17), MeshKit.DARK)
	var rm := MeshInstance3D.new()
	rm.mesh = r.commit()
	rm.material_override = mi.material_override
	_rotor.add_child(rm)
	if ghost:
		return
	var from := target.global_position + Vector3(target.global_position.x, 0, target.global_position.z).normalized() * -350.0
	if from.length() < 1.0:
		from = target.global_position + Vector3(300, 0, 0)
	global_position = from + Vector3.UP * 90.0
	Sfx.play_at("wind", global_position, 0.0, 2.2)


func _danger() -> bool:
	for m in mission.enemies(mission.player):
		if m.alive() and m.state == Mech.UP and m.global_position.distance_to(target.global_position) < 70.0:
			return true
	return false


func _physics_process(dt: float) -> void:
	_rotor.rotate_y(dt * 26.0)
	if ghost:
		global_position = global_position.lerp(net_to, 1.0 - exp(-dt * 10.0))
		rotation.y = lerp_angle(rotation.y, net_yaw, 1.0 - exp(-dt * 8.0))
		return
	_t += dt
	if not is_instance_valid(target) or (target.state == Mech.DEAD):
		_state = "leave"
	match _state:
		"inbound", "hold":
			var hold := _danger()
			if hold != _waiting:
				_waiting = hold
				if hold:
					mission.hud.toast("Chopper holding off: Dolls too close to the pick-up", Hud.SUN)
			var goal := target.global_position + Vector3.UP * (70.0 if hold else HOVER)
			if hold:
				goal += Vector3(cos(_t * 0.4), 0, sin(_t * 0.4)) * 90.0
			_fly(goal, dt)
			if not hold and global_position.distance_to(goal) < 3.0:
				_state = "hook"
				_t = 0.0
				if target.towed_by:
					target.towed_by.towing = null
					target.towed_by = null
				Sfx.play_at("reload", target.global_position, 6.0, 0.5)
		"hook":
			_fly(target.global_position + Vector3.UP * HOVER, dt)
			mission.fx.dust(target.global_position, 3, 2.5)
			if _t > 2.5:
				_state = "lift"
				_t = 0.0
				target.set_physics_process(false)
				target.collision_layer = 0
				mission.capture(target, "lifted out by chopper", true, caller)
		"lift":
			_fly(global_position + Vector3(global_position.x, 0, global_position.z).normalized() * -60.0 + Vector3.UP * 20.0, dt)
			if is_instance_valid(target):
				target.global_position = target.global_position.lerp(global_position + Vector3.DOWN * 12.0, 1.0 - exp(-dt * 3.0))
			if _t > 14.0:
				_done()
		"leave":
			_fly(global_position + Vector3.UP * 40.0 + Vector3(80, 0, 0), dt)
			if _t > 12.0:
				_done()


func _fly(goal: Vector3, dt: float) -> void:
	var to := goal - global_position
	var v := to.limit_length(SPEED)
	global_position += v * dt
	if Vector2(v.x, v.z).length() > 2.0:
		rotation.y = lerp_angle(rotation.y, atan2(-v.x, -v.z) + PI, dt * 2.0)
	rotation.x = lerpf(rotation.x, -clampf(Vector2(v.x, v.z).length() / SPEED, 0.0, 1.0) * 0.25, dt * 2.0)


func _done() -> void:
	if is_instance_valid(target) and target.state == Mech.TAKEN:
		mission.mechs.erase(target)
		target.queue_free()
	queue_free()
