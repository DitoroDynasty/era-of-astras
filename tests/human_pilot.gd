class_name HumanPilot
extends Pilot
## Test stand-in for a decent human: strafes with changes of mind, aims well but with a real
## person's reaction delay and hand tremor, shoots in reasonable range, vents when hot.
var target: Mech
var _t := 0.0
var _dir := 1.0
var _dir_t := 0.0
var _hist: Array = []
func think(m: Mech, dt: float) -> void:
	var c := m.cmd
	_t += dt
	target = null
	var bd := 1e9
	for e in m.battle.enemies(m):
		var d := e.global_position.distance_to(m.global_position)
		if d < bd: bd = d; target = e
	c.dash = false; c.jump = false; c.vent = false
	for s in c.fire: c.fire[s] = false
	if target == null: c.move = Vector3.ZERO; return
	_hist.push_front([target.center(), target.velocity])
	if _hist.size() > 13: _hist.pop_back()          # sees the world 0.2 s late
	var seen: Array = _hist[-1]
	_dir_t -= dt
	if _dir_t <= 0.0: _dir_t = randf_range(0.7, 2.0); _dir = -_dir if randf() < 0.75 else _dir
	var to := (target.global_position - m.global_position) * Vector3(1, 0, 1)
	var f := to.normalized()
	var want := 45.0
	var foe_alive := target.state == Mech.UP
	if not foe_alive: c.move = Vector3.ZERO
	c.move = (f.cross(Vector3.UP) * _dir + f * clampf((bd - want) / 20.0, -1, 1)).normalized()
	c.glide = true
	c.focus = target
	if m.reeling or (m.energy > m.st.energy * 0.6 and randf() < 0.35 * dt): c.dash = true; c.dash_dir = c.move
	var sp: float = 260.0
	for s in ["arm_r", "arm_l"]:
		if m.gun_ready(s) and m.guns[s].d.has("speed"): sp = m.guns[s].d.speed; break
	var tremor := Vector3(sin(_t * 5.1) + sin(_t * 2.3), sin(_t * 4.3), cos(_t * 3.7)) * bd * 0.009
	c.aim = seen[0] + seen[1] * (0.2 + bd / sp) + tremor
	var off := m.aim_dir().angle_to(c.aim - m.eye())
	var hot: float = m.heat / m.st.heat_cap
	if m.two_hands():
		c.fire[m.hand_slot] = off < 0.05 and hot < 0.9 and m.gun_ready(m.hand_slot)
		if hot > 0.85: c.vent = true
		return
	for s in ["arm_l", "arm_r"]:
		var d: Dictionary = m.guns[s].d
		c.fire[s] = off < 0.05 and hot < 0.9 and m.gun_ready(s) and d.kind != "none" and (not d.has("pellets") or bd < 60) and m.guns[s].hot < 0.93
	if hot > 0.85: c.vent = true
