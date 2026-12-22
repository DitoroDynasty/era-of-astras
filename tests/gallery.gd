extends Node3D
## Dev tool: renders the Doll frames, a captain, and two Astras side by side.
func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Look.environment()
	add_child(env)
	add_child(Look.sun())
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(300, 300)
	g.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#c9b08a"); g.material_override = gm
	add_child(g)
	var row := [
		[Parts.SPECIES.light.loadout, MechModel.DOLL_PAINT, false],
		[Parts.SPECIES.medium.loadout, MechModel.DOLL_PAINT, false],
		[Parts.SPECIES.heavy.loadout, MechModel.DOLL_PAINT, false],
		[Parts.SPECIES.medium.loadout, MechModel.DOLL_PAINT, true],
		[Parts.MILITARY, ["#f1ede2", "#ff5a36"], false],
		[Parts.RIVALS[2].loadout, Parts.RIVALS[2].paint, false],
	]
	for i in row.size():
		var l: Dictionary = row[i][0].duplicate()
		if row[i][2]: l.head = "medium_slit"
		var m := MechModel.new()
		m.live = false
		add_child(m)
		m.position = Vector3((i - 2.5) * 9.5, 0, 0)
		m.rotation.y = deg_to_rad(180 + 24)
		m.build(Parts.instance(l), row[i][1])
		m.plant()
		for k in 90: m.pose(1.0 / 60)
	var c := Camera3D.new()
	add_child(c)
	c.fov = 40
	c.look_at_from_position(Vector3(0, 7.5, 46), Vector3(0, 5.5, 0))
	for k in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/gallery.png")
	var cl := Camera3D.new(); add_child(cl); cl.fov = 22; cl.make_current()
	cl.look_at_from_position(Vector3(0.5 * 9.5, 9.6, 14), Vector3(0.5 * 9.5, 9.0, 0))
	for k in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/gallery2.png")
	get_tree().quit()
