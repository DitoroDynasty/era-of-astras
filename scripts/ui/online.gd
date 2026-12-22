extends Control
## The online lobby. Host a session on a port (the game asks your router to open it), or join
## someone by their address. Once both are in, the host picks a duel or a co-op trip and starts.

var _status: Label
var _who: Label
var _addr: LineEdit
var _port: LineEdit
var _col: VBoxContainer
var _start_row: HBoxContainer
var _chat_box: VBoxContainer
var _chat_lines: Label
var _chat_in: LineEdit


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#141a23")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(cc)
	var p := Ui.panel()
	p.custom_minimum_size = Vector2(760, 0)
	cc.add_child(p)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 14)
	p.add_child(_col)
	_col.add_child(Ui.label("ONLINE", 54, Hud.INK, true))
	_col.add_child(Ui.label("Two Reclaimers. One hosts and runs the fight, the other joins.", 22, Color(Hud.INK, 0.8)))

	var h1 := HBoxContainer.new()
	h1.add_theme_constant_override("separation", 10)
	_col.add_child(h1)
	h1.add_child(Ui.label("Port", 24))
	_port = _field(str(Net.port), 110)
	h1.add_child(_port)
	h1.add_child(Ui.button("Host a session", _host, true))

	var h2 := HBoxContainer.new()
	h2.add_theme_constant_override("separation", 10)
	_col.add_child(h2)
	h2.add_child(Ui.label("Address", 24))
	_addr = _field(Game.options.get("last_ip", "127.0.0.1"), 320)
	h2.add_child(_addr)
	h2.add_child(Ui.button("Join", _join))

	_status = Ui.label(Net.status if Net.peer else "Not connected.", 22, Hud.SUN)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 700
	_col.add_child(_status)
	_who = Ui.label("", 22, Hud.INK)
	_who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_who.custom_minimum_size.x = 700
	_col.add_child(_who)

	_start_row = HBoxContainer.new()
	_start_row.add_theme_constant_override("separation", 10)
	_col.add_child(_start_row)
	_start_row.add_child(Ui.button("Start a duel", _start.bind("duel"), true))
	_start_row.add_child(Ui.button("Start co-op exploring", _start.bind("explore"), true))
	_chat_box = VBoxContainer.new()
	_chat_box.add_theme_constant_override("separation", 6)
	_col.add_child(_chat_box)
	_chat_lines = Ui.label("", 21, Hud.INK)
	_chat_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chat_lines.custom_minimum_size = Vector2(700, 0)
	_chat_box.add_child(_chat_lines)
	var hc := HBoxContainer.new()
	hc.add_theme_constant_override("separation", 10)
	_chat_box.add_child(hc)
	_chat_in = _field("", 560)
	_chat_in.max_length = Net.CHAT_MAX
	_chat_in.placeholder_text = "Chat with the other player"
	_chat_in.text_submitted.connect(func(_t: String) -> void: _send_chat())
	hc.add_child(_chat_in)
	hc.add_child(Ui.button("Send", _send_chat))
	_col.add_child(Ui.button("Back", _back))

	# methods, not inline functions: Godot unhooks them by itself when this screen closes
	Net.status_changed.connect(_on_status)
	Net.peer_joined.connect(_on_joined)
	Net.peer_left.connect(_refresh)
	Net.event.connect(_on_event)
	Net.chat.connect(_on_chat)
	Net.detach()
	_refresh()


func _field(t: String, w: float) -> LineEdit:
	var e := LineEdit.new()
	e.text = t
	e.custom_minimum_size = Vector2(w, 44)
	e.add_theme_font_size_override("font_size", 22)
	return e


func _host() -> void:
	if Net.host(int(_port.text) if _port.text.is_valid_int() else Net.PORT):
		Game.save_game()
	_refresh()


func _join() -> void:
	Game.options["last_ip"] = _addr.text.strip_edges()
	Game.save_game()
	Net.join(_addr.text, int(_port.text) if _port.text.is_valid_int() else Net.PORT)
	_refresh()


func _back() -> void:
	Net.close()
	Game.go("menu")


func _refresh() -> void:
	if not is_inside_tree():
		return
	_status.text = Net.status if Net.status != "" else "Not connected."
	var t := ""
	if Net.hosting:
		t = "Friends on your network join with:  %s   port %d" % [", ".join(Net.lan_ips) if not Net.lan_ips.is_empty() else "this PC's address", Net.port]
		if Net.public_ip != "":
			t += "\nFriends over the internet join with:  %s   port %d" % [Net.public_ip, Net.port]
	if Net.online:
		t += ("\n" if t != "" else "") + "With you: %s, piloting %s" % [Net.other.get("callsign", "?"), Parts.DB[Net.other.build.body.id].name]
		if not Net.hosting:
			t += "\nWaiting for the host to start."
	_who.text = t
	_start_row.visible = Net.is_host()
	_chat_box.visible = Net.online
	var lines: Array = []
	for l: Array in Net.chat_log.slice(-8):
		lines.append("%s:  %s" % [l[0], l[1]])
	_chat_lines.text = "\n".join(lines) if not lines.is_empty() else "Say hello. Press Enter in a match to chat there too."


## The host starts; both games load the same map from the same seed.
func _start(mode: String) -> void:
	if not Net.is_host():
		return
	Net.mode = mode
	if mode == "duel":
		Game.raid = {"tier": 1, "seed": randi() % 1000000, "map": Game.options.map}
		Net.send("start", {"mode": "duel", "seed": Game.raid.seed, "map": Game.raid.map, "at": Vector3(0, 0, -100)})
		Game.go("net_duel")
	else:
		Net.send("start", {"mode": "explore", "seed": int(Game.world.seed), "done": Game.world.done, "at": Vector3(Explore.GUEST_AT.x, 0, Explore.GUEST_AT.y)})
		Game.go("explore")


func _on_event(kind: String, data: Variant) -> void:
	if kind == "start" and not Net.hosting:
		Game.net_start = data
		Net.mode = data.mode
		Game.go("net_view")


func _send_chat() -> void:
	Net.say(_chat_in.text)
	_chat_in.text = ""
	_chat_in.grab_focus()


func _on_status(_t: String) -> void:
	_refresh()


func _on_joined(_i: Dictionary) -> void:
	_refresh()
	Sfx.ui("lock", -4.0)


func _on_chat(_w: String, _t: String) -> void:
	_refresh()
