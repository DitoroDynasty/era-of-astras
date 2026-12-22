extends Mission
## Online 1 v 1, host side. Two Reclaimers at opposite ends of a map rolled from the host's seed.
## The host's game runs the fight; NetHost mirrors it to the guest. Afterwards both go back to the
## online lobby for a rematch.

var countdown := 3.6
var remote: Mech
var _last_beep := 9
var _to_lobby := -1.0


func _ready() -> void:
	bounds = 220.0 if Game.raid.get("map", "city") == "city" else 128.0
	_enter_mission(make_map(int(Game.raid.seed)), Vector2(0, 100), 0.0)
	var at := place(Vector2(0, -100))
	remote = add_mech(Net.other.build, Vector3(at.x, terrain.height(at.x, at.y) + 0.5, at.y), PI,
		{"team": 1, "title": Net.other.get("callsign", "Guest"), "paint": Net.other.paint, "pilot": NetPilot.new()})
	pp.locked = remote
	var nh := NetHost.new()
	nh.mission = self
	nh.remote = remote
	add_child(nh)
	hud.banner("ONLINE DUEL", "Against %s" % remote.title, Hud.INK, 3.4)
	for m in mechs:
		m.set_physics_process(false)
	Net.peer_left.connect(_on_left)


func _on_left() -> void:
	if not over:
		end_mission({"good": true, "title": "OPPONENT LEFT", "sub": "The duel is off"}, 3.0)


func _physics_process(dt: float) -> void:
	super(dt)
	if countdown > 0.0:
		countdown -= dt
		var n := ceili(countdown)
		if n < _last_beep and n <= 3 and n > 0:
			Sfx.ui("lock", -4.0)
		_last_beep = n
		if countdown <= 0.0:
			Sfx.ui("roar", -6.0, 1.6)
			for m in mechs:
				m.set_physics_process(true)
		else:
			for m in mechs:
				m.velocity = Vector3.ZERO
				m._animate(dt)
		return
	if over:
		return
	var mine := player.alive()
	var theirs := is_instance_valid(remote) and remote.alive()
	if mine and theirs:
		return
	Game.record["online_wins"] = int(Game.record.get("online_wins", 0)) + (1 if mine else 0)
	Net.send("end", {"title": "VICTORY" if theirs else "DEFEATED", "sub": "Against %s" % player.title, "good": theirs, "to": "online"})
	end_mission({"good": mine, "title": "VICTORY" if mine else "DEFEATED", "sub": "Against %s" % remote.title})


func net_info() -> Dictionary:
	return {"countdown": countdown, "obj": ["ONLINE DUEL", "Against %s" % player.title, "Your Astra against theirs"]}


func objective() -> Array:
	return ["ONLINE DUEL", "Against %s" % (remote.title if is_instance_valid(remote) else "nobody"), "Your Astra against theirs"]


func marks() -> Array:
	return []


func _process(dt: float) -> void:
	if over:
		over_t -= dt
		if over_t <= 0.0:
			set_process(false)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Game.save_game()
			Game.go("online")
