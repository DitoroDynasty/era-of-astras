extends Node3D
## New Reclaimer: who you are, and how your first Astra came to you.

const SUITS := ["#d9572f", "#3f8fd0", "#5f9e58", "#d9b13f", "#8b5fbf", "#d0d0c8"]
const CARDS := [
	["wealthy", "Wealthy", "Your family hired Reclaimers to capture a Doll for you.", "Design your first Astra with anything money can buy. Then the reveal, then a guided training course.", "Easy start"],
	["scavenger", "Scavenger", "You found a broken Astra while scavenging, and climbed in.", "A random, half broken Astra, far from the Oasis. The hard way: almost nothing is explained.", "Hard start"],
	["military", "Military", "The defence corps chose you to become a Reclaimer.", "Read the field manual, then go out in a balanced, standard issue Astra you cannot change until you reclaim your own.", "Steady start"],
]

var ui: Control
var origin := ""
var suit := 0
var name_in: LineEdit
var call_in: LineEdit
var cards: Array[Button] = []
var go: Button
var model: MechModel
var t := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var we := WorldEnvironment.new()
	var e := Look.environment()
	we.environment = e
	add_child(we)
	add_child(Look.sun())
	var land := RaidMap.make(3)
	land.biome = "dunes"
	add_child(land)
	model = MechModel.new()
	model.live = false
	add_child(model)
	model.position = Vector3(-22, land.height(-22, 60), 60)
	model.rotation.y = deg_to_rad(150)
	model.build(Parts.instance(Parts.SPECIES.medium.loadout).merged({"head": {"id": "medium_slit", "q": 1.0}}, true), MechModel.DOLL_PAINT)
	model.plant()
	var cam := Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.look_at_from_position(Vector3(-4, 6, 90), Vector3(-14, 7.5, 60))
	_prologue()


func _prologue() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var s := Story.new()
	s.pages = Story.PROLOGUE
	s.done = func() -> void:
		layer.queue_free()
		_form()
	layer.add_child(s)


func _process(dt: float) -> void:
	t += dt
	model.torso_yaw = sin(t * 0.3) * 0.25
	model.pose(dt)


func _form() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := Ui.panel()
	p.position = Vector2(60, 50)
	ui.add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 820
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(Ui.label("NEW RECLAIMER", 46, Hud.INK, true))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	name_in = _field(h, "Name", "Ada Varga")
	call_in = _field(h, "Callsign", "Kestrel")
	var sh := HBoxContainer.new()
	sh.add_child(Ui.label("Flight suit  ", 21))
	for i in SUITS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(40, 34)
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, Ui.box(Color(SUITS[i]), 0, 0))
		b.pressed.connect(func() -> void:
			suit = i
			Sfx.ui("click"))
		sh.add_child(b)
	v.add_child(sh)
	v.add_child(Ui.label("How did your first Astra come to you?", 26, Hud.SUN, true))
	for c: Array in CARDS:
		var b := Ui.button("%s  ·  %s\n%s\n%s" % [c[1], c[4], c[2], c[3]], func() -> void: _pick(c[0]), false, 20)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(820, 0)
		cards.append(b)
		v.add_child(b)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	go = Ui.button("BEGIN", _begin, true, 28)
	go.disabled = true
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	row.add_child(Ui.button("Back", func() -> void: Game.go("menu")))


func _field(parent: Control, label: String, hint: String) -> LineEdit:
	var v := VBoxContainer.new()
	v.add_child(Ui.label(label, 21))
	var l := LineEdit.new()
	l.placeholder_text = hint
	l.max_length = 18
	l.custom_minimum_size = Vector2(380, 44)
	l.add_theme_font_size_override("font_size", 24)
	v.add_child(l)
	parent.add_child(v)
	return l


func _pick(o: String) -> void:
	origin = o
	for i in cards.size():
		cards[i].add_theme_stylebox_override("normal", Ui.box(Ui.ROW_HOT if CARDS[i][0] == o else Ui.ROW, 10, 6 if CARDS[i][0] == o else 0, Hud.HOT))
	go.disabled = false


func _begin() -> void:
	var n := name_in.text.strip_edges() if name_in.text.strip_edges() != "" else name_in.placeholder_text
	var c := call_in.text.strip_edges() if call_in.text.strip_edges() != "" else call_in.placeholder_text
	Game.reset_note = false
	Game.new_game(origin, n, c, Color(SUITS[suit]))
	var layer := CanvasLayer.new()
	add_child(layer)
	var s := Story.new()
	s.pages = Story.ORIGINS[origin]
	s.done = func() -> void:
		match origin:
			"wealthy": Game.go("hangar")
			"scavenger": Game.go("explore")
			"military": Game.go("manual")
	layer.add_child(s)
