extends Node3D
## The garage: swap parts, see what the change costs, pick a fight.

const PAINTS := [["#f1ede2", "#ff5a36"], ["#2d3b52", "#ffc53d"], ["#c23b3b", "#f1ede2"], ["#3f8f82", "#f3dfb3"], ["#7a6bb8", "#e9e4f5"], ["#3a3f3a", "#a9d65c"]]
const ROWS := [
	["carried", "Weight", "t", 1], ["draw", "Power draw", "", 1], ["hp", "Total armour", "", 0], ["plating", "Plating", "%", 0], ["agility", "Agility", "%", 0], ["speed", "Top speed", "km/h", 0],
	["dash", "Quick boost", "m/s", 0], ["torso_rate", "Aim speed", "°/s", 0], ["balance", "Balance", "", 0],
	["energy", "Energy", "", 0], ["cooling", "Cooling", "/s", 0], ["heat_cap", "Heat limit", "", 0], ["sensor", "Sensors", "m", 0], ["cone", "Tracking cone", "°", 0], ["aim_help", "Aim help", "°", 0],
]

var slot := "body"
var preview := {}
var model: MechModel
var turn := deg_to_rad(205)
var spin := 0.0
var cam: Camera3D
var ui: Control
var slot_box: VBoxContainer
var part_box: VBoxContainer
var stat_box: VBoxContainer
var bay_box: HBoxContainer
var scrap_label: Label
var warn: Label
var launch: Array[Button] = []
var note: Label
var drag := false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_room()
	model = MechModel.new()
	model.live = false
	add_child(model)
	_rebuild_model()
	_layout()
	refresh()
	if Game.report:
		_show_report()


func _room() -> void:
	var we := WorldEnvironment.new()
	var e := Look.environment(0.0)
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#27323f")
	e.ambient_light_color = Color("#8aa3c8")
	e.ambient_light_energy = 0.55
	we.environment = e
	add_child(we)
	var s := Look.sun()
	s.rotation_degrees = Vector3(-48, 32, 0)
	s.directional_shadow_max_distance = 70
	add_child(s)
	var k := MeshKit.new()
	k.block(Vector3(0, -0.5, 0), Vector3(90, 1, 70), MeshKit.MAIN, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.01)
	k.tube(Vector3(0, 0.02, 0), 8.6, 8.2, 0.7, MeshKit.DARK, Vector3.ZERO, 12)
	k.tube(Vector3(0, 0.38, 0), 7.6, 7.6, 0.1, MeshKit.TRIM, Vector3.ZERO, 12)
	k.tube(Vector3(0, 0.42, 0), 7.1, 7.1, 0.1, MeshKit.METAL, Vector3.ZERO, 12)
	k.block(Vector3(0, 13, -20), Vector3(90, 28, 1), MeshKit.MAIN, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.01)
	for i in 7:
		var x := (i - 3) * 12.0
		k.block(Vector3(x, 13, -18.8), Vector3(1.6, 28, 1.8), MeshKit.DARK)
		if i < 6:
			k.block(Vector3(x + 6, 19, -19.2), Vector3(6, 0.5, 0.6), MeshKit.GLOW)
			k.block(Vector3(x + 6, 3.0, -18.6), Vector3(8.6, 5.5, 1.4), MeshKit.METAL, Vector3.ZERO, Vector2(0.96, 1))
	k.mirror = true
	k.block(Vector3(10.4, 7, -4), Vector3(1.4, 14, 1.6), MeshKit.DARK)          # gantry
	k.block(Vector3(8.8, 10.5, -4), Vector3(4.4, 0.8, 1.2), MeshKit.DARK)
	k.block(Vector3(6.8, 10.5, -3.4), Vector3(0.7, 1.4, 1.8), MeshKit.METAL)
	k.block(Vector3(16, 1.6, -9), Vector3(5, 3.2, 4), MeshKit.DARK)
	k.block(Vector3(15, 4.2, -9.4), Vector3(3, 2, 3), MeshKit.PALE)
	var mi := MeshInstance3D.new()
	mi.mesh = k.commit()
	mi.material_override = MeshKit.material(["#54647a", "#ff5a36", "#2f3a4a", "#ffdf9a", "#d9cfb8", "#75859a"])
	add_child(mi)
	cam = Camera3D.new()
	cam.fov = 34
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 9.0, 33), Vector3(0, 5.6, 0))
	cam.h_offset = 0.6


func _rebuild_model() -> void:
	var b := Game.build()
	for s in preview:
		b[s] = preview[s]
	model.position.y = 0.45
	model.rotation.y = turn
	model.ragged = false
	model.build(b, Game.paint)
	model.plant()


func _process(dt: float) -> void:
	spin = lerpf(spin, 0.0 if drag else 0.12, dt * 2.0)
	turn += spin * dt
	model.rotation.y = turn
	for L in model.legs:
		L.foot = model._ground(model.global_transform * (L.home as Vector3))
	model.torso_yaw = sin(Time.get_ticks_msec() * 0.0005) * 0.18
	model.pose(dt)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		drag = e.pressed
	elif e is InputEventMouseMotion and drag:
		turn += e.relative.x * 0.008
		spin = 0.0
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		cam.fov = clampf(cam.fov + (-2.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 2.0), 20.0, 46.0)


# ------------------------------------------------------------------ layout

func _layout() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)

	var head := VBoxContainer.new()
	head.position = Vector2(40, 22)
	head.add_theme_constant_override("separation", -8)
	head.add_child(Ui.label("OASIS HANGAR" if not Game.designing else "COMMISSION YOUR ASTRA", 52, Hud.INK, true))
	var rank := "Champion" if Game.ladder >= Parts.RIVALS.size() else ("Unranked" if Game.ladder == 0 else "Rank %d" % (6 - Game.ladder))
	var who: String = Game.pilot.get("callsign", "Reclaimer")
	if Game.designing:
		head.add_child(Ui.label("Money is no object, this once. Everything you fit is yours", 21, Hud.SUN))
	else:
		scrap_label = Ui.label("", 21, Hud.SUN, true)
		head.add_child(Ui.label("Reclaimer %s     %s     Trips %d     Astras reclaimed %d" % [who, rank, Game.record.hunts, Game.record.bodies], 20, Color(Hud.INK, 0.8)))
		head.add_child(scrap_label)
	ui.add_child(head)

	bay_box = HBoxContainer.new()
	bay_box.add_theme_constant_override("separation", 8)
	bay_box.position = Vector2(560, 40)
	ui.add_child(bay_box)

	var left := Ui.panel()
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 40; left.offset_top = 150; left.offset_bottom = -150; left.offset_right = 510
	ui.add_child(left)
	var lv := HBoxContainer.new()
	lv.add_theme_constant_override("separation", 14)
	left.add_child(lv)
	slot_box = VBoxContainer.new()
	slot_box.custom_minimum_size.x = 124
	slot_box.add_theme_constant_override("separation", 4)
	lv.add_child(slot_box)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_child(sc)
	part_box = VBoxContainer.new()
	part_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	part_box.add_theme_constant_override("separation", 6)
	sc.add_child(part_box)

	var right := Ui.panel()
	right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -390; right.offset_top = 40; right.offset_bottom = -150; right.offset_right = -40
	ui.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 9)
	right.add_child(rv)
	stat_box = VBoxContainer.new()
	stat_box.add_theme_constant_override("separation", 5)
	rv.add_child(stat_box)
	warn = Ui.label("", 21, Hud.HOT, true)
	warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(warn)
	note = Ui.label("", 20, Color(Hud.INK, 0.85))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	note.custom_minimum_size = Vector2(300, 80)
	rv.add_child(note)
	var ph := HBoxContainer.new()
	ph.add_child(Ui.label("Paint  ", 20, Color(Hud.INK, 0.8)))
	for p: Array in PAINTS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(34, 30)
		for st in ["normal", "hover", "pressed"]:
			var sb := Ui.box(Color(p[0]), 0)
			sb.border_width_bottom = 10
			sb.border_color = Color(p[1])
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func() -> void:
			Game.paint = p
			Game.save_game()
			Sfx.ui("click")
			_rebuild_model())
		ph.add_child(b)
	rv.add_child(ph)

	var bot := HBoxContainer.new()
	bot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot.offset_left = 40; bot.offset_right = -40; bot.offset_top = -126; bot.offset_bottom = -34
	bot.add_theme_constant_override("separation", 14)
	ui.add_child(bot)
	if Game.designing:
		var go := Ui.button("REVEAL MY ASTRA\nFinish the commission", func() -> void:
			Game.finish_design()
			Game.go("reveal"), true, 25)
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bot.add_child(go)
		launch.append(go)
		return
	for d: Array in [
		["explore", "EXPLORE", "Out through the Oasis gates", true],
		["raids", "RAIDS", "Dolls or Reclaimers", false],
	]:
		var b := Ui.button("%s\n%s" % [d[1], d[2]], func() -> void: _leave(d[0]), d[3], 25)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bot.add_child(b)
		launch.append(b)
	bot.add_child(Ui.button("Main menu", func() -> void: _leave("menu")))


func _leave(to: String) -> void:
	Game.menu_page = "raids" if to == "raids" else "main"
	Game.go("explore" if to == "explore" else "menu")


func _fill_bays() -> void:
	_clear(bay_box)
	if Game.designing:
		return
	for i in Game.bays.size():
		var fam: String = Parts.DB[Game.find_part(Game.bays[i].body).get("id", "medium_body")].family
		var b := Ui.button("%d  %s" % [i + 1, Parts.FRAME_NAMES.get(fam, "Astra")], func() -> void:
			Game.bay = i
			Game.save_game()
			preview = {}
			refresh()
			_rebuild_model(), false, 22)
		if i == Game.bay:
			b.add_theme_stylebox_override("normal", Ui.box(Ui.ROW_HOT, 10, 5, Hud.HOT))
		bay_box.add_child(b)
	var more := Ui.label("  Reclaim a captain for another bay" if Game.bays.size() < Game.MAX_BAYS else "", 18, Color(Hud.INK, 0.7))
	bay_box.add_child(more)


func refresh() -> void:
	if scrap_label:
		scrap_label.text = "%d scrap" % Game.scrap
	_fill_bays()
	_fill_slots()
	_fill_parts()
	_fill_stats()


func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _fill_slots() -> void:
	_clear(slot_box)
	for s: String in Parts.SLOTS:
		var b := Ui.button(Parts.SLOT_NAMES[s], func() -> void:
			slot = s
			preview = {}
			refresh(), false, 20)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if s == slot:
			b.add_theme_stylebox_override("normal", Ui.box(Ui.ROW_HOT, 10, 5, Hud.HOT))
		slot_box.add_child(b)


func _fill_parts() -> void:
	_clear(part_box)
	var cur: Dictionary = Game.build()[slot]
	if Game.locked:
		var l := Ui.label("Military issue. Nothing on this Astra may be changed until you reclaim an Astra of your own: disable a captain and bring it home.", 21, Hud.SUN)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 300
		part_box.add_child(l)
		part_box.add_child(_row(cur.id, cur, 1, true, ""))
		_describe(cur.id)
		return
	var seen := {}
	var rows: Array = []
	if Game.designing:
		for id: String in Parts.DB:
			if Parts.slot_accepts(slot, id) and id not in Parts.EMPTY.values() and id != "doll_core" and (slot != "body" or Parts.is_doll(id)):
				rows.append([id, cur if id == cur.id else {"id": id, "q": 1.0}, 1, ""])
	else:
		for p in Game.parts:
			if not Parts.slot_accepts(slot, p.id) or seen.has(p.id) or p.id in Parts.EMPTY.values():
				continue
			seen[p.id] = true
			var best := Game.best_spare(p.id, slot)
			if p.id == cur.id:
				best = cur
			var count := Game.parts.filter(func(q: Dictionary) -> bool: return q.id == p.id).size()
			rows.append([p.id, best, count, ""])
	if Parts.EMPTY.has(slot):
		rows.append([Parts.EMPTY[slot], {}, 1, ""])
	if not Game.designing and slot != "body":
		var shop := Parts.DB.keys().filter(func(id: String) -> bool: return Parts.slot_accepts(slot, id) and Parts.DB[id].has("price") and not seen.has(id))
		shop.sort_custom(func(a: String, b: String) -> bool: return Parts.DB[a].price < Parts.DB[b].price)
		if not shop.is_empty():
			rows.append(["", {}, 0, "WORKSHOP"])
			for id: String in shop:
				rows.append([id, {"id": id, "q": 1.0}, 0, "buy"])
	elif slot == "body" and not Game.designing:
		rows.append(["", {}, 0, "Doll frames cannot be bought. Every body is a captain someone brought home."])
	for r: Array in rows:
		if r[0] == "":
			var l := Ui.label(r[3], 22 if r[3] == "WORKSHOP" else 19, Hud.SUN, r[3] == "WORKSHOP")
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 300
			part_box.add_child(l)
			continue
		part_box.add_child(_row(r[0], r[1], r[2], r[0] == cur.id, r[3]))
	_describe(cur.id)


func _row(id: String, have: Dictionary, count: int, on: bool, mode: String) -> Button:
	var d: Dictionary = Parts.DB[id]
	var sub := "%s t   %d power" % [String.num(d.mass, 1), d.draw]
	if d.type == "reactor":
		sub = "%s t   gives %d power" % [String.num(d.mass, 1), d.output]
	if mode == "buy":
		sub = "%d scrap   %s" % [d.price, sub]
	elif have.is_empty() and not id in Parts.EMPTY.values():
		sub = "already on this Astra"
	elif d.hp > 1.0 and not Game.designing:
		sub += "   %d%%" % roundi(have.get("q", 1.0) * 100)
	if count > 1:
		sub += "   x%d" % count
	var b := Ui.button("%s\n%s" % [d.name, sub], func() -> void: _fit(id, mode), false, 20)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = Game.locked or (have.is_empty() and not id in Parts.EMPTY.values()) or (mode == "buy" and not Game.can_buy(id))
	if on:
		b.add_theme_stylebox_override("normal", Ui.box(Ui.ROW_HOT, 10, 5, Hud.GOOD))
		b.add_theme_stylebox_override("disabled", Ui.box(Ui.ROW_HOT, 10, 5, Hud.GOOD))
	b.mouse_entered.connect(func() -> void:
		preview = {} if on or Game.locked else {slot: have if not have.is_empty() else {"id": id, "q": 1.0}}
		_fill_stats()
		_describe(id))
	b.mouse_exited.connect(func() -> void:
		preview = {}
		_fill_stats())
	return b


func _describe(id: String) -> void:
	var d: Dictionary = Parts.DB[id]
	var t: String = d.note
	match d.get("feed", ""):
		"mag": t += "\n\nMagazine of %d, %s s to change." % [d.mag, String.num(d.reload, 1)]
		"shell": t += "\n\nHolds %d, loads one every %s s, and can fire in between." % [d.mag, String.num(d.reload, 1)]
		"cell": t += "\n\nFed by the reactor: %d energy a shot." % d.energy
	if d.has("belt") and d.type == "arm":
		t += " With an Ammo Drum it never reloads."
	if d.get("handling", 1.0) != 1.0:
		t += " Aim speed %d%% while it is up." % roundi(d.handling * 100)
	match d.get("kind", ""):
		"gun", "rail", "missile", "mortar":
			t += "\n\n%d damage%s, knocks balance by %d." % [d.dmg, (" x %d" % d.get("pellets", d.get("burst", 1))) if d.has("pellets") or d.has("burst") else "", roundi(d.stagger * d.get("pellets", 1))]
		"melee":
			t += "\n\n%d damage on a heavy, %d on a light, %d on a simple cut beside a gun." % [roundi(d.dmg * 1.3), roundi(d.dmg * 0.55), roundi(d.dmg * 0.5)]
	note.text = t


func _fit(id: String, mode := "") -> void:
	if Game.locked:
		Sfx.ui("deny")
		return
	if Game.designing and not id in Parts.EMPTY.values() and Game.best_spare(id, slot).is_empty():
		Game.add_part(id, 1.0)
	if mode == "buy":
		if not Game.buy(id):
			Sfx.ui("deny")
			return
		Sfx.ui("win", -12.0, 2.0)
	if Game.equip(slot, id):
		Sfx.ui("equip")
		preview = {}
		refresh()
		_rebuild_model()
	else:
		Sfx.ui("deny")


func _fill_stats() -> void:
	_clear(stat_box)
	var now := Parts.stats(Game.build())
	var b := Game.build()
	for s in preview:
		b[s] = preview[s]
	var next := Parts.stats(b)
	stat_box.add_child(Ui.label("Build", 28, Hud.INK, true))
	for r: Array in ROWS:
		var h := HBoxContainer.new()
		var l := Ui.label(r[1], 21, Color(Hud.INK, 0.8))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var k: float = 3.6 if r[0] == "speed" else (100.0 if r[0] in ["plating", "agility"] else 1.0)
		var v: float = next[r[0]] * k
		var d: float = v - now[r[0]] * k
		var fine: bool = r[0] == "aim_help"
		if absf(d) >= (0.01 if fine else 0.5):
			var good: bool = (d < 0.0) if r[3] == 1 else (d > 0.0)
			h.add_child(Ui.label(("%+.2f  " % d) if fine else ("%+d  " % roundi(d)), 21, Hud.GOOD if good else Hud.HOT))
		var t := ("%.2f" % v if v > 0.0 else "none") if fine else str(roundi(v))
		var c := Hud.INK
		if r[0] == "carried":
			t += " / %d" % next.load
			c = Hud.HOT if next.load_ratio > 1.0 else Hud.INK
		elif r[0] == "draw":
			t += " / %d" % next.output
			c = Hud.HOT if next.draw > next.output else Hud.INK
		h.add_child(Ui.label(t + (" " + r[2] if r[2] and r[0] != "carried" and t != "none" else (" t" if r[0] == "carried" else "")), 21, c, true))
		stat_box.add_child(h)
	var w := ""
	if not next.ok:
		w = next.why
	elif next.load_ratio > 1.0:
		w = "Overloaded: slow and clumsy"
	elif next.idle_rack:
		w = "No hand to carry the weapons in the rack"
	elif next.imbalance > 0.3:
		w = "Uneven arms: balance comes back slowly"
	warn.text = w
	warn.add_theme_color_override("font_color", Hud.HOT if not next.ok else Hud.SUN)
	for x in launch:
		x.disabled = not now.ok


func _show_report() -> void:
	var r := Game.report
	Game.report = {}
	var v := Ui.modal(ui)
	v.add_child(Ui.label(r.title, 46, Hud.GOOD if r.good else Hud.HOT, true))
	v.add_child(Ui.label(r.get("sub", ""), 23))
	var tally := {}
	for g in r.get("gained", []):
		tally[g.id] = tally.get(g.id, 0) + 1
	for id in tally:
		v.add_child(Ui.label("%s%s" % [Parts.DB[id].name, "  x%d" % tally[id] if tally[id] > 1 else ""], 23, Hud.SUN))
	v.add_child(Ui.button("To the hangar", func() -> void: Ui.close(v), true))
