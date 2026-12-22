extends Node3D
## The wealthy start: the hangar doors close, the lights come on one by one, and there it is.

var model: MechModel
var cam: Camera3D
var lights: Array[SpotLight3D] = []
var t := 0.0
var _lit := 0
var ui: Control
var title: Label
var sub: Label
var hint: Label
var _eyes := false
var _sun: DirectionalLight3D
var _env: Environment


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var we := WorldEnvironment.new()
	_env = Look.environment(0.0)
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("#050608")
	_env.ambient_light_energy = 0.02
	_env.glow_intensity = 0.9
	we.environment = _env
	add_child(we)
	_sun = Look.sun()
	_sun.light_energy = 0.0
	add_child(_sun)
	var k := MeshKit.new()
	k.block(Vector3(0, -0.5, 0), Vector3(80, 1, 80), MeshKit.DARK, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.01)
	k.tube(Vector3(0, 0.02, 0), 8.6, 8.2, 0.7, MeshKit.MAIN, Vector3.ZERO, 12)
	k.tube(Vector3(0, 0.38, 0), 7.6, 7.6, 0.1, MeshKit.TRIM, Vector3.ZERO, 12)
	k.block(Vector3(0, 15, -14), Vector3(80, 30, 1), MeshKit.MAIN, Vector3.ZERO, Vector2.ONE, Vector2.ZERO, 0.01)
	k.mirror = true
	k.block(Vector3(10.5, 8, -4), Vector3(1.4, 16, 1.6), MeshKit.DARK)
	k.block(Vector3(8.8, 12, -4), Vector3(4.4, 0.8, 1.2), MeshKit.DARK)
	for i in 3:
		k.block(Vector3(5 + i * 4.0, 18.5, -2 + i * 2.0), Vector3(1.2, 0.8, 1.2), MeshKit.METAL)
	var mi := MeshInstance3D.new()
	mi.mesh = k.commit()
	mi.material_override = MeshKit.material(["#3c4656", "#ff5a36", "#1b222c", "#ffdf9a", "#d9cfb8", "#75859a"])
	add_child(mi)
	model = MechModel.new()
	model.live = false
	add_child(model)
	model.position.y = 0.45
	model.rotation.y = PI + 0.25
	model.build(Game.build(), Game.paint)
	model.plant()
	model.kill_glow()
	for p: Array in [[Vector3(-9, 18, 6), Color("#ffe2b8")], [Vector3(9, 18, 6), Color("#ffe2b8")], [Vector3(0, 24, -6), Color("#cfe3ff")]]:
		var l := SpotLight3D.new()
		l.position = p[0]
		l.light_color = p[1]
		l.spot_range = 40.0
		l.spot_angle = 24.0
		l.light_energy = 0.0
		l.shadow_enabled = true
		add_child(l)
		l.look_at(Vector3(0, 5, 0))
		lights.append(l)
	cam = Camera3D.new()
	cam.fov = 40
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title = Ui.label("", 64, Hud.INK, true)
	title.position = Vector2(90, 620)
	ui.add_child(title)
	sub = Ui.label("", 26, Hud.SUN)
	sub.position = Vector2(94, 700)
	ui.add_child(sub)
	hint = Ui.label("", 22, Color(Hud.INK, 0.6))
	hint.position = Vector2(94, 790)
	ui.add_child(hint)
	Sfx.ui("shutdown", -8.0, 0.6)


func _process(dt: float) -> void:
	t += dt
	for i in 3:
		if t > 1.4 + i * 1.1 and _lit <= i:
			_lit = i + 1
			Sfx.ui("clang", -4.0, 0.6 + i * 0.1)
		lights[i].light_energy = move_toward(lights[i].light_energy, 9.0 if _lit > i else 0.0, dt * 40.0)
	_env.ambient_light_energy = move_toward(_env.ambient_light_energy, 0.06 + 0.08 * _lit, dt * 0.2)
	# a slow crane shot from the feet to the face
	var k := smoothstep(4.0, 10.5, t)
	var h := lerpf(1.2, 9.5, k)
	var a := lerpf(-0.5, 0.35, k)
	cam.look_at_from_position(Vector3(sin(a) * lerpf(9.0, 15.0, k), h, cos(a) * lerpf(9.0, 15.0, k)), Vector3(0, lerpf(2.5, 8.5, k), 0))
	if t > 8.6 and not _eyes:
		_eyes = true
		Sfx.ui("restart", -2.0)
	if _eyes:
		for c in model.mats:
			model.mats[c].set_shader_parameter("glow_power", minf(1.6, (t - 8.6) * 1.2))
	if t > 10.0 and title.text == "":
		title.text = "%s'S ASTRA" % Game.pilot.get("callsign", "YOUR").to_upper()
		var fam: String = Parts.DB[Game.build().body.id].family
		sub.text = "%s frame. Built to order. Nobody will do that for you again" % Parts.FRAME_NAMES[fam]
		Sfx.ui("win", -6.0)
	if t > 11.5:
		hint.text = "Any key: to the training yard"
	model.torso_yaw = sin(t * 0.4) * 0.08 * k
	model.pose(dt)


func _input(e: InputEvent) -> void:
	if t > 2.0 and (e is InputEventKey or e is InputEventMouseButton) and e.is_pressed() and not e.is_echo():
		if t < 11.5:
			t = 11.5
			return
		set_process_input(false)
		Game.start_raid("training")
