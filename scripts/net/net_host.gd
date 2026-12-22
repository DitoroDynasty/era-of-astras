class_name NetHost
extends Node
## Lives inside the host's mission. Tells the guest about every machine as it appears and goes,
## sends 30 snapshots a second, and hands the guest's controls to their machine.

var mission: Mission
var remote: Mech             # the guest's machine
var _tick := 0
var _left := false


func _ready() -> void:
	Net.attach(self)
	Net.fx_out.clear()
	mission.mech_added.connect(_added)
	for m in mission.mechs:
		_added(m)
	remote.landed_hit.connect(func(t: Mech, c: String, d: float) -> void: Net.send("hud", ["hit", t.net_id, c, d]))
	remote.took_hit.connect(func(c: String, d: float, from: Vector3) -> void: Net.send("hud", ["hurt", c, d, from]))
	remote.melee_event.connect(func(k: String, _o: Mech) -> void: Net.send("hud", ["melee", k]))
	remote.part_broken.connect(func(_m: Mech, c: String) -> void: Net.send("hud", ["broken", c]))
	Net.peer_left.connect(_on_left)


func _added(m: Mech) -> void:
	if not is_instance_valid(m):
		return
	Net.send("spawn", {"id": m.net_id, "build": m.build, "paint": m.paint, "title": m.title, "team": m.team, "wild": m.wild,
		"captain": m.captain, "species": m.species, "pos": m.global_position, "yaw": m.rotation.y, "hp_max": m.hp_max, "you": m == remote})
	var id := m.net_id
	m.tree_exiting.connect(func() -> void:
		if is_inside_tree():
			Net.send("despawn", id))


func _physics_process(_dt: float) -> void:
	_tick += 1
	if _tick % 2 != 0 or not Net.online:
		return
	# only what the guest could see: everything within 700 m of them, and the host
	var rows: Array = []
	var near: Vector3 = remote.global_position if is_instance_valid(remote) else Vector3.ZERO
	for m in mission.mechs:
		if is_instance_valid(m) and (m == mission.player or m == remote or m.global_position.distance_to(near) < 700.0):
			rows.append(m.net_pack())
	var snap := {"m": rows, "fx": Net.fx_out}
	Net.fx_out = []
	if is_instance_valid(remote):
		snap["me"] = remote.net_pack_own()
	if _tick % 12 == 0 and mission.has_method("net_info"):
		snap["x"] = mission.net_info()
	Net.send_snapshot(snap)


func net_controls(data: Variant) -> void:
	if is_instance_valid(remote) and remote.pilot is NetPilot:
		(remote.pilot as NetPilot).c = data


func net_event(kind: String, data: Variant) -> void:
	match kind:
		"act":
			if is_instance_valid(remote) and remote.pilot is NetPilot:
				(remote.pilot as NetPilot).edges.append(data)
		_:
			if mission.has_method("net_request"):
				mission.net_request(kind, data)


func _on_left() -> void:
	if _left:
		return
	_left = true
	if mission.has_method("net_left"):
		mission.net_left()
