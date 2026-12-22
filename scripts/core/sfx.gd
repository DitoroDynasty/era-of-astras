extends Node
## Sound pool. Sfx.play_at("gun", position) for world sounds, Sfx.ui("click") for menus.

const NAMES := ["gun", "rail", "plasma", "missile", "mortar", "charge", "reload", "dash", "vent", "shutdown", "restart", "land", "step", "fall", "swing", "clang", "hit", "break", "boom", "burst", "roar", "sever", "click", "equip", "deny", "lock", "alarm", "win", "lose", "wind"]
const VOICES := 30

var _bank := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _ui: Array[AudioStreamPlayer] = []
var _un := 0
var _wind: AudioStreamPlayer
var _last := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		_bank[n] = load("res://audio/%s.wav" % n)
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 26.0
		p.max_distance = 420.0
		p.attenuation_filter_cutoff_hz = 9000
		add_child(p)
		_pool.append(p)
	for i in 5:
		var u := AudioStreamPlayer.new()
		add_child(u)
		_ui.append(u)
	_wind = AudioStreamPlayer.new()
	_wind.volume_db = -20.0
	add_child(_wind)
	_wind.finished.connect(_wind.play)
	_wind.stream = _bank.wind
	_wind.play()


func play_at(n: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if Net.rec():
		Net.out("sfx", [n, pos, db, pitch])
	var now := Time.get_ticks_msec()
	if now - int(_last.get(n, -100)) < 28:   # avoid stacking identical sounds on one frame
		return
	_last[n] = now
	var p := _pool[_next]
	_next = (_next + 1) % VOICES
	p.stream = _bank[n]
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = maxf(0.1, pitch * randf_range(0.94, 1.06))
	p.play()


func ui(n: String, db := -6.0, pitch := 1.0) -> void:
	var u := _ui[_un]
	_un = (_un + 1) % _ui.size()
	u.stream = _bank[n]
	u.volume_db = db
	u.pitch_scale = pitch
	u.play()
