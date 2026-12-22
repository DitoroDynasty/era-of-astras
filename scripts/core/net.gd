extends Node
## Online play over LAN or the internet. One player hosts: their game runs the fight for both.
## The other joins: their game sends its controls every tick and shows what the host sends back.
## Two players for now (1 v 1 duels and co-op exploring). Steam can replace the transport later.
##
## Three lanes:
##   events    reliable, in order: joining, spawns, hits, rewards, button presses
##   snapshots unreliable: where every machine is, 30 times a second
##   controls  unreliable: the guest's sticks and triggers, every tick

signal status_changed(text: String)
signal peer_joined(info: Dictionary)
signal peer_left()
signal event(kind: String, data: Variant)
signal chat(who: String, text: String)

const PORT := 24680
const VERSION := 1              # both sides must run the same build

var peer: ENetMultiplayerPeer
var hosting := false
var online := false             # a second player is connected
var other := {}                 # the other player's hello: name, callsign, build, paint, version
var mode := "duel"              # duel or explore
var status := ""
var lan_ips: Array = []
var public_ip := ""
var port := PORT
var mute := 0                   # >0 while running purely cosmetic code that both sides run anyway
var fx_out: Array = []          # host: effects and sounds to mirror on the guest
var chat_log: Array = []        # [who, text, msec] for this session, both players
var typing := false             # the chat line is open: keys go to it, not to the Astra
const CHAT_MAX := 140
var _upnp: UPNP
var _upnp_thread: Thread
var _view: Node                 # the scene currently handling snapshots and events
var _waiting: Array = []        # events that arrived while the next scene was still loading


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func() -> void: _say("Connected. Saying hello..."); _hello())
	# never close the connection from inside its own callbacks: that frees it while it is still running
	multiplayer.connection_failed.connect(func() -> void: _say("Could not reach that address."); close.call_deferred())
	multiplayer.server_disconnected.connect(_on_peer_disconnected.bind(1))


## Start hosting. Opens the port on the router by UPnP in the background if the router allows it.
func host(p := PORT) -> bool:
	close()
	port = p
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 1, 4)
	if err != OK:
		_say("Port %d is busy or blocked on this PC (error %d)." % [port, err])
		peer = null
		return false
	multiplayer.multiplayer_peer = peer
	hosting = true
	lan_ips = Array(IP.get_local_addresses()).filter(func(a: String) -> bool:
		return a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.split(".")[1]) >= 16 and int(a.split(".")[1]) <= 31))
	_say("Hosting on port %d. Asking the router to open it..." % port)
	_upnp_thread = Thread.new()
	_upnp_thread.start(_open_router_port)
	return true


func join(address: String, p := PORT) -> bool:
	close()
	port = p
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(address.strip_edges(), port, 4)
	if err != OK:
		_say("That address does not work (error %d)." % err)
		peer = null
		return false
	multiplayer.multiplayer_peer = peer
	hosting = false
	_say("Calling %s:%d..." % [address, port])
	return true


func close() -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if _upnp and hosting:
		_upnp.delete_port_mapping(port, "UDP")
	_upnp = null
	if peer:
		peer.close()
	peer = null
	multiplayer.multiplayer_peer = null
	hosting = false
	online = false
	other = {}
	fx_out.clear()
	_view = null
	_waiting.clear()
	chat_log.clear()
	typing = false


func is_guest() -> bool:
	return online and not hosting


func is_host() -> bool:
	return online and hosting


## The scene that receives snapshots, controls and events while a session runs.
func attach(view: Node) -> void:
	_view = view
	var w := _waiting
	_waiting = []
	for e: Array in w:
		if view.has_method("net_event"):
			view.net_event(e[0], e[1])


## Between scenes: hold events until the next scene attaches.
func detach() -> void:
	_view = null


# ------------------------------------------------------------------ the router

func _open_router_port() -> void:
	var u := UPNP.new()
	var err := u.discover(2500, 2, "InternetGatewayDevice")
	if err != UPNP.UPNP_RESULT_SUCCESS or u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		call_deferred("_manual", "Automatic port opening (UPnP) is off on your router. That is fine if UDP port %d is forwarded to this PC by hand (see ONLINE.txt)." % port)
		return
	var r := u.add_port_mapping(port, port, "Era of Astra's", "UDP")
	var ext := u.query_external_address()
	_upnp = u
	if r == UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_router_ok", ext)
	else:
		call_deferred("_manual", "The router refused to open the port by itself (code %d). That is fine if UDP port %d is forwarded to this PC by hand (see ONLINE.txt)." % [r, port])


## No UPnP: the port may still be forwarded by hand. Look up our public address so the host
## knows what to tell friends outside the house.
func _manual(note: String) -> void:
	_say("Hosting on port %d. %s Looking up your internet address..." % [port, note])
	var http := HTTPRequest.new()
	http.timeout = 6.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if not hosting:
			return
		var ip := body.get_string_from_utf8().strip_edges()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200 and ip.count(".") == 3 and ip.length() <= 15:
			public_ip = ip
			_say("Hosting on port %d. %s Friends outside your network join with %s" % [port, note, ip])
		else:
			_say("Hosting on port %d. %s Your internet address could not be looked up: search \"what is my ip\" in a browser." % [port, note]))
	if http.request("https://api.ipify.org") != OK:
		http.queue_free()
		_say("Hosting on port %d. %s Search \"what is my ip\" in a browser for the address friends should use." % [port, note])


func _router_ok(ext: String) -> void:
	public_ip = ext
	_say("Hosting on port %d. The router opened it. Friends join with %s" % [port, ext])


func _say(t: String) -> void:
	status = t
	status_changed.emit(t)


# ------------------------------------------------------------------ meeting

func _hello() -> void:
	_rpc_event.rpc_id(1 if not hosting else _other_id(), "hello", {
		"name": Game.pilot.get("name", "Reclaimer"), "callsign": Game.pilot.get("callsign", "Reclaimer"),
		"build": Game.build(), "paint": Game.paint, "version": VERSION})


func _other_id() -> int:
	var ids := multiplayer.get_peers()
	return ids[0] if ids.size() > 0 else 0


func _on_peer_connected(_id: int) -> void:
	if hosting:
		_say("Someone is connecting...")


func _on_peer_disconnected(_id: int) -> void:
	var was := online
	online = false
	other = {}
	if not hosting:
		close.call_deferred()
	_say("The other player left." if was else "Connection lost.")
	peer_left.emit()


# ------------------------------------------------------------------ the three lanes

func send(kind: String, data: Variant = null) -> void:
	if online:
		_rpc_event.rpc_id(_other_id(), kind, data)


func send_snapshot(data: Variant) -> void:
	if online:
		_rpc_snap.rpc_id(_other_id(), data)


func send_controls(data: Variant) -> void:
	if online:
		_rpc_ctrl.rpc_id(1, data)


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_event(kind: String, data: Variant) -> void:
	if kind == "hello":
		if int(data.get("version", 0)) != VERSION:
			_say("The other player runs a different version of the game.")
			if hosting:
				peer.disconnect_peer.call_deferred(multiplayer.get_remote_sender_id())
			return
		other = data
		online = true
		if hosting:
			_hello()      # answer with our own
			_say("%s joined." % data.callsign)
		else:
			_say("Joined %s. Waiting for them to start." % data.callsign)
		peer_joined.emit(data)
		return
	if kind == "chat":
		_heard(str(other.get("callsign", "?")), str(data))
		return
	event.emit(kind, data)
	if is_instance_valid(_view) and _view.has_method("net_event"):
		_view.net_event(kind, data)
	elif kind != "start":
		_waiting.append([kind, data])


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_snap(data: Variant) -> void:
	if is_instance_valid(_view) and _view.has_method("net_snapshot"):
		_view.net_snapshot(data)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _rpc_ctrl(data: Variant) -> void:
	if is_instance_valid(_view) and _view.has_method("net_controls"):
		_view.net_controls(data)


# ------------------------------------------------------------------ mirrored effects

## True when the host should copy a cosmetic call (effect, sound, shake) to the guest.
func rec() -> bool:
	return online and hosting and mute == 0 and is_instance_valid(_view)


func out(kind: String, args: Array) -> void:
	fx_out.append([kind, args])


# ------------------------------------------------------------------ chat

## Say something to the other player. Plain text only, one line, kept short.
func say(text: String) -> void:
	var t := text.strip_edges().replace("\n", " ").left(CHAT_MAX)
	if t == "" or not online:
		return
	_heard(str(Game.pilot.get("callsign", "You")), t)
	send("chat", t)


func _heard(who: String, text: String) -> void:
	text = text.strip_edges().replace("\n", " ").left(CHAT_MAX)
	chat_log.append([who, text, Time.get_ticks_msec()])
	if chat_log.size() > 60:
		chat_log.pop_front()
	chat.emit(who, text)
	if who != str(Game.pilot.get("callsign", "You")):
		Sfx.ui("click", -8.0, 1.4)
