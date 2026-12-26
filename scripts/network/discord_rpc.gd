extends Node

# Pure-GDScript Discord Rich Presence (IPC) client for Project 1v1.
# Connects silently to Discord's local Windows named pipe (\\.\pipe\discord-ipc-0..9)
# if Discord is running and a Discord Application ID is configured.
# Fails completely silently when Discord is closed or unconfigured.

const CONFIG_PATH: String = "user://discord_config.cfg"
const DEFAULT_APP_ID: String = "1586498077546782825" # Paste your Discord Application ID here or set in Settings

var app_id: String = DEFAULT_APP_ID
var pipe: FileAccess = null
var connected: bool = false
var nonce_counter: int = 0
var session_start_unix: int = 0

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	session_start_unix = int(Time.get_unix_time_from_system())
	_load_config()
	try_connect()
	set_in_menu()

func _load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved := str(cfg.get_value("discord", "app_id", "")).strip_edges()
		if not saved.is_empty():
			app_id = saved

func save_app_id(new_id: String) -> void:
	app_id = new_id.strip_edges()
	var cfg := ConfigFile.new()
	cfg.set_value("discord", "app_id", app_id)
	cfg.save(CONFIG_PATH)
	disconnect_rpc()
	try_connect()
	set_in_menu()

func try_connect() -> void:
	if connected or app_id.is_empty():
		return
	if OS.get_name() != "Windows":
		return
	for i in range(10):
		var path := "\\\\.\\pipe\\discord-ipc-%d" % i
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ_WRITE)
			if f != null:
				pipe = f
				if _send_frame(0, {"v": 1, "client_id": app_id}):
					connected = true
					return
				else:
					pipe = null

func disconnect_rpc() -> void:
	if pipe != null:
		pipe.close()
		pipe = null
	connected = false

func set_in_menu() -> void:
	update_presence("In Menu", "Preparing for a 1v1", "project_1v1_logo", "Project 1v1", "", "", "")

func set_private_lobby(room_code: String) -> void:
	update_presence(
		"In Private Lobby",
		"Waiting for opponent (Code: %s)" % room_code,
		"project_1v1_logo",
		"Project 1v1",
		"",
		"",
		room_code
	)

func set_match_state(is_online: bool, round_num: int, score_p0: int, score_p1: int, weapon_id: String, weapon_short: String) -> void:
	var details := "1v1 Match - Round %d (%d-%d)" % [round_num, score_p0, score_p1] if is_online else "Practicing vs. Bot - Round %d (%d-%d)" % [round_num, score_p0, score_p1]
	var state := "Weapon: %s" % weapon_short
	update_presence(details, state, "project_1v1_logo", "Project 1v1", "weapon_" + weapon_id, weapon_short, "")

func update_presence(details: String, state: String, large_img: String, large_txt: String, small_img: String, small_txt: String, room_code: String) -> void:
	if DisplayServer.get_name() == "headless" or app_id.is_empty():
		return
	if not connected:
		try_connect()
	if not connected or pipe == null:
		return

	var assets: Dictionary = {}
	if not large_img.is_empty():
		assets["large_image"] = large_img
		assets["large_text"] = large_txt
	if not small_img.is_empty():
		assets["small_image"] = small_img
		assets["small_text"] = small_txt

	var activity: Dictionary = {
		"details": details,
		"state": state,
		"timestamps": {"start": session_start_unix},
		"assets": assets
	}

	if not room_code.is_empty():
		activity["party"] = {
			"id": "p1v1_" + room_code,
			"size": [1, 2]
		}
		activity["secrets"] = {
			"join": "room:" + room_code
		}

	nonce_counter += 1
	var payload := {
		"cmd": "SET_ACTIVITY",
		"args": {
			"pid": OS.get_process_id(),
			"activity": activity
		},
		"nonce": str(nonce_counter)
	}
	if not _send_frame(1, payload):
		disconnect_rpc()

func _send_frame(opcode: int, payload: Dictionary) -> bool:
	if pipe == null:
		return false
	var json_bytes := JSON.stringify(payload).to_utf8_buffer()
	var buf := PackedByteArray()
	buf.resize(8)
	buf.encode_u32(0, opcode)
	buf.encode_u32(4, json_bytes.size())
	buf.append_array(json_bytes)
	pipe.store_buffer(buf)
	pipe.flush()
	return pipe.get_error() == OK

func _exit_tree() -> void:
	disconnect_rpc()
