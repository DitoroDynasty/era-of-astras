class_name Hud
extends Control
## Cockpit instruments, drawn by hand each frame. All sizes are in 1600x900 design units.

const INK := Color("#f4efe2")
const HOT := Color("#ff5a36")
const SUN := Color("#ffc53d")
const GOOD := Color("#7dffcf")
const ICE := Color("#7fd4ff")
const BACK := Color(0.055, 0.075, 0.11, 0.80)
const LINE := Color(0.96, 0.94, 0.89, 0.30)

var mission: Mission
var font: Font = preload("res://fonts/BarlowCondensed-Medium.ttf")
var bold: Font = preload("res://fonts/BarlowCondensed-Bold.ttf")

var _toasts: Array = []        # [text, color, age]
var _banner := []              # [title, sub, color, age, life]
var _hit := 0.0
var _hit_core := false
var _hurts: Array = []         # [world dir, age, size]
var _help := false
var _menu: Control
var _alarm := 0.0
var _locked_was := false
var _dmg_text: Array = []      # [world pos, amount, age, core]


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func toast(text: String, c := INK) -> void:
	_toasts.push_front([text, c, 0.0])
	if _toasts.size() > 4:
		_toasts.pop_back()


func banner(title: String, sub := "", c := INK, life := 4.0) -> void:
	_banner = [title, sub, c, 0.0, life]


func mark_hit(m: Mech, comp: String, dmg: float) -> void:
	_hit = 1.0
	_hit_core = comp == "body"
	if dmg >= 15.0:
		_dmg_text.append([m.comp_pos(comp) + Fx.rnd(0.8), dmg, 0.0, _hit_core])
		if _dmg_text.size() > 24:
			_dmg_text.pop_front()


func mark_hurt(from: Vector3, dmg: float) -> void:
	_hurts.append([from, 0.0, clampf(dmg / 80.0, 0.4, 1.6)])


func show_help(on: bool) -> void:
	_help = on
	get_tree().paused = on and not Net.online
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(e: InputEvent) -> void:
	if _chat_edit:
		# typing: Esc closes the line, everything else goes to it
		if e.is_action_pressed("menu"):
			_close_chat()
			get_viewport().set_input_as_handled()
		return
	if Net.online and e.is_action_pressed("chat") and _menu == null and not _help:
		_open_chat()
		get_viewport().set_input_as_handled()
		return
	if _help:
		if (e is InputEventKey or e is InputEventMouseButton) and e.is_pressed() and not e.is_echo():
			show_help(false)
			get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("help") and _menu == null:
		show_help(true)
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("menu"):
		_toggle_menu()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_inside_tree() and _menu == null and not _help and not mission.over and DisplayServer.get_name() != "headless" and not OS.has_environment("ASTRA_TEST"):
		_toggle_menu()


func _toggle_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if mission.over:
		return
	get_tree().paused = not Net.online      # online the fight goes on while you look at the menu
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu = Ui.panel()
	add_child(_menu)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.custom_minimum_size = Vector2(360, 0)
	_menu.add_child(v)
	v.add_child(Ui.label("MENU" if Net.online else "PAUSED", 40, INK, true))
	v.add_child(Ui.button("Resume", _toggle_menu, true))
	v.add_child(Ui.button("Controls", func() -> void: _toggle_menu(); show_help(true)))
	Ui.settings(v)
	if Net.online:
		v.add_child(Ui.button("Leave the session", func() -> void:
			get_tree().paused = false
			Net.close()
			Game.go("menu")))
	else:
		v.add_child(Ui.button("Give up and return to hangar", func() -> void:
			get_tree().paused = false
			Game.finish({"good": false, "title": "Withdrew", "sub": "The haul was left behind"})))
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.grow_vertical = Control.GROW_DIRECTION_BOTH


func _process(dt: float) -> void:
	if not get_tree().paused:
		_hit = maxf(0.0, _hit - dt * 5.0)
		for t in _toasts: t[2] += dt
		_toasts = _toasts.filter(func(t: Array) -> bool: return t[2] < 4.5)
		for h in _hurts: h[1] += dt
		_hurts = _hurts.filter(func(h: Array) -> bool: return h[1] < 0.9)
		for d in _dmg_text: d[2] += dt
		_dmg_text = _dmg_text.filter(func(d: Array) -> bool: return d[2] < 0.8)
		if _banner:
			_banner[3] += dt
			if _banner[3] > _banner[4]:
				_banner = []
		var p := mission.player
		_alarm -= dt
		if p.alive() and p.heat > p.st.heat_cap * 0.82 and _alarm <= 0.0:
			_alarm = 0.35 if p.over_limit() else 0.8
			Sfx.ui("alarm", -14.0)
		var full: bool = p.tracking
		if full and not _locked_was:
			Sfx.ui("lock", -12.0)
		_locked_was = full
	queue_redraw()


# ------------------------------------------------------------------ drawing helpers

func text(p: Vector2, s: String, size_: int, c := INK, align := 0, strong := false) -> void:
	var f := bold if strong else font
	if align != 0:
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
		p.x -= w if align == 2 else w * 0.5
	draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 7, Color(0.04, 0.05, 0.08, 0.92 * c.a))
	draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, c)


## Same lettering on another canvas (the map).
func text_on(c: Control, p: Vector2, s: String, size_: int, col: Color) -> void:
	c.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 7, Color(0.04, 0.05, 0.08, 0.92))
	c.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, col)


func bar(r: Rect2, k: float, c: Color) -> void:
	draw_rect(r, BACK)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0, 1), r.size.y)), c)


func shade(k: float) -> Color:
	return HOT if k < 0.3 else (SUN if k < 0.65 else INK)


## Returns [on screen, position]. Points behind the camera are pushed to the edge.
func project(w: Vector3) -> Array:
	var cam := mission.camera.cam
	return [not cam.is_position_behind(w), cam.unproject_position(w)]


func _draw() -> void:
	if mission == null or mission.player == null:
		_chat_lines()
		return
	var p := mission.player
	if mission.camera.cockpit and mission.camera.zoom <= 1.0 and p.alive():
		_canopy()
	if _help:
		_draw_help()
		return
	var scoped: bool = mission.camera.zoom > 1.0 and p.alive()
	if scoped:
		_scope(p)
	_world(p)
	if p.alive():
		_center(p)
		_helm(p)
		_guns(p)
		_power(p)
	_compass(p)
	_instruction()
	_objective()
	_target(p)
	_messages()
	_chat_lines()


func _canopy() -> void:
	var s := size
	var c := Color("#161c26")
	var e := Color("#2a3342")
	draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s.x * 0.17, 0), Vector2(s.x * 0.055, s.y * 0.62), Vector2(0, s.y * 0.72)]), c)
	draw_colored_polygon(PackedVector2Array([Vector2(s.x, 0), Vector2(s.x * 0.83, 0), Vector2(s.x * 0.945, s.y * 0.62), Vector2(s.x, s.y * 0.72)]), c)
	draw_colored_polygon(PackedVector2Array([Vector2(0, s.y), Vector2(0, s.y * 0.70), Vector2(s.x * 0.055, s.y * 0.62), Vector2(s.x * 0.24, s.y * 0.80), Vector2(s.x * 0.76, s.y * 0.80), Vector2(s.x * 0.945, s.y * 0.62), Vector2(s.x, s.y * 0.70), Vector2(s.x, s.y)]), c)
	draw_polyline(PackedVector2Array([Vector2(s.x * 0.17, 0), Vector2(s.x * 0.055, s.y * 0.62), Vector2(s.x * 0.24, s.y * 0.80), Vector2(s.x * 0.76, s.y * 0.80), Vector2(s.x * 0.945, s.y * 0.62), Vector2(s.x * 0.83, 0)]), e, 6.0, true)
	draw_colored_polygon(PackedVector2Array([Vector2(s.x * 0.17, 0), Vector2(s.x * 0.83, 0), Vector2(s.x * 0.80, 16), Vector2(s.x * 0.20, 16)]), c)


## Brackets, lead marker, hit numbers and capture prompts that live in the world.
func _world(p: Mech) -> void:
	for m in mission.mechs:
		if m == p or not m.alive():
			continue
		var d := m.global_position.distance_to(p.global_position)
		var focus: bool = m == p.cmd.focus
		var ally: bool = m.team == p.team
		if not focus and not ally and not m.can_be_taken():
			continue
		var pr := project(m.center())
		if not pr[0]:
			continue
		var c := ICE if ally else (GOOD if m.can_be_taken() else (HOT if p.tracking else INK))
		var r := clampf(3600.0 / maxf(d, 8.0), 20.0, 190.0) * 1.0
		if ally:
			text(pr[1] + Vector2(0, -r - 10), m.title, 18, ICE, 1)
			continue
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var q: Vector2 = pr[1] + Vector2(sx, sy) * r
				draw_line(q, q - Vector2(sx * r * 0.28, 0), c, 2.5, true)
				draw_line(q, q - Vector2(0, sy * r * 0.28), c, 2.5, true)
		if m.can_be_taken():
			text(pr[1] + Vector2(0, -r - 16), "CAPTAIN DISABLED", 26, GOOD, 1, true)
			if d > 17.0 and m.towed_by == null:
				text(pr[1] + Vector2(0, r + 26), "Get close and press E to tow, or B for a chopper", 20, GOOD, 1)
		elif focus:
			if m.captain:
				text(pr[1] + Vector2(0, -r - 14), "CAPTAIN", 22, HOT, 1, true)
			var speed := 0.0
			for s in ["arm_r", "arm_l"]:
				if p.gun_ready(s) and p.guns[s].d.kind in ["gun", "rail"]:
					speed = p.guns[s].d.speed
					break
			if speed > 0.0 and p.tracking and p.st.lead and not p.broken("head"):
				var lead := project(p.lead_point(m, speed))
				if lead[0]:
					draw_arc(lead[1], 7, 0, TAU, 20, SUN, 2.5, true)
	for t in _dmg_text:
		var pr := project(t[0] + Vector3.UP * t[2] * 3.0)
		if pr[0]:
			var c: Color = SUN if t[3] else INK
			c.a = 1.0 - pow(t[2] / 0.8, 3.0)
			text(pr[1], str(roundi(t[1])), 18 + int(clampf(t[1] / 14.0, 0, 16)), c, 1, t[1] > 80)


func _center(p: Mech) -> void:
	var c := size * 0.5
	_melee(p, c)
	# where you look
	draw_circle(c, 2.5, INK)
	# where the guns actually point
	var reach := clampf(p.eye().distance_to(p.cmd.aim), 14.0, 400.0)
	var g := project(p.eye() + p.aim_dir() * reach)
	if g[0]:
		var gp: Vector2 = g[1]
		var off := gp.distance_to(c)
		var col := INK if off < 26.0 else SUN
		draw_arc(gp, 15, 0, TAU, 32, col, 2.2, true)
		for a in 4:
			var v := Vector2.from_angle(a * PI / 2)
			draw_line(gp + v * 15, gp + v * 23, col, 2.2, true)
		if off > 26.0:
			draw_dashed_line(c, gp, Color(SUN, 0.5), 1.5, 6.0)
		if _hit > 0.0:
			for a in 4:
				var v := Vector2.from_angle(a * PI / 2 + PI / 4)
				draw_line(gp + v * (8 + 8 * _hit), gp + v * (18 + 8 * _hit), HOT if _hit_core else INK, 3.0, true)
		for s in ["arm_l", "arm_r"]:
			if p.guns[s].charge > 0.0:
				draw_arc(gp, 30, -PI / 2, -PI / 2 + TAU * p.guns[s].charge, 40, GOOD if p.guns[s].charge >= 1.0 else ICE, 4.0, true)

	# heat on the left, energy on the right, balance underneath
	var R := 150.0
	var hk: float = p.heat / p.st.heat_cap
	_gauge(c, R, PI * 0.80, PI * 1.20, hk, HOT if hk > 0.8 else SUN)
	_gauge(c, R, PI * 0.20, -PI * 0.20, p.energy / p.st.energy, ICE)
	text(c + Vector2(-R - 14, 5), "%d" % roundi(hk * 100), 20, HOT if hk > 0.8 else INK, 2, true)
	text(c + Vector2(-R - 14, 24), "heat", 16, Color(INK, 0.9), 2)
	text(c + Vector2(R + 14, 5), "%d" % roundi(p.energy), 20, INK, 0, true)
	text(c + Vector2(R + 14, 24), "energy", 16, Color(INK, 0.9), 0)
	var bk: float = p.balance / p.st.balance
	var br := Rect2(c + Vector2(-80, 132), Vector2(160, 7))
	draw_rect(br, BACK)
	draw_rect(Rect2(c + Vector2(-80 * bk, 132), Vector2(160 * bk, 7)), shade(bk))
	text(c + Vector2(0, 158), "bracing" if p.bracing else "balance", 16, GOOD if p.bracing else Color(INK, 0.9), 1)

	var warn := ""
	var wc := HOT
	match p.state:
		_:
			if p.reeling:
				warn = "OFF BALANCE  QUICK BOOST TO CATCH IT"
			elif p.venting:
				warn = "VENTING  ARMOUR OPEN"
				wc = SUN
			elif hk > 1.0:
				warn = "OVER THE LIMIT  CORE BURNING"
	if warn and (fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.36):
		text(c + Vector2(0, 200), warn, 28, wc, 1, true)
	if mission.get("use_mode"):
		var msg: String = mission.use_text()
		text(c + Vector2(0, 240), msg, 26, GOOD, 1, true)
	if mission.get("countdown") and mission.countdown > 0.0 and mission.countdown < 3.0:
		text(c + Vector2(0, -160), str(ceili(mission.countdown)), 110, INK, 1, true)

	for h in _hurts:
		var from: Vector3 = h[0]
		var rel := Basis(Vector3.UP, -mission.camera.yaw) * from
		var a := atan2(rel.x, -rel.z) - PI / 2
		var col := HOT
		col.a = 1.0 - h[1] / 0.9
		draw_arc(c, 205, a - 0.16 * h[2], a + 0.16 * h[2], 14, col, 7.0, true)


func _gauge(c: Vector2, r: float, a0: float, a1: float, k: float, col: Color) -> void:
	draw_arc(c, r, a0, a1, 36, BACK, 11.0, true)
	k = clampf(k, 0.0, 1.0)
	if k > 0.01:
		draw_arc(c, r, a0, lerpf(a0, a1, k), 36, col, 7.0, true)


## Bottom left: speed and how you are moving, legs against torso, own damage.
func _helm(p: Mech) -> void:
	var o := Vector2(40, size.y - 40)
	draw_rect(Rect2(o.x - 14, o.y - 190, 432, 206), Color(BACK, 0.55))
	var mode := "walking"
	var mc := INK
	if p.reeling:
		mode = "skidding"; mc = HOT
	elif p.assaulting:
		mode = "assault"; mc = SUN
	elif not p.on_ground:
		mode = "airborne"; mc = ICE
	elif p.bracing:
		mode = "braced"; mc = GOOD
	elif mission.pp and mission.pp.glide:
		mode = "gliding" if p.st.jets else "running"; mc = ICE
	text(o + Vector2(4, -156), mode, 24, mc, 0, true)
	text(o + Vector2(4, -4), "%d" % roundi(p.velocity.length() * 3.6), 52, INK, 0, true)
	text(o + Vector2(4, -50), "km/h", 17, Color(INK, 0.9))
	# legs and torso, seen from above, relative to the view
	var c := o + Vector2(196, -94)
	draw_circle(c, 74, BACK)
	var la := -(p.rotation.y - mission.camera.yaw) - PI / 2
	var ta := la - p.torso_yaw
	var arc := deg_to_rad(p.st.torso_arc)
	draw_arc(c, 74, la - arc, la + arc, 48, LINE, 3.0, true)
	draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(ta - 0.32) * 66, c + Vector2.from_angle(ta) * 72, c + Vector2.from_angle(ta + 0.32) * 66]), Color(SUN, 0.45))
	var f := Vector2.from_angle(la)
	var s := f.orthogonal()
	draw_colored_polygon(PackedVector2Array([c + f * 44, c + s * 20 - f * 24, c - f * 10, c - s * 20 - f * 24]), INK)
	text(c + Vector2(0, 74 + 22), "legs / torso", 17, Color(INK, 0.9), 1)
	_doll(o + Vector2(348, -86), p, 1.0)


func _doll(c: Vector2, m: Mech, s: float) -> void:
	var boxes := {"head": Rect2(-11, -66, 22, 18), "body": Rect2(-20, -45, 40, 48), "arm_l": Rect2(-40, -43, 16, 48), "arm_r": Rect2(24, -43, 16, 48), "legs": Rect2(-20, 8, 40, 50), "back": Rect2(15, -64, 24, 15)}
	for k in boxes:
		if k == "back" and m.build.back.id == "empty_back":
			continue
		var r: Rect2 = boxes[k]
		r = Rect2(c + r.position * s, r.size * s)
		var q := m.ratio(k)
		draw_rect(r, BACK)
		if q > 0.0:
			var h := r.size.y * q
			draw_rect(Rect2(r.position + Vector2(0, r.size.y - h), Vector2(r.size.x, h)), Color(shade(q), 0.9))
			draw_rect(r, LINE, false, 1.5)
		else:
			draw_line(r.position, r.end, HOT, 2.5, true)
			draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), HOT, 2.5, true)


func _guns(p: Mech) -> void:
	var o := Vector2(size.x - 40, size.y - 40)
	var keys := {"arm_l": "LMB", "arm_r": "RMB", "back": "Q"}
	if p.two_hands():
		keys[p.hand_slot] = "LMB"
	var i := 0
	for s in ["back", "arm_r", "arm_l"]:
		var g: Dictionary = p.guns[s]
		if g.d.kind == "none":
			continue
		var y := o.y - i * 58
		var dead := p.broken(s)
		var c := Color(HOT, 0.8) if dead else INK
		var row := Rect2(o.x - 236, y - 8, 224, 6)
		draw_rect(Rect2(o.x - 292, y - 46, 292, 52), BACK)
		text(Vector2(o.x - 280, y - 12), keys[s], 20, Color(c, 0.7), 0, true)
		text(Vector2(o.x - 236, y - 22), g.d.name, 20, c)
		i += 1
		if dead:
			text(Vector2(o.x - 12, y - 12), "gone", 24, HOT, 2, true)
			continue
		if s == p.hand_slot and p.drawn < 1.0:
			bar(row, p.drawn, ICE)
			continue
		if g.d.kind == "melee":
			var ready: bool = p.atk.is_empty() and p.recover <= 0.0 and p.opened <= 0.0
			text(Vector2(o.x - 12, y - 16), ("guard" if p.melee_mode() == Mech.FULL else "soft") if ready else "swing", 20, INK if ready else SUN, 2)
		elif g.belt:
			# belt fed: the bar is barrel heat, not ammunition
			text(Vector2(o.x - 12, y - 14), "%d" % g.mag, 26, HOT if g.mag == 0 else INK, 2, true)
			bar(row, g.hot, HOT if g.hot > 0.85 else (SUN if g.hot > 0.6 else ICE))
		elif g.d.feed == "cell":
			text(Vector2(o.x - 12, y - 16), "reactor", 20, INK if p.energy >= g.d.energy else HOT, 2)
			bar(row, 1.0 - g.wait / g.d.rate, INK)
		else:
			text(Vector2(o.x - 12, y - 14), "%d" % g.mag, 30, HOT if g.mag == 0 else INK, 2, true)
			text(Vector2(o.x - 56, y - 18), "%d" % g.ammo, 18, Color(INK, 0.7), 2)
			if g.d.feed == "mag" and g.reload > 0.0:
				bar(row, 1.0 - g.reload / g.d.reload, SUN)
			else:
				var w: float = 224.0 / g.d.mag
				for n in g.d.mag:
					var part: float = 1.0 if n < g.mag else (1.0 - g.reload / g.d.reload if n == g.mag and g.reload > 0.0 else 0.0)
					draw_rect(Rect2(row.position.x + n * w, row.position.y, maxf(1.0, w - (2.0 if g.d.mag < 40 else 0.0)), 6), BACK)
					if part > 0.0:
						draw_rect(Rect2(row.position.x + n * w, row.position.y, maxf(1.0, w - (2.0 if g.d.mag < 40 else 0.0)) * part, 6), INK if part >= 1.0 else SUN)
	# what else is on the rack
	if p.rack.size() > 1 and p.hand_slot != "":
		var y := o.y - i * 58 + 2
		draw_rect(Rect2(o.x - 292, y - 14 - p.rack.size() * 25, 292, 20 + p.rack.size() * 25), Color(BACK, 0.6))
		for n in p.rack.size():
			var g: Dictionary = p.rack[p.rack.size() - 1 - n]
			if g.d.kind == "none":
				continue
			var on: bool = p.rack.size() - 1 - n == p.held_i
			var yy := y - 6 - n * 25
			text(Vector2(o.x - 280, yy), g.d.name, 20, INK if on else Color(INK, 0.6), 0, on)
			if g.d.has("mag"):
				text(Vector2(o.x - 12, yy), "%d" % g.mag, 19, INK if on else Color(INK, 0.6), 2)
		text(Vector2(o.x - 292, y - 24 - p.rack.size() * 25), "wheel or G to switch", 16, Color(INK, 0.9))


## Looking through a scope: range and nothing that aims for you.
func _scope(p: Mech) -> void:
	var c := size * 0.5
	var r := size.y * 0.44
	var ink := Color(0.02, 0.03, 0.05, 0.96)
	draw_arc(c, r + size.x * 0.5, 0, TAU, 96, ink, size.x, true)
	draw_arc(c, r, 0, TAU, 96, Color(INK, 0.5), 2.0, true)
	for v: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		draw_line(c + v * r, c + v * 60.0, Color(ink, 0.9), 3.0, true)
	for n in range(1, 6):
		draw_line(c + Vector2(-9, 60 + n * 34), c + Vector2(9, 60 + n * 34), Color(ink, 0.9), 2.0, true)
	text(c + Vector2(r * 0.52, r * 0.60), "%d m" % roundi(p.eye().distance_to(p.cmd.aim)), 26, INK, 0, true)


func _power(p: Mech) -> void:
	var c := Vector2(size.x * 0.5, size.y - 40)
	var names := {"drive": ["1", "Drive"], "guns": ["2", "Guns"], "cool": ["3", "Cooling"]}
	draw_rect(Rect2(c.x - 146, c.y - 82, 292, 96), Color(BACK, 0.55))
	var i := -1
	for k in names:
		var x := c.x + i * 96
		for n in 4:
			draw_rect(Rect2(x - 26, c.y - 34 - n * 12, 52, 8), GOOD if n < p.pips[k] else BACK)
		text(Vector2(x, c.y - 4), "%s  %s" % names[k], 18, INK, 1)
		i += 1


func _compass(p: Mech) -> void:
	var c := Vector2(size.x * 0.5, 38)
	var w := 300.0
	draw_rect(Rect2(c.x - w, c.y - 18, w * 2, 34), BACK)
	var yaw := mission.camera.yaw
	var pos := func(a: float) -> float: return wrapf(a, -PI, PI) / deg_to_rad(70) * w
	for i in 24:
		var x: float = pos.call(yaw + i * TAU / 24.0)
		if absf(x) < w:
			var major := i % 6 == 0
			if major:
				text(c + Vector2(x, 7), ["N", "E", "S", "W"][i / 6], 20, INK, 1, true)
			else:
				draw_line(c + Vector2(x, 2), c + Vector2(x, 10), LINE, 2)
	var put := func(world: Vector3, label: String, col: Color, near: bool) -> void:
		var to := world - p.global_position
		var x: float = pos.call(atan2(to.x, -to.z) + yaw)
		var edge := absf(x) > w - 8
		x = clampf(x, -w + 8, w - 8)
		var q := c + Vector2(x, 26)
		draw_colored_polygon(PackedVector2Array([q + Vector2(-7, 8), q + Vector2(0, -4), q + Vector2(7, 8)]), Color(col, 0.55 if edge else 1.0))
		if near and not edge:
			text(q + Vector2(0, 26), "%s %dm" % [label, roundi(to.length())], 16, col, 1)
	var nearest: Mech = null
	var nd := 1e9
	for m in mission.enemies(p):
		var d := m.global_position.distance_to(p.global_position)
		if d < nd:
			nd = d
			nearest = m
	for m in mission.enemies(p):
		var d := m.global_position.distance_to(p.global_position)
		if d < p.sensor_range() * 1.5 or m == nearest:
			put.call(m.global_position, m.title, HOT, m == nearest)
	for k in mission.marks():
		put.call(k[0], k[1], k[2], true)


## A teaching line under the compass, when the mission has one.
func _instruction() -> void:
	if not mission.has_method("instruction"):
		return
	var t: String = mission.instruction()
	if t == "":
		return
	var w := 760.0
	var h := font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, w, 25).y
	var o := Vector2(size.x * 0.5 - w * 0.5, 96)
	draw_rect(Rect2(o - Vector2(18, 10), Vector2(w + 36, h + 22)), BACK)
	draw_rect(Rect2(o - Vector2(18, 10), Vector2(5, h + 22)), SUN)
	draw_multiline_string_outline(font, o + Vector2(0, 24), t, HORIZONTAL_ALIGNMENT_CENTER, w, 25, -1, 6, Color(0.04, 0.05, 0.08, 0.9))
	draw_multiline_string(font, o + Vector2(0, 24), t, HORIZONTAL_ALIGNMENT_CENTER, w, 25, -1, INK)


func _objective() -> void:
	var l: Array = mission.objective()
	text(Vector2(40, 56), l[0], 30, INK, 0, true)
	text(Vector2(40, 84), l[1], 21, INK)
	text(Vector2(40, 108), l[2], 19, Color(INK, 0.9))
	text(Vector2(40, 136), "F1  controls", 17, Color(INK, 0.9))


func _target(p: Mech) -> void:
	var t := p.cmd.focus
	if t == null or not is_instance_valid(t) or not t.alive():
		return
	var o := Vector2(size.x - 40, 40)
	draw_rect(Rect2(o.x - 292, o.y - 18, 292, 156), BACK)
	text(o + Vector2(-278, 12), t.title, 26, INK, 0, true)
	text(o + Vector2(-278, 36), "%d m" % roundi(t.global_position.distance_to(p.global_position)), 20, Color(INK, 0.9))
	var bk: float = t.balance / t.st.balance
	text(o + Vector2(-278, 74), "core", 17, Color(INK, 0.9))
	bar(Rect2(o + Vector2(-278, 80), Vector2(150, 8)), t.ratio(), shade(t.ratio()))
	if t.captain:
		var x: float = o.x - 278 + 150 * Mech.CAPTURE_AT
		draw_line(Vector2(x, o.y + 76), Vector2(x, o.y + 92), GOOD, 2.5)
	text(o + Vector2(-278, 108), "balance", 17, Color(INK, 0.9))
	bar(Rect2(o + Vector2(-278, 114), Vector2(150, 8)), bk, ICE)
	_doll(o + Vector2(-60, 72), t, 0.92)
	if t.captain and t.ratio() <= Mech.CAPTURE_AT and t.state != Mech.DOWN:
		text(o + Vector2(0, 164), "Core exposed. Break its balance to disable it", 20, GOOD, 2)
	elif t.captain:
		text(o + Vector2(0, 164), "Captain: bring the core down to the green line", 20, SUN, 2)


func _messages() -> void:
	var y := size.y * 0.60
	for t in _toasts:
		var c: Color = t[1]
		c.a = clampf(minf(t[2] * 6.0, (4.5 - t[2]) * 2.0), 0.0, 1.0)
		text(Vector2(40, y), t[0], 22, c)
		y -= 30
	if _banner:
		var a := clampf(minf(_banner[3] * 5.0, (_banner[4] - _banner[3]) * 3.0), 0.0, 1.0)
		var cy := size.y * 0.24
		draw_rect(Rect2(0, cy - 66, size.x, 116), Color(0.055, 0.075, 0.11, 0.72 * a))
		text(Vector2(size.x * 0.5, cy), _banner[0], 60, Color(_banner[2], a), 1, true)
		text(Vector2(size.x * 0.5, cy + 34), _banner[1], 25, Color(INK, a), 1)


func _draw_help() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.06, 0.09, 0.93))
	var o := Vector2(size.x * 0.5 - 660, 92)
	text(o, "How to pilot", 52, INK, 0, true)
	text(o + Vector2(0, 36), "Nothing here plays itself. You keep control at all times, and everything costs something.", 24, Color(INK, 0.9))
	var col := [
		[["Move", ""], ["W A S D", "Any direction, relative to where you look"], ["Ctrl", "Glide or run, or walk"], ["Shift", "Quick boost. No cooldown, but chaining costs more"], ["Space", "Jump, hold to climb with a jetpack"], ["F", "Assault boost, with a jetpack"], ["X", "Brace: plants you, tames recoil"], ["C", "Vent heat while held. Armour is open"]],
		[["Fight", ""], ["LMB  RMB", "Left and right arm"], ["Two hands", "LMB fires, RMB looks through the scope"], ["Wheel  G", "Switch carried weapon"], ["Q  R", "Back weapon, reload"], ["Tab", "Follow one target. Two-handed melee: lock on"], ["1 2 3 4", "Power to drive, guns, cooling, or even"], ["E  B", "Tow a captain, call a chopper"], ["V  M", "Cockpit view, map"]],
	]
	for i in 2:
		var y := o.y + 100
		for r: Array in col[i]:
			var x := o.x + i * 690
			if r[1] == "":
				text(Vector2(x, y), r[0], 32, SUN, 0, true)
				y += 42
			else:
				text(Vector2(x, y), r[0], 25, INK, 0, true)
				text(Vector2(x + 130, y), r[1], 25, Color(INK, 0.9))
				y += 35
	var y := o.y + 430
	text(Vector2(o.x, y), "What wins", 32, SUN, 0, true)
	for r: Array in [
		["Aim", "Shots go exactly where the barrel points. Recoil always climbs the same way, so pull against it."],
		["Melee", "Two hands: Tab locks on, mouse moves the guard, LMB light, RMB heavy, attack into a blow to parry."],
		["Balance", "Recoil and hits drain it. At zero your legs skid. A quick boost catches it, bracing rebuilds it."],
		["Feeding", "Magazines reload, shells go in one by one, belts only run hot, and stowed weapons refill in the rack."],
		["Heat", "Past 100 everything still works, but your core burns until you cool down."],
		["Energy", "Comes back fastest on foot, slower while gliding or in the air, not at all in an assault boost."],
		["Lock-on", "Shows range and damage, and guides missiles while the target stays in your cone. Aiming is up to you."],
		["Captains", "Core below the green line, then break its balance. Tow it home with E or call a chopper with B."],
	]:
		y += 33
		text(Vector2(o.x, y), r[0], 24, INK, 0, true)
		text(Vector2(o.x + 130, y), r[1], 24, Color(INK, 0.9))
	text(Vector2(size.x * 0.5, size.y - 46), "Press any key", 26, GOOD, 1, true)


## For Honor style guard widget around the crosshair. White: your guard. Red outline: the side
## the enemy in front of you is covering. Solid red with a shrinking ring: an attack coming
## from that side. Only shown while you hold melee and something is close.
const SIDES := {-1: PI, 0: -PI / 2, 1: 0.0}
var _mel_msg := ""
var _mel_t := 0.0
var _mel_col := INK


func melee_text(kind: String) -> void:
	var t := {"block": ["BLOCKED", ICE], "soft": ["SOFT BLOCK", INK], "parry": ["PARRY", GOOD],
		"blocked": ["BLOCKED", INK], "parried": ["PARRIED", HOT]}
	if t.has(kind):
		_mel_msg = t[kind][0]
		_mel_col = t[kind][1]
		_mel_t = 0.9


func _melee(p: Mech, c: Vector2) -> void:
	_mel_t = maxf(0.0, _mel_t - get_process_delta_time())
	if _mel_t > 0.0:
		var col := _mel_col
		col.a = clampf(_mel_t * 2.0, 0.0, 1.0)
		text(c + Vector2(0, 118), _mel_msg, 34, col, 1, true)
	var mode := p.melee_mode()
	if mode == Mech.NO_MELEE:
		return
	var foe := p.incoming()
	var near: Mech = p.duel if p.duel else p._melee_target(40.0, 80.0)
	if near == null and foe.is_empty():
		return
	var R := 72.0
	if p.duel:
		# locked on: the widget sits on the enemy, like For Honor
		var pr := project(p.duel.center() + Vector3.UP * 1.5)
		if pr[0]:
			c = pr[1]
			for i in 4:
				var a := PI / 4 + i * PI / 2
				var v := Vector2.from_angle(a)
				draw_line(c + v * (R + 64.0), c + v * (R + 80.0), Color(INK, 0.8), 3.0, true)
	if mode == Mech.SOFT:
		# one side only: the blade's own
		_chevron(c, SIDES[p.soft_side()], R, Color(INK, 0.9) if p.can_guard() else Color(INK, 0.25), p.can_guard())
	else:
		for side in SIDES:
			var a: float = SIDES[side]
			var mine: bool = p.guard == side and p.can_guard()
			_chevron(c, a, R, Color(INK, 0.95) if mine else Color(INK, 0.4), mine)
		if near and near.melee_mode() == Mech.FULL and near.can_guard():
			# their guard covers attacks we make from our side -guard
			_chevron(c, SIDES[-near.guard], R + 30.0, Color(HOT, 0.9), false)
	if p.opened > 0.0:
		text(c + Vector2(0, -R - 34), "OPEN", 26, HOT, 1, true)
	if not foe.is_empty():
		var a: float = SIDES[foe.side]
		var k: float = clampf(foe.left / (Mech.HEAVY_W if foe.heavy else Mech.LIGHT_W), 0.0, 1.0)
		_chevron(c, a, R + 30.0, HOT, true)
		draw_arc(c + Vector2.from_angle(a) * (R + 38.0), 22.0 + 30.0 * k, 0, TAU, 28, Color(HOT, 0.85), 3.5, true)
		if foe.heavy:
			text(c + Vector2.from_angle(a) * (R + 62.0) + Vector2(0, 8), "HEAVY", 20, HOT, 1, true)


func _chevron(c: Vector2, a: float, r: float, col: Color, filled: bool) -> void:
	var dir := Vector2.from_angle(a)
	var n := dir.orthogonal()
	var tip := c + dir * (r + 22.0)
	var pts := PackedVector2Array([tip, c + dir * r + n * 26.0, c + dir * (r + 9.0), c + dir * r - n * 26.0])
	var ring := pts.duplicate()
	ring.append(tip)
	if filled:
		draw_colored_polygon(pts, col)
		draw_polyline(ring, Color(0.04, 0.05, 0.08, 0.8 * col.a), 2.0, true)
	else:
		draw_polyline(ring, Color(0.04, 0.05, 0.08, 0.6 * col.a), 6.0, true)
		draw_polyline(ring, col, 3.5, true)



# ------------------------------------------------------------------ online chat

var _chat_edit: LineEdit


func _open_chat() -> void:
	_chat_edit = LineEdit.new()
	_chat_edit.max_length = Net.CHAT_MAX
	_chat_edit.placeholder_text = "Say something.  Enter sends, Esc closes"
	_chat_edit.add_theme_font_size_override("font_size", 22)
	_chat_edit.add_theme_stylebox_override("normal", Ui.box(Color(BACK, 0.85), 8))
	_chat_edit.add_theme_stylebox_override("focus", Ui.box(Color(BACK, 0.95), 8, 3, SUN))
	_chat_edit.position = Vector2(26, size.y - 286)
	_chat_edit.size = Vector2(560, 42)
	add_child(_chat_edit)
	_chat_edit.grab_focus()
	_chat_edit.text_submitted.connect(func(t: String) -> void:
		Net.say(t)
		_close_chat())
	Net.typing = true


func _close_chat() -> void:
	if _chat_edit:
		_chat_edit.queue_free()
		_chat_edit = null
	Net.typing = false


func _exit_tree() -> void:
	Net.typing = false


## The last few lines of chat above the gauges. They fade after a while, but stay while typing.
func _chat_lines() -> void:
	if not Net.online and Net.chat_log.is_empty():
		return
	var now := Time.get_ticks_msec()
	var y := size.y - 304.0
	var shown := 0
	for i in range(Net.chat_log.size() - 1, -1, -1):
		var l: Array = Net.chat_log[i]
		var age := (now - int(l[2])) / 1000.0
		if age > 14.0 and _chat_edit == null:
			break
		if shown >= 7:
			break
		var a := 1.0 if _chat_edit else clampf((14.0 - age) / 3.0, 0.0, 1.0)
		var mine: bool = l[0] == str(Game.pilot.get("callsign", ""))
		var who := "%s:" % l[0]
		text(Vector2(30, y), who, 22, Color(SUN if mine else ICE, a), 0, true)
		text(Vector2(36 + font.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x, y), str(l[1]), 22, Color(INK, a))
		y -= 28.0
		shown += 1
	if Net.online and _chat_edit == null and shown == 0 and mission and mission.player:
		text(Vector2(30, y), "Enter  chat", 17, Color(INK, 0.5))
