extends Node
## Save data, garage, and moving between screens.

const SAVE := "user://era_of_astras.json"
## Earlier names of the game kept their saves in their own folders. The first time the game runs
## under its new name it brings the newest of them along.
const OLD_SAVES := [["Collectives of Astra", "collectives_of_astra.json"], ["Astramania", "astramania.json"]]

var parts: Array = []           # [{uid, id, q}]
var bays: Array = []            # one per Astra (one per reclaimed frame): {slot -> uid}. Spare parts are shared
var bay := 0
var equipped: Dictionary:       # the mech currently in front, slot -> uid (-1 for an empty slot)
	get: return bays[bay]
var ladder := 0                 # rivals beaten
var record := {"hunts": 0, "bodies": 0, "wins": 0, "losses": 0}
var options := {"sens": 1.0, "invert": false, "difficulty": 1, "map": "city", "volume": 0.8, "seen_controls_3": false}
var paint := ["#f1ede2", "#ff5a36"]
var pilot := {}                 # {name, callsign, origin, suit, started}. Empty: no Reclaimer yet
var scrap := 0
var locked := false             # military issue: no changes until you reclaim an Astra of your own
var designing := false          # wealthy start: everything is free, once
var reset_note := false         # an old save could not be carried over
const MAX_BAYS := 8

var world := {"seed": 1, "done": {}, "seen": {}}   # the current open world
var raid := {"tier": 1, "seed": 1}
var raids_open := 1             # highest machine-raid tier unlocked
var mode := "menu"              # menu, hangar, explore, raid, duel, skirmish
var menu_page := "main"
var report := {}                # shown when returning to the hangar
var save_enabled := true
var _uid := 1

## Physical keys, so WASD sits in the same place on every keyboard layout.
const BINDS := {
	"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
	"dash": KEY_SHIFT, "jump": KEY_SPACE, "glide": KEY_CTRL, "assault": KEY_F, "brace": KEY_X, "vent": KEY_C,
	"reload": KEY_R, "fire_back": KEY_Q, "use": KEY_E, "next_target": KEY_TAB,
	"pip_drive": KEY_1, "pip_guns": KEY_2, "pip_cool": KEY_3, "pip_even": KEY_4,
	"call_chopper": KEY_B, "view": KEY_V, "scope": KEY_Z, "swap_next": KEY_G, "map": KEY_M, "help": KEY_F1, "menu": KEY_ESCAPE, "chat": KEY_ENTER,
}


func _bind() -> void:
	for a in BINDS:
		InputMap.add_action(a)
		var e := InputEventKey.new()
		e.physical_keycode = BINDS[a]
		InputMap.action_add_event(a, e)
	for b: Array in [["fire_left", MOUSE_BUTTON_LEFT], ["fire_right", MOUSE_BUTTON_RIGHT], ["fire_back", MOUSE_BUTTON_MIDDLE], ["swap_next", MOUSE_BUTTON_WHEEL_DOWN], ["swap_prev", MOUSE_BUTTON_WHEEL_UP], ["dash", MOUSE_BUTTON_XBUTTON1], ["assault", MOUSE_BUTTON_XBUTTON2]]:
		if not InputMap.has_action(b[0]):
			InputMap.add_action(b[0])
		var e := InputEventMouseButton.new()
		e.button_index = b[1]
		InputMap.action_add_event(b[0], e)


func _ready() -> void:
	_bind()
	if OS.has_environment("ASTRA_TEST"):
		save_enabled = false
	randomize()
	if not load_game():
		_blank()
	apply_volume()


## Nothing yet: a garage with a stand-in mech so menus have something to show.
func _blank() -> void:
	parts.clear()
	bays = []
	bay = 0
	_uid = 1
	pilot = {}
	_issue(Parts.MILITARY)


## A new Reclaimer. origin: "wealthy", "scavenger" or "military".
func new_game(origin: String, pname: String, callsign: String, suit: Color) -> void:
	parts.clear()
	ladder = 0
	record = {"hunts": 0, "bodies": 0, "wins": 0, "losses": 0}
	_uid = 1
	raids_open = 1
	scrap = 0
	locked = origin == "military"
	designing = origin == "wealthy"
	pilot = {"name": pname, "callsign": callsign, "origin": origin, "suit": suit.to_html(false), "started": origin != "scavenger"}
	new_world()
	bays = []
	bay = 0
	match origin:
		"scavenger":
			# whatever was half buried out there: random, worn, barely holding together
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			var b := Spawner.random_build(rng, 1.0)
			_issue_build(b, func() -> float: return rng.randf_range(0.5, 0.68))
			paint = ["#8a7e6a", "#5a4b3c"]
		_:
			_issue(Parts.MILITARY)
			paint = ["#5d6b55", "#d9c9a1"] if origin == "military" else ["#f1ede2", "#ff5a36"]
	save_game()


func _issue_build(b: Dictionary, q: Callable) -> void:
	var bayd := {}
	for s in Parts.SLOTS:
		var id: String = b[s].id
		bayd[s] = -1 if Parts.EMPTY.get(s, "") == id else add_part(id, q.call())
	bays.append(bayd)


## A captain came home: its frame becomes a new Astra in the garage, with everything it had.
func add_astra(b: Dictionary) -> void:
	var bayd := {}
	for s in Parts.SLOTS:
		var id: String = b[s].id
		bayd[s] = -1 if Parts.EMPTY.get(s, "") == id else add_part(id, b[s].q)
	if bays.size() < MAX_BAYS:
		bays.append(bayd)
	locked = false


func can_buy(id: String) -> bool:
	return Parts.DB[id].has("price") and scrap >= int(Parts.DB[id].price)


func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	scrap -= int(Parts.DB[id].price)
	add_part(id, 1.0)
	return true


## The wealthy start is over: keep what is fitted, drop everything that was only tried on.
func finish_design() -> void:
	designing = false
	var keep: Array = bays[0].values()
	parts = parts.filter(func(p: Dictionary) -> bool: return keep.has(int(p.uid)))
	save_game()


## Roll a new land. The base stays, everything around it changes.
func new_world() -> void:
	world = {"seed": randi() % 1000000, "done": {}, "seen": {}}


func start_raid(kind: String, tier := 1) -> void:
	if kind == "training":
		raid = {"tier": 1, "seed": 7, "map": "yard"}
		go(kind)
		return
	raid = {"tier": tier, "seed": randi() % 1000000, "map": options.map}
	go(kind)


## A new mech for the garage. Uses parts already owned where possible and adds the rest.
func _issue(l: Dictionary) -> void:
	var b := {}
	for s in Parts.SLOTS:
		var id: String = l.get(s, Parts.EMPTY.get(s, ""))
		if Parts.EMPTY.get(s, "") == id:
			b[s] = -1
			continue
		var uid := -1
		for p in parts:
			if p.id == id and not b.values().has(int(p.uid)):
				uid = int(p.uid)
		b[s] = uid if uid >= 0 else add_part(id, 1.0)
	bays.append(b)


func add_part(id: String, q: float) -> int:
	parts.append({"uid": _uid, "id": id, "q": snappedf(clampf(q, 0.5, 1.0), 0.01)})
	_uid += 1
	return _uid - 1


func find_part(uid: int) -> Dictionary:
	for p in parts:
		if int(p.uid) == uid:
			return p
	return {}


func build() -> Dictionary:
	var b := {}
	for s in Parts.SLOTS:
		var p := find_part(equipped.get(s, -1))
		b[s] = p if not p.is_empty() else {"id": Parts.EMPTY.get(s, Parts.MILITARY.get(s, "")), "q": 1.0}
	return b


## Best spare of this kind for the slot, ignoring ones already fitted elsewhere.
func best_spare(id: String, slot: String) -> Dictionary:
	var best := {}
	for p in parts:
		if p.id != id:
			continue
		var used := false
		for s in equipped:
			if s != slot and equipped[s] == int(p.uid):
				used = true
		if not used and (best.is_empty() or p.q > best.q):
			best = p
	return best


func equip(slot: String, id: String) -> bool:
	if Parts.EMPTY.get(slot, "") == id:
		equipped[slot] = -1
		save_game()
		return true
	var p := best_spare(id, slot)
	if p.is_empty():
		return false
	equipped[slot] = int(p.uid)
	save_game()
	return true


var net_start := {}        # online guest: what the host started (mode, seed, map, where to stand)


func go(m: String) -> void:
	mode = m
	get_tree().paused = false
	get_tree().change_scene_to_file({"menu": "res://scenes/menu.tscn", "hangar": "res://scenes/hangar.tscn", "explore": "res://scenes/explore.tscn", "raid": "res://scenes/raid.tscn", "duel": "res://scenes/arena.tscn", "skirmish": "res://scenes/arena.tscn", "practice": "res://scenes/practice.tscn", "create": "res://scenes/create.tscn", "reveal": "res://scenes/reveal.tscn", "training": "res://scenes/training.tscn", "manual": "res://scenes/manual.tscn", "online": "res://scenes/online.tscn", "net_duel": "res://scenes/net_duel.tscn", "net_view": "res://scenes/net_view.tscn"}[m])


func finish(r: Dictionary) -> void:
	report = r
	save_game()
	go("hangar")


func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, options.volume)))


func save_game() -> void:
	if not save_enabled:
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"v": 4, "pilot": pilot, "scrap": scrap, "locked": locked, "designing": designing, "world": world, "raids_open": raids_open, "uid": _uid, "parts": parts, "bays": bays, "bay": bay, "ladder": ladder, "record": record, "options": options, "paint": paint}))


func _bring_old_save() -> void:
	if FileAccess.file_exists(SAVE):
		return
	var root := OS.get_user_data_dir().get_base_dir()
	for o: Array in OLD_SAVES:
		var p: String = root.path_join(o[0]).path_join(o[1])
		if FileAccess.file_exists(p):
			var f := FileAccess.open(SAVE, FileAccess.WRITE)
			if f:
				f.store_string(FileAccess.get_file_as_string(p))
			return


func load_game() -> bool:
	if save_enabled:
		_bring_old_save()
	if not save_enabled or not FileAccess.file_exists(SAVE):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if typeof(d) != TYPE_DICTIONARY or not d.has("parts"):
		return false
	if int(d.get("v", 1)) < 4:
		# from before the Dolls: none of those parts exist any more
		options.merge(d.get("options", {}), true)
		reset_note = true
		return false
	parts = []
	for p in d.parts:
		if Parts.DB.has(p.id):
			parts.append({"uid": int(p.uid), "id": p.id, "q": float(p.q)})
	_uid = int(d.uid)
	bays = []
	for old: Dictionary in d.get("bays", []):
		var b := {}
		for s in Parts.SLOTS:
			b[s] = int(old.get(s, -1))
			if find_part(b[s]).is_empty():
				b[s] = -1 if Parts.EMPTY.has(s) else add_part(Parts.MILITARY[s], 0.6)
		bays.append(b)
	if bays.is_empty():
		_issue(Parts.MILITARY)
	bay = clampi(int(d.get("bay", 0)), 0, bays.size() - 1)
	pilot = d.get("pilot", {})
	scrap = int(d.get("scrap", 0))
	locked = d.get("locked", false)
	designing = d.get("designing", false)
	ladder = int(d.ladder)
	record.merge(d.get("record", {}), true)
	options.merge(d.get("options", {}), true)
	paint = d.get("paint", paint)
	raids_open = int(d.get("raids_open", 1))
	if d.has("world"):
		world = d.world
	else:
		new_world()
	return true
