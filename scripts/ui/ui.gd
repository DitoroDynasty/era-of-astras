class_name Ui
extends RefCounted
## Small factory for menu widgets, so the pause menu and the hangar match.

const NAVY := Color(0.06, 0.08, 0.115, 0.90)
const ROW := Color(0.13, 0.165, 0.22, 0.92)
const ROW_HOT := Color(0.20, 0.25, 0.32, 0.96)


static func box(c: Color, pad := 0, left := 0, edge := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_content_margin_all(pad)
	s.border_width_left = left
	s.border_color = edge
	s.anti_aliasing = true
	return s


static func panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(NAVY, 22))
	return p


static func label(t: String, size := 22, c := Hud.INK, strong := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	if strong:
		l.add_theme_font_override("font", preload("res://fonts/BarlowCondensed-Bold.ttf"))
	return l


static func button(t: String, cb: Callable, main := false, size := 24) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_font_override("font", preload("res://fonts/BarlowCondensed-Bold.ttf") if main else preload("res://fonts/BarlowCondensed-Medium.ttf"))
	var base := Hud.HOT if main else ROW
	var over := Hud.HOT.lightened(0.15) if main else ROW_HOT
	for st: Array in [["normal", base], ["hover", over], ["pressed", over.darkened(0.15)], ["disabled", Color(ROW, 0.5)]]:
		var s := box(st[1], 10)
		s.content_margin_left = 16
		s.content_margin_right = 16
		b.add_theme_stylebox_override(st[0], s)
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.set_border_width_all(2)
	f.border_color = Hud.INK
	b.add_theme_stylebox_override("focus", f)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, Color("#1a0f0c") if main else Hud.INK)
	b.add_theme_color_override("font_disabled_color", Color(Hud.INK, 0.4))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(func() -> void: Sfx.ui("click"))
	b.pressed.connect(cb)
	return b


static func slider(t: String, lo: float, hi: float, v: float, cb: Callable) -> Control:
	var h := HBoxContainer.new()
	var l := label(t, 21)
	l.custom_minimum_size.x = 130
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = v
	s.custom_minimum_size = Vector2(200, 28)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(cb)
	h.add_child(s)
	return h


## A row of choices where exactly one is on.
static func choice(t: String, names: Array, now: int, cb: Callable) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	if t:
		var l := label(t, 21)
		l.custom_minimum_size.x = 130
		h.add_child(l)
	var all: Array[Button] = []
	for i in names.size():
		var b := button(names[i], func() -> void: pass, false, 21)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		all.append(b)
		h.add_child(b)
	var paint := func(on: int) -> void:
		for i in all.size():
			all[i].add_theme_stylebox_override("normal", box(ROW_HOT if i == on else ROW, 10, 5 if i == on else 0, Hud.GOOD))
	paint.call(now)
	for i in all.size():
		all[i].pressed.connect(func() -> void:
			paint.call(i)
			cb.call(i))
	return h


static func settings(v: VBoxContainer) -> void:
	v.add_child(choice("Enemy skill", ["Rookie", "Pilot", "Ace"], int(Game.options.difficulty), func(i: int) -> void: Game.options.difficulty = i))
	v.add_child(slider("Volume", 0.0, 1.0, Game.options.volume, func(x: float) -> void: Game.options.volume = x; Game.apply_volume()))
	v.add_child(slider("Mouse speed", 0.2, 3.0, Game.options.sens, func(x: float) -> void: Game.options.sens = x))
	for o: Array in [["Invert look up and down", "invert"]]:
		var c := CheckButton.new()
		c.text = o[0]
		c.add_theme_font_size_override("font_size", 21)
		c.button_pressed = Game.options[o[1]]
		c.toggled.connect(func(on: bool) -> void: Game.options[o[1]] = on)
		v.add_child(c)


## Dimmed full-screen dialog. Returns the column to fill; close it with close().
static func modal(parent: Control) -> VBoxContainer:
	var veil := ColorRect.new()
	veil.color = Color(0.03, 0.04, 0.06, 0.72)
	parent.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	veil.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := panel()
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 430
	v.add_theme_constant_override("separation", 10)
	v.set_meta("veil", veil)
	p.add_child(v)
	return v


static func close(v: VBoxContainer) -> void:
	Game.save_game()
	v.get_meta("veil").queue_free()


static func options(parent: Control) -> void:
	var v := modal(parent)
	v.add_child(label("Options", 38, Hud.INK, true))
	settings(v)
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	v.add_child(button("Leave fullscreen" if full else "Fullscreen", func() -> void:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		close(v)))
	var wipe := button("Start over", func() -> void: pass)
	wipe.pressed.connect(func() -> void:
		if wipe.text == "Start over":
			wipe.text = "Delete all progress? Press again"
		else:
			Game._blank()
			Game.save_game()
			Game.go("menu"))
	v.add_child(wipe)
	v.add_child(button("Close", func() -> void: close(v), true))
