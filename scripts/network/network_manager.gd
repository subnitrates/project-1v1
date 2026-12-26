extends Node

# Authoritative ENet UDP Networking & Lobby Manager for Coolify Dedicated Server.
# Supports Quick-Match queue, 4-letter Room Codes, and Offline Solo/Bot practice.

signal status_changed(message: String)
signal room_code_created(code: String)
signal match_ready(is_online: bool, local_slot: int, opponent_peer_id: int)
signal connection_failed(reason: String)

const DEFAULT_HOST: String = "1v1.hagenow.dev"
const DEFAULT_PORT: int = 7777
const CONFIG_PATH: String = "user://server_config.cfg"

var server_host: String = DEFAULT_HOST
var server_port: int = DEFAULT_PORT
var is_dedicated_server: bool = false
var is_online_match: bool = false

# Server-side lobby state
var quick_match_queue: Array[int] = []
var room_codes: Dictionary = {} # code -> host_peer_id
var active_pairs: Dictionary = {} # peer_id -> opponent_peer_id

func _ready() -> void:
	load_server_config()
	var args := OS.get_cmdline_args()
	var env_server := OS.get_environment("SERVER_MODE")
	if "--server" in args or env_server == "1" or DisplayServer.get_name() == "headless":
		start_dedicated_server(server_port)

func load_server_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		server_host = str(cfg.get_value("server", "host", DEFAULT_HOST))
		server_port = int(cfg.get_value("server", "port", DEFAULT_PORT))

func save_server_config(host: String, port: int) -> void:
	server_host = host.strip_edges()
	server_port = port
	var cfg := ConfigFile.new()
	cfg.set_value("server", "host", server_host)
	cfg.set_value("server", "port", server_port)
	cfg.save(CONFIG_PATH)

func start_dedicated_server(port: int = DEFAULT_PORT) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 64)
	if err != OK:
		push_error("Failed to start ENet dedicated server on UDP port %d (err %d)" % [port, err])
		return
	multiplayer.multiplayer_peer = peer
	is_dedicated_server = true
	multiplayer.peer_connected.connect(_on_server_peer_connected)
	multiplayer.peer_disconnected.connect(_on_server_peer_disconnected)
	print("[Project 1v1 Server] Listening on UDP port %d" % port)

func connect_to_server(host: String, port: int, on_connected_action: Callable) -> void:
	disconnect_network()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		connection_failed.emit("Could not create ENet client for %s:%d" % [host, port])
		return
	multiplayer.multiplayer_peer = peer
	is_online_match = true
	status_changed.emit("Connecting to %s:%d..." % [host, port])

	multiplayer.connected_to_server.connect(func():
		status_changed.emit("Connected to %s:%d" % [host, port])
		on_connected_action.call()
	, CONNECT_ONE_SHOT)

	multiplayer.connection_failed.connect(func():
		disconnect_network()
		connection_failed.emit("Connection timed out to %s:%d" % [host, port])
	, CONNECT_ONE_SHOT)

func disconnect_network() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_online_match = false

func request_quick_match() -> void:
	rpc_id(1, "_server_enqueue_quick_match")

func request_create_room() -> void:
	rpc_id(1, "_server_create_room")

func request_join_room(code: String) -> void:
	rpc_id(1, "_server_join_room", code.strip_edges().to_upper())

func _on_server_peer_connected(peer_id: int) -> void:
	print("[Server] Peer connected: %d" % peer_id)

func _on_server_peer_disconnected(peer_id: int) -> void:
	print("[Server] Peer disconnected: %d" % peer_id)
	quick_match_queue.erase(peer_id)
	for code in room_codes.keys():
		if room_codes[code] == peer_id:
			room_codes.erase(code)
	if active_pairs.has(peer_id):
		var opp: int = active_pairs[peer_id]
		active_pairs.erase(peer_id)
		active_pairs.erase(opp)
		rpc_id(opp, "_client_opponent_left")

@rpc("any_peer", "reliable")
func _server_enqueue_quick_match() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not (sender in quick_match_queue):
		quick_match_queue.append(sender)
	rpc_id(sender, "_client_status", "In Quick-Match queue... waiting for opponent.")
	if quick_match_queue.size() >= 2:
		var p1: int = quick_match_queue.pop_front()
		var p2: int = quick_match_queue.pop_front()
		_pair_players(p1, p2)

@rpc("any_peer", "reliable")
func _server_create_room() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var code := _generate_room_code()
	room_codes[code] = sender
	rpc_id(sender, "_client_room_created", code)

@rpc("any_peer", "reliable")
func _server_join_room(code: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not room_codes.has(code):
		rpc_id(sender, "_client_status", "Room code '%s' not found." % code)
		return
	var host_peer: int = room_codes[code]
	if host_peer == sender:
		return
	room_codes.erase(code)
	_pair_players(host_peer, sender)

func _pair_players(p1: int, p2: int) -> void:
	active_pairs[p1] = p2
	active_pairs[p2] = p1
	print("[Server] Paired 1v1 match: %d vs %d" % [p1, p2])
	rpc_id(p1, "_client_match_found", 0, p2)
	rpc_id(p2, "_client_match_found", 1, p1)

func _generate_room_code() -> String:
	const CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var code := ""
	for _i in range(4):
		code += CHARS[randi() % CHARS.length()]
	if room_codes.has(code):
		return _generate_room_code()
	return code

@rpc("authority", "reliable")
func _client_status(msg: String) -> void:
	status_changed.emit(msg)

@rpc("authority", "reliable")
func _client_room_created(code: String) -> void:
	room_code_created.emit(code)
	status_changed.emit("Room %s created. Share code with your opponent!" % code)

@rpc("authority", "reliable")
func _client_match_found(slot: int, opponent_peer_id: int) -> void:
	match_ready.emit(true, slot, opponent_peer_id)

@rpc("authority", "reliable")
func _client_opponent_left() -> void:
	status_changed.emit("Opponent disconnected.")
