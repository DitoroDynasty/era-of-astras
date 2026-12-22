class_name WorldMap
extends Control
## Press M: the known part of this world. Drawn from the generator on a worker thread.

const N := 160               # pixels across
const SPAN := 4000.0

var world: Node              # the explore scene
var _img: Image
var _tex: ImageTexture
var _task := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_task = WorkerThreadPool.add_task(_bake)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


func _bake() -> void:
	var g: WorldGen = world.gen
	var im := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for j in N:
		for i in N:
			var x := (i + 0.5) / N * SPAN - SPAN / 2
			var z := (j + 0.5) / N * SPAN - SPAN / 2
			if Vector2(x, z).length() > WorldGen.RADIUS:
				continue
			var w := g.weights(x, z)
			var c := Color(0, 0, 0)
			for t in 4:
				c += Color(Biomes.DB[Biomes.ORDER[t]].flat) * w[t]
			var h := g.height(x, z, [], w)
			c = c.darkened(0.38) if h > 13.0 else (c.darkened(0.16) if h > 6.0 else c)
			c.a = 1.0
			im.set_pixel(i, j, c)
	_img = im


func toggle() -> void:
	visible = not visible
	if visible and _img:
		var im: Image = _img.duplicate()
		for j in N:
			for i in N:
				var x := (i + 0.5) / N * SPAN - SPAN / 2
				var z := (j + 0.5) / N * SPAN - SPAN / 2
				if not _seen(Vector2(x, z)):
					var c := im.get_pixel(i, j)
					im.set_pixel(i, j, Color(Color(0.10, 0.13, 0.18).lerp(c, 0.22), c.a))
		_tex = ImageTexture.create_from_image(im)
	Sfx.ui("click")


func _seen(p: Vector2) -> bool:
	if p.length() < 300.0:
		return true
	var c := Vector2i((p / 100.0).floor())
	for j in range(-2, 3):
		for i in range(-2, 3):
			if Game.world.seen.has("%d,%d" % [c.x + i, c.y + j]):
				return true
	return false


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("map"):
		toggle()


func _process(_dt: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var side := minf(size.y - 120.0, 780.0)
	var o := (size - Vector2.ONE * side) * 0.5
	draw_rect(Rect2(o - Vector2(16, 16), Vector2.ONE * (side + 32)), Color(0.045, 0.06, 0.09, 0.94))
	if _tex:
		draw_texture_rect(_tex, Rect2(o, Vector2.ONE * side), false)
	var at := func(p: Vector2) -> Vector2: return o + (p / SPAN + Vector2.ONE * 0.5) * side
	var h: Hud = world.hud
	for c: Dictionary in world.gen.sites_near(Vector2.ZERO, WorldGen.RADIUS):
		if not _seen(c.pos):
			continue
		var done: bool = Game.world.done.has(WorldGen.key(c.cell))
		var q: Vector2 = at.call(c.pos)
		var col: Color = Color(Hud.INK, 0.35) if done else (Hud.GOOD if c.type == "cache" else (Hud.INK if c.type == "bones" else Hud.HOT))
		if c.type == "lair" and not done:
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -9), q + Vector2(8, 0), q + Vector2(0, 9), q + Vector2(-8, 0)]), col)
		else:
			draw_circle(q, 4.0, col)
	var b: Vector2 = at.call(Vector2.ZERO)
	draw_rect(Rect2(b - Vector2(6, 6), Vector2(12, 12)), Hud.SUN)
	h.text_on(self, b + Vector2(12, 7), "Oasis", 20, Hud.SUN)
	var p3: Vector3 = world.player.global_position
	var me: Vector2 = at.call(Vector2(p3.x, p3.z))
	var f := Vector2.from_angle(-world.camera.yaw - PI / 2)
	draw_colored_polygon(PackedVector2Array([me + f * 13, me - f * 8 + f.orthogonal() * 8, me - f * 8 - f.orthogonal() * 8]), Color.WHITE)
	draw_polyline(PackedVector2Array([me + f * 13, me - f * 8 + f.orthogonal() * 8, me - f * 8 - f.orthogonal() * 8, me + f * 13]), Color("#0b0f16"), 2.0, true)
	h.text_on(self, o + Vector2(0, side + 38), "Red: Doll platoons and rogue Reclaimers     Green: supplies     Dolls get tougher away from the Oasis", 20, Hud.INK)
