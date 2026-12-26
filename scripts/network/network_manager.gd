extends Node

# Authoritative WebSocket Dedicated Server & Lobby Manager for Project 1v1.
# Uses WebSocketMultiplayerPeer so it works seamlessly behind Coolify / Traefik /
# Nginx Proxy Manager / Cloudflare (wss://1v1.hagenow.dev) with zero UDP port-forwarding.

signal status_changed(message: String)
signal room_code_created(code: String)
signal match_ready(is_online: bool, local_slot: int, opponent_peer_id: int)
signal connection_failed(reason: String)
signal opponent_disconnected()

# Real-time match relay signals
signal remote_state_received(pos: Vector3, rot_y: float, head_x: float, sliding: bool)
signal remote_shot_received(from_pos: Vector3, to_pos: Vector3, weapon_id: String)
signal remote_hit_received(damage: float, was_headshot: bool)
signal remote_eliminated_received(victim_slot: int, killer_slot: int, was_headshot: bool)

const DEFAULT_URL: String = "wss://1v1.hagenow.dev"
const DEFAULT_PORT: int = 7777
const CONFIG_PATH: String = "user://server_config.cfg"

var server_url: String = DEFAULT_URL
var is_dedicated_server: bool = false
var is_online_match: bool = false
var current_opponent_id: int = 0

# Server-side lobby state
var quick_match_queue: Array[int] = []
var room_codes: Dictionary = {} # code -> host_peer_id
var active_pairs: Dictionary = {} # peer_id -> opponent_peer_id

func _ready() -> void:
	load_server_config()
	var args := OS.get_cmdline_args()
	var env_server := OS.get_environment("SERVER_MODE")
	if "--server" in args or env_server == "1" or DisplayServer.get_name() == "headless":
		var port := int(OS.get_environment("PORT"))
		if port <= 0:
			port = DEFAULT_PORT
		start_dedicated_server(port)

func load_server_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		server_url = str(cfg.get_value("server", "url", DEFAULT_URL)).strip_edges()
		if server_url.is_empty():
			server_url = DEFAULT_URL

func save_server_config(url: String) -> void:
	server_url = url.strip_edges()
	if server_url.is_empty():
		server_url = DEFAULT_URL
	var cfg := ConfigFile.new()
	cfg.set_value("server", "url", server_url)
	cfg.save(CONFIG_PATH)

func start_dedicated_server(port: int = DEFAULT_PORT) -> void:
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_server(port)
	if err != OK:
		push_error("Failed to start WebSocket dedicated server on port %d (err %d)" % [port, err])
		return
	multiplayer.multiplayer_peer = peer
	is_dedicated_server = true
	multiplayer.peer_connected.connect(_on_server_peer_connected)
	multiplayer.peer_disconnected.connect(_on_server_peer_disconnected)
	print("[Project 1v1 Server] Listening on WebSocket port %d" % port)

func connect_to_server(url: String, on_connected_action: Callable) -> void:
	disconnect_network()
	var target_url := url.strip_edges()
	if not target_url.begins_with("ws://") and not target_url.begins_with("wss://"):
		target_url = "wss://" + target_url

	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_client(target_url)
	if err != OK:
		connection_failed.emit("Could not connect to server (%s)." % target_url)
		return
	multiplayer.multiplayer_peer = peer
	is_online_match = true
	status_changed.emit("Connecting...")

	multiplayer.connected_to_server.connect(func():
		status_changed.emit("Connected.")
		on_connected_action.call()
	, CONNECT_ONE_SHOT)

	multiplayer.connection_failed.connect(func():
		disconnect_network()
		connection_failed.emit("Unable to reach server. Check your connection or Direct Connect address.")
	, CONNECT_ONE_SHOT)

func disconnect_network() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_online_match = false
	current_opponent_id = 0

func request_quick_match() -> void:
	rpc_id(1, "_server_enqueue_quick_match")

func request_create_room() -> void:
	rpc_id(1, "_server_create_room")

func request_join_room(code: String) -> void:
	rpc_id(1, "_server_join_room", code.strip_edges().to_upper())

# Match gameplay relay helpers
func send_player_state(pos: Vector3, rot_y: float, head_x: float, sliding: bool) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_state", pos, rot_y, head_x, sliding)

func send_shot(from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_shot", from_pos, to_pos, weapon_id)

func send_hit(damage: float, was_headshot: bool) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_hit", damage, was_headshot)

func send_eliminated(victim_slot: int, killer_slot: int, was_headshot: bool) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_eliminated", victim_slot, killer_slot, was_headshot)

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
	rpc_id(sender, "_client_status", "Searching for opponent...")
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
		rpc_id(sender, "_client_status", "Room '%s' not found." % code)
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

# Server relays for active 1v1 match
@rpc("any_peer", "unreliable_ordered")
func _server_relay_state(pos: Vector3, rot_y: float, head_x: float, sliding: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if active_pairs.has(sender):
		rpc_id(active_pairs[sender], "_client_remote_state", pos, rot_y, head_x, sliding)

@rpc("any_peer", "reliable")
func _server_relay_shot(from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if active_pairs.has(sender):
		rpc_id(active_pairs[sender], "_client_remote_shot", from_pos, to_pos, weapon_id)

@rpc("any_peer", "reliable")
func _server_relay_hit(damage: float, was_headshot: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if active_pairs.has(sender):
		rpc_id(active_pairs[sender], "_client_remote_hit", damage, was_headshot)

@rpc("any_peer", "reliable")
func _server_relay_eliminated(victim_slot: int, killer_slot: int, was_headshot: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if active_pairs.has(sender):
		rpc_id(active_pairs[sender], "_client_remote_eliminated", victim_slot, killer_slot, was_headshot)

# Client RPC receivers
@rpc("authority", "reliable")
func _client_status(msg: String) -> void:
	status_changed.emit(msg)

@rpc("authority", "reliable")
func _client_room_created(code: String) -> void:
	room_code_created.emit(code)

@rpc("authority", "reliable")
func _client_match_found(slot: int, opponent_peer_id: int) -> void:
	current_opponent_id = opponent_peer_id
	match_ready.emit(true, slot, opponent_peer_id)

@rpc("authority", "reliable")
func _client_opponent_left() -> void:
	opponent_disconnected.emit()

@rpc("authority", "unreliable_ordered")
func _client_remote_state(pos: Vector3, rot_y: float, head_x: float, sliding: bool) -> void:
	remote_state_received.emit(pos, rot_y, head_x, sliding)

@rpc("authority", "reliable")
func _client_remote_shot(from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	remote_shot_received.emit(from_pos, to_pos, weapon_id)

@rpc("authority", "reliable")
func _client_remote_hit(damage: float, was_headshot: bool) -> void:
	remote_hit_received.emit(damage, was_headshot)

@rpc("authority", "reliable")
func _client_remote_eliminated(victim_slot: int, killer_slot: int, was_headshot: bool) -> void:
	remote_eliminated_received.emit(victim_slot, killer_slot, was_headshot)
