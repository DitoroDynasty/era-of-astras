extends SceneTree
func _init() -> void:
	var g := WorldGen.new(77)
	var n := {}
	var bio := {}
	for s in g.sites_near(Vector2.ZERO, 2000):
		var k: String = s.type
		n[k] = n.get(k, 0) + 1
		var b := g.biome(s.pos.x, s.pos.y)
		if s.type in ["lair", "bones", "den"] and not bio.has(b + s.type): bio[b + s.type] = [s.pos.round(), s.ring]
	print(n); print(bio)
	var t := Time.get_ticks_usec(); var ot := OpenTerrain.new(g); var d := ot._make(Vector2i(3, 3), 0); print("chunk ms ", (Time.get_ticks_usec() - t) / 1000.0)
	ot.free(); quit()
