extends Node3D
## Main menu: your mech standing in this world, and where to take it.

var model: MechModel
var cam: Camera3D
var ui: Control
var col: VBoxContainer
var t := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var we := WorldEnvironment.new()
	we.environment = Look.environment()
	add_child(we)
	add_child(Look.sun())
	var land := RaidMap.make(12)
	land.biome = "dunes"
	add_child(land)
	model = MechModel.new()
	add_child(model)
	var at := Vector3(6, land.height(6, 100), 100)
	model.position = at
	model.rotation.y = deg_to_rad(208)
	model.live = false
	model.build(Game.build(), Game.paint)
	model.plant()
	cam = Camera3D.new()
	cam.fov = 48
	add_child(cam)
	cam.look_at_from_position(at + Vector3(4, 2.6, 19), at + Vector3(-2.5, 7.6, 0))

	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := Ui.label("ERA OF ASTRA'S", 118, Hud.INK, true)
	title.position = Vector2(76, 44)
	title.add_theme_color_override("font_outline_color", Color("#0d121b"))
	title.add_theme_constant_override("outline_size", 14)
	ui.add_child(title)
	col = VBoxContainer.new()
	col.position = Vector2(80, 190)
	col.custom_minimum_size.x = 440
	col.add_theme_constant_override("separation", 10)
	ui.add_child(col)
	page(Game.menu_page)


func _process(dt: float) -> void:
	t += dt
	model.torso_yaw = sin(t * 0.35) * 0.35
	model.torso_pitch = sin(t * 0.22) * 0.06
	model.pose(dt)


func _row(title: String, sub: String, cb: Callable, main := false, on := true) -> void:
	var b := Ui.button(title + ("\n" + sub if sub else ""), cb, main, 27)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = not on
	col.add_child(b)


func page(p: String) -> void:
	Game.menu_page = p
	for c in col.get_children():
		col.remove_child(c)
		c.queue_free()
	var st := Parts.stats(Game.build())
	var ok: bool = st.ok
	if Game.pilot.is_empty():
		p = "new"
	match p:
		"new":
			if Game.reset_note:
				col.add_child(_tag("The Dolls changed everything. Old saves could not come along", Hud.SUN))
			_row("New Reclaimer", "Choose who you were before the Astra", func() -> void: Game.go("create"), true)
			_row("Field manual", "What every Reclaimer is told", func() -> void: Game.go("manual"))
			_row("Options", "", func() -> void: Ui.options(ui))
			_row("Quit", "", func() -> void: get_tree().quit())
		"main":
			var known: int = Game.world.done.size()
			_row("Explore", ("Continue this world, %d %s cleared" % [known, "site" if known == 1 else "sites"]) if known > 0 else "Out past the guns. Nobody has walked this land yet", func() -> void: Game.go("explore"), true, ok)
			if known > 0:
				_row("New world", "Same Oasis, everything around it changes", func() -> void:
					Game.new_world()
					Game.save_game()
					Game.go("explore"), false, ok)
			_row("Raids", "Against Dolls or Reclaimers, on a new map each time", func() -> void: page("raids"))
			_row("Online", "Duel or explore together over LAN or the internet", func() -> void: Game.go("online"), false, ok)
			_row("Hangar", "%d scrap, %d %s" % [Game.scrap, Game.bays.size(), "Astra" if Game.bays.size() == 1 else "Astras"], func() -> void: Game.go("hangar"))
			_row("Training yard", "Run the course again", func() -> void: Game.start_raid("training"), false, ok)
			_row("Field manual", "", func() -> void: Game.go("manual"))
			_row("Options", "", func() -> void: Ui.options(ui))
			_row("Quit", "", func() -> void: get_tree().quit())
			col.add_child(_tag("Reclaimer %s" % Game.pilot.get("callsign", ""), Hud.INK))
			if not ok:
				col.add_child(_tag(st.why + ". Fix it in the hangar", Hud.SUN))
		"raids":
			col.add_child(Ui.choice("", ["City", "Random crater"], 0 if Game.options.map == "city" else 1, func(i: int) -> void:
				Game.options.map = ["city", "crater"][i]
				Game.save_game()))
			_row("Practice range", "Doll husks in the dead city. They never hit back", func() -> void: Game.start_raid("practice"), false, ok)
			col.add_child(_tag("Doll raid: three waves of platoons. Disabled captains come home", Hud.INK))
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			for i in range(1, 6):
				var b := Ui.button("Tier %d" % i, func() -> void: Game.start_raid("raid", i), i == Game.raids_open, 25)
				b.disabled = i > Game.raids_open or not ok
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				h.add_child(b)
			col.add_child(h)
			col.add_child(_tag("Reclaimer raids: AI pilots for now", Hud.INK))
			var champion := Game.ladder >= Parts.RIVALS.size()
			var r: Dictionary = Parts.RIVALS[mini(Game.ladder, Parts.RIVALS.size() - 1)]
			_row("Ranked duel", ("Rematch: " if champion else "Rank %d: " % r.rank) + "%s in %s" % [r.pilot, r.mech], func() -> void: Game.start_raid("duel"), false, ok)
			_row("3 v 3", "Two hired Reclaimers on your side", func() -> void: Game.start_raid("skirmish"), false, ok)
			_row("Back", "", func() -> void: page("main"))


func _tag(s: String, c: Color) -> Label:
	var l := Ui.label(s, 24, c)
	l.add_theme_color_override("font_outline_color", Color("#0d121b"))
	l.add_theme_constant_override("outline_size", 9)
	return l
