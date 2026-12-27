extends Node

# Authoritative WebSocket Dedicated Server & Multi-Player Room Manager for Project 1v1.
# Uses WebSocketMultiplayerPeer over TCP (wss://1v1.hagenow.dev, 7777/tcp) so it works
# seamlessly behind Coolify / Traefik / Cloudflare with zero UDP port-forwarding.
# Supports 2-12 player custom game rooms with host-owned GameModeConfig syncing,
# team assignment, and Quick Match 1v1 matchmaking.

signal status_changed(message: String)
signal room_updated(room_data: Dictionary)
signal room_match_started(room_data: Dictionary)
signal room_peer_left(peer_id: int, room_data: Dictionary)
signal connection_failed(reason: String)

# Real-time N-player match relay signals
signal remote_state_received(peer_id: int, pos: Vector3, rot_y: float, head_x: float, action_flags: int)
signal remote_shot_received(peer_id: int, from_pos: Vector3, to_pos: Vector3, weapon_id: String)
signal remote_hit_received(attacker_peer_id: int, target_id: int, damage: float, was_headshot: bool)
signal remote_eliminated_received(victim_peer_id: int, killer_peer_id: int, was_headshot: bool, weapon_id: String)
signal remote_respawn_received(peer_id: int, pos: Vector3, yaw: float, weapon_id: String)
signal remote_toy_break_received(prop_id: String)
signal remote_prop_state_received(prop_id: String, pos: Vector3, rot: Vector3)
signal remote_cart_state_received(cart_id: String, pos: Vector3, yaw: float, driver_id: int)

const GameModeConfigScript := preload("res://scripts/game/game_mode_config.gd")

const DEFAULT_URL: String = "wss://1v1.hagenow.dev"
const DEFAULT_PORT: int = 7777
const MAX_SERVER_PEERS: int = 64
const CONFIG_PATH: String = "user://server_config.cfg"

var server_url: String = DEFAULT_URL
var is_dedicated_server: bool = false
var is_online_match: bool = false
var local_peer_id: int = 1
var current_room: Dictionary = {}

# Server-side lobby state
var quick_match_queue: Array[int] = []
var rooms: Dictionary = {} # room_code -> { code, host_peer_id, members: {peer_id -> info}, mode_config: dict, state: "lobby"|"in_match" }
var peer_to_room: Dictionary = {} # peer_id -> room_code
var peer_names: Dictionary = {} # peer_id -> display_name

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
	print("[Project 1v1 Server] Listening on WebSocket port %d (max %d peers)" % [port, MAX_SERVER_PEERS])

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
		local_peer_id = multiplayer.get_unique_id()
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
	local_peer_id = 1
	current_room = {}

func is_room_host() -> bool:
	if current_room.is_empty():
		return true
	return int(current_room.get("host_peer_id", -1)) == local_peer_id

# --- Client -> Server Lobby Requests ---

func request_quick_match(player_name: String = "") -> void:
	rpc_id(1, "_server_enqueue_quick_match", player_name)

func request_create_room(player_name: String = "", config_dict: Dictionary = {}) -> void:
	rpc_id(1, "_server_create_room", player_name, config_dict)

func request_join_room(code: String, player_name: String = "") -> void:
	rpc_id(1, "_server_join_room", code.strip_edges().to_upper(), player_name)

func request_update_room_config(config_dict: Dictionary) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_update_room_config", config_dict)

func request_set_team(team: int) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_set_team", team)

func request_start_room_match() -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_start_room_match")

func request_return_to_lobby() -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_return_to_lobby")

# --- Client -> Server Gameplay Relay Helpers ---

func send_player_state(pos: Vector3, rot_y: float, head_x: float, action_flags: int) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_state", pos, rot_y, head_x, action_flags)

func send_actor_state(actor_id: int, pos: Vector3, rot_y: float, head_x: float, action_flags: int) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_actor_state", actor_id, pos, rot_y, head_x, action_flags)

func send_shot(from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_shot", from_pos, to_pos, weapon_id)

func send_actor_shot(actor_id: int, from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_actor_shot", actor_id, from_pos, to_pos, weapon_id)

func send_hit(target_peer_id: int, damage: float, was_headshot: bool) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_hit", target_peer_id, damage, was_headshot)

func send_actor_hit(attacker_id: int, target_id: int, damage: float, was_headshot: bool) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_actor_hit", attacker_id, target_id, damage, was_headshot)

func send_eliminated(victim_peer_id: int, killer_peer_id: int, was_headshot: bool, weapon_id: String) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_eliminated", victim_peer_id, killer_peer_id, was_headshot, weapon_id)

func send_respawn(pos: Vector3, yaw: float, weapon_id: String) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_respawn", pos, yaw, weapon_id)

func send_actor_respawn(actor_id: int, pos: Vector3, yaw: float, weapon_id: String) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_actor_respawn", actor_id, pos, yaw, weapon_id)

func send_toy_break(prop_id: String) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_toy_break", prop_id)

func send_prop_state(prop_id: String, pos: Vector3, rot: Vector3) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_prop_state", prop_id, pos, rot)

func send_cart_state(cart_id: String, pos: Vector3, yaw: float, driver_id: int) -> void:
	if is_online_match and multiplayer.multiplayer_peer != null:
		rpc_id(1, "_server_relay_cart_state", cart_id, pos, yaw, driver_id)

# --- Server Peer Lifecycle ---

func _on_server_peer_connected(peer_id: int) -> void:
	if multiplayer.get_peers().size() > MAX_SERVER_PEERS:
		print("[Server] Rejecting peer %d: server cap reached" % peer_id)
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)
		return
	print("[Server] Peer connected: %d" % peer_id)

func _on_server_peer_disconnected(peer_id: int) -> void:
	print("[Server] Peer disconnected: %d" % peer_id)
	quick_match_queue.erase(peer_id)
	peer_names.erase(peer_id)
	if not peer_to_room.has(peer_id):
		return
	var code: String = peer_to_room[peer_id]
	peer_to_room.erase(peer_id)
	if not rooms.has(code):
		return
	var room: Dictionary = rooms[code]
	var members: Dictionary = room["members"]
	members.erase(peer_id)

	if members.is_empty():
		rooms.erase(code)
		print("[Server] Room %s closed (empty)" % code)
		return

	# Migrate host if host left
	if int(room["host_peer_id"]) == peer_id:
		var remaining_ids: Array = members.keys()
		room["host_peer_id"] = int(remaining_ids[0])
		print("[Server] Room %s host migrated to %d" % [code, room["host_peer_id"]])

	_reassign_slots(room)
	for other_id in members.keys():
		rpc_id(int(other_id), "_client_room_peer_left", peer_id, _serialize_room(room))

func _sanitize_name(raw: String, peer_id: int) -> String:
	var cleaned := raw.strip_edges().substr(0, 16)
	if cleaned.is_empty():
		return "Player %d" % (peer_id % 1000)
	return cleaned

func _pick_balanced_team(room: Dictionary) -> int:
	var count_a := 0
	var count_b := 0
	for m in room["members"].values():
		if int(m["team"]) == 0:
			count_a += 1
		else:
			count_b += 1
	return 0 if count_a <= count_b else 1

func _reassign_slots(room: Dictionary) -> void:
	var idx := 0
	var members: Dictionary = room["members"]
	var keys: Array = members.keys()
	keys.sort()
	for pid in keys:
		members[pid]["slot"] = idx
		idx += 1

func _serialize_room(room: Dictionary) -> Dictionary:
	var member_list: Array = []
	var members: Dictionary = room["members"]
	var keys: Array = members.keys()
	keys.sort()
	for pid in keys:
		member_list.append(members[pid].duplicate())
	return {
		"code": room["code"],
		"host_peer_id": room["host_peer_id"],
		"members": member_list,
		"mode_config": room["mode_config"].duplicate(true),
		"state": room["state"]
	}

func _broadcast_room_updated(room: Dictionary) -> void:
	var payload := _serialize_room(room)
	for pid in room["members"].keys():
		rpc_id(int(pid), "_client_room_updated", payload)

func _generate_room_code() -> String:
	const CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var code := ""
	for _i in range(4):
		code += CHARS[randi() % CHARS.length()]
	if rooms.has(code):
		return _generate_room_code()
	return code

# --- Server RPC Handlers ---

@rpc("any_peer", "reliable")
func _server_enqueue_quick_match(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	peer_names[sender] = _sanitize_name(player_name, sender)
	if not (sender in quick_match_queue):
		quick_match_queue.append(sender)
	rpc_id(sender, "_client_status", "Searching for opponent...")
	if quick_match_queue.size() >= 2:
		var p1: int = quick_match_queue.pop_front()
		var p2: int = quick_match_queue.pop_front()
		var code := _generate_room_code()
		var cfg: Dictionary = GameModeConfigScript.duel_1v1().to_dict()
		var room := {
			"code": code,
			"host_peer_id": p1,
			"members": {
				p1: {"peer_id": p1, "name": peer_names.get(p1, "Player 1"), "team": 0, "slot": 0},
				p2: {"peer_id": p2, "name": peer_names.get(p2, "Player 2"), "team": 1, "slot": 1}
			},
			"mode_config": cfg,
			"state": "in_match"
		}
		rooms[code] = room
		peer_to_room[p1] = code
		peer_to_room[p2] = code
		print("[Server] Quick Match room %s started: %d vs %d" % [code, p1, p2])
		var payload := _serialize_room(room)
		rpc_id(p1, "_client_room_match_started", payload)
		rpc_id(p2, "_client_room_match_started", payload)

@rpc("any_peer", "reliable")
func _server_create_room(player_name: String, config_dict: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var code := _generate_room_code()
	var cfg_obj = GameModeConfigScript.from_dict(config_dict) if not config_dict.is_empty() else GameModeConfigScript.duel_1v1()
	var pname := _sanitize_name(player_name, sender)
	peer_names[sender] = pname
	var room := {
		"code": code,
		"host_peer_id": sender,
		"members": {
			sender: {"peer_id": sender, "name": pname, "team": 0, "slot": 0}
		},
		"mode_config": cfg_obj.to_dict(),
		"state": "lobby"
	}
	rooms[code] = room
	peer_to_room[sender] = code
	print("[Server] Room %s created by peer %d" % [code, sender])
	_broadcast_room_updated(room)

@rpc("any_peer", "reliable")
func _server_join_room(code: String, player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not rooms.has(code):
		rpc_id(sender, "_client_status", "Room '%s' not found." % code)
		return
	var room: Dictionary = rooms[code]
	var max_p: int = clampi(int(room["mode_config"].get("max_players", 8)), 2, 12)
	if room["members"].size() >= max_p and not room["members"].has(sender):
		rpc_id(sender, "_client_status", "Room '%s' is full (%d/%d)." % [code, room["members"].size(), max_p])
		return
	if room["state"] != "lobby":
		rpc_id(sender, "_client_status", "Room '%s' is already in a match." % code)
		return

	var pname := _sanitize_name(player_name, sender)
	peer_names[sender] = pname
	var team := _pick_balanced_team(room)
	room["members"][sender] = {"peer_id": sender, "name": pname, "team": team, "slot": room["members"].size()}
	_reassign_slots(room)
	peer_to_room[sender] = code
	print("[Server] Peer %d joined room %s (%d/%d)" % [sender, code, room["members"].size(), max_p])
	_broadcast_room_updated(room)

@rpc("any_peer", "reliable")
func _server_update_room_config(config_dict: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not peer_to_room.has(sender):
		return
	var room: Dictionary = rooms.get(peer_to_room[sender], {})
	if room.is_empty() or int(room["host_peer_id"]) != sender:
		return
	var cfg_obj = GameModeConfigScript.from_dict(config_dict)
	room["mode_config"] = cfg_obj.to_dict()
	_broadcast_room_updated(room)

@rpc("any_peer", "reliable")
func _server_set_team(team: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not peer_to_room.has(sender):
		return
	var room: Dictionary = rooms.get(peer_to_room[sender], {})
	if room.is_empty() or not room["members"].has(sender):
		return
	room["members"][sender]["team"] = clampi(team, 0, 1)
	_broadcast_room_updated(room)

@rpc("any_peer", "reliable")
func _server_start_room_match() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not peer_to_room.has(sender):
		return
	var room: Dictionary = rooms.get(peer_to_room[sender], {})
	if room.is_empty() or int(room["host_peer_id"]) != sender:
		return
	room["state"] = "in_match"
	var payload := _serialize_room(room)
	print("[Server] Room %s starting match (%d players)" % [room["code"], room["members"].size()])
	for pid in room["members"].keys():
		rpc_id(int(pid), "_client_room_match_started", payload)

@rpc("any_peer", "reliable")
func _server_return_to_lobby() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not peer_to_room.has(sender):
		return
	var room: Dictionary = rooms.get(peer_to_room[sender], {})
	if room.is_empty() or int(room["host_peer_id"]) != sender:
		return
	room["state"] = "lobby"
	_broadcast_room_updated(room)

# --- Server Room-Wide Gameplay Relays ---

func _get_room_peers_except(sender: int) -> Array[int]:
	var result: Array[int] = []
	if not peer_to_room.has(sender):
		return result
	var room: Dictionary = rooms.get(peer_to_room[sender], {})
	if room.is_empty():
		return result
	for pid in room["members"].keys():
		var ipid := int(pid)
		if ipid != sender:
			result.append(ipid)
	return result

@rpc("any_peer", "unreliable_ordered")
func _server_relay_state(pos: Vector3, rot_y: float, head_x: float, action_flags: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_state", sender, pos, rot_y, head_x, action_flags)

@rpc("any_peer", "unreliable_ordered")
func _server_relay_actor_state(actor_id: int, pos: Vector3, rot_y: float, head_x: float, action_flags: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_state", actor_id, pos, rot_y, head_x, action_flags)

@rpc("any_peer", "reliable")
func _server_relay_shot(from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_shot", sender, from_pos, to_pos, weapon_id)

@rpc("any_peer", "reliable")
func _server_relay_actor_shot(actor_id: int, from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_shot", actor_id, from_pos, to_pos, weapon_id)

@rpc("any_peer", "reliable")
func _server_relay_hit(target_peer_id: int, damage: float, was_headshot: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var others := _get_room_peers_except(sender)
	if target_peer_id in others:
		rpc_id(target_peer_id, "_client_remote_hit", sender, target_peer_id, damage, was_headshot)
	else:
		# Target is a host-simulated bot (id >= 100): relay to room host
		if peer_to_room.has(sender):
			var room: Dictionary = rooms.get(peer_to_room[sender], {})
			if not room.is_empty():
				var host_id: int = int(room["host_peer_id"])
				if host_id != sender:
					rpc_id(host_id, "_client_remote_hit", sender, target_peer_id, damage, was_headshot)

@rpc("any_peer", "reliable")
func _server_relay_actor_hit(attacker_id: int, target_id: int, damage: float, was_headshot: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if target_id in _get_room_peers_except(sender):
		rpc_id(target_id, "_client_remote_hit", attacker_id, target_id, damage, was_headshot)

@rpc("any_peer", "reliable")
func _server_relay_eliminated(victim_peer_id: int, killer_peer_id: int, was_headshot: bool, weapon_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_eliminated", victim_peer_id, killer_peer_id, was_headshot, weapon_id)

@rpc("any_peer", "reliable")
func _server_relay_respawn(pos: Vector3, yaw: float, weapon_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_respawn", sender, pos, yaw, weapon_id)

@rpc("any_peer", "reliable")
func _server_relay_actor_respawn(actor_id: int, pos: Vector3, yaw: float, weapon_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_respawn", actor_id, pos, yaw, weapon_id)

@rpc("any_peer", "reliable")
func _server_relay_toy_break(prop_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_toy_break", prop_id)

@rpc("any_peer", "unreliable_ordered")
func _server_relay_prop_state(prop_id: String, pos: Vector3, rot: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_prop_state", prop_id, pos, rot)

@rpc("any_peer", "unreliable_ordered")
func _server_relay_cart_state(cart_id: String, pos: Vector3, yaw: float, driver_id: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	for pid in _get_room_peers_except(sender):
		rpc_id(pid, "_client_remote_cart_state", cart_id, pos, yaw, driver_id)

# --- Client RPC Receivers ---

@rpc("authority", "reliable")
func _client_status(msg: String) -> void:
	status_changed.emit(msg)

@rpc("authority", "reliable")
func _client_room_updated(room_data: Dictionary) -> void:
	current_room = room_data
	room_updated.emit(room_data)

@rpc("authority", "reliable")
func _client_room_match_started(room_data: Dictionary) -> void:
	current_room = room_data
	room_match_started.emit(room_data)

@rpc("authority", "reliable")
func _client_room_peer_left(peer_id: int, room_data: Dictionary) -> void:
	current_room = room_data
	room_peer_left.emit(peer_id, room_data)

@rpc("authority", "unreliable_ordered")
func _client_remote_state(peer_id: int, pos: Vector3, rot_y: float, head_x: float, action_flags: int) -> void:
	remote_state_received.emit(peer_id, pos, rot_y, head_x, action_flags)

@rpc("authority", "reliable")
func _client_remote_shot(peer_id: int, from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	remote_shot_received.emit(peer_id, from_pos, to_pos, weapon_id)

@rpc("authority", "reliable")
func _client_remote_hit(attacker_peer_id: int, target_id: int, damage: float, was_headshot: bool) -> void:
	remote_hit_received.emit(attacker_peer_id, target_id, damage, was_headshot)

@rpc("authority", "reliable")
func _client_remote_eliminated(victim_peer_id: int, killer_peer_id: int, was_headshot: bool, weapon_id: String) -> void:
	remote_eliminated_received.emit(victim_peer_id, killer_peer_id, was_headshot, weapon_id)

@rpc("authority", "reliable")
func _client_remote_respawn(peer_id: int, pos: Vector3, yaw: float, weapon_id: String) -> void:
	remote_respawn_received.emit(peer_id, pos, yaw, weapon_id)

@rpc("authority", "reliable")
func _client_remote_toy_break(prop_id: String) -> void:
	remote_toy_break_received.emit(prop_id)

@rpc("authority", "unreliable_ordered")
func _client_remote_prop_state(prop_id: String, pos: Vector3, rot: Vector3) -> void:
	remote_prop_state_received.emit(prop_id, pos, rot)

@rpc("authority", "unreliable_ordered")
func _client_remote_cart_state(cart_id: String, pos: Vector3, yaw: float, driver_id: int) -> void:
	remote_cart_state_received.emit(cart_id, pos, yaw, driver_id)
