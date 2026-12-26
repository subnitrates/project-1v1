extends Node

# Non-blocking Discord Rich Presence (IPC) client for Project 1v1.
# Runs all named-pipe I/O on a background worker thread so it can NEVER
# block or freeze the main game loop. Fails silently if Discord is closed.

const CONFIG_PATH: String = "user://discord_config.cfg"
const DEFAULT_APP_ID: String = "1586498077546782825"

var app_id: String = DEFAULT_APP_ID
var session_start_unix: int = 0
var _mutex := Mutex.new()
var _pending_activity: Dictionary = {}
var _has_pending: bool = false
var _running: bool = false
var _thread: Thread = null
var _nonce_counter: int = 0

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	session_start_unix = int(Time.get_unix_time_from_system())
	_load_config()
	if not app_id.is_empty() and OS.get_name() == "Windows":
		_running = true
		_thread = Thread.new()
		_thread.start(_worker_loop)
	set_in_menu()

func _load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved := str(cfg.get_value("discord", "app_id", "")).strip_edges()
		if not saved.is_empty():
			app_id = saved

func set_in_menu() -> void:
	_queue_presence("In Menu", "Preparing for a 1v1", "project_1v1_logo", "Project 1v1", "", "", "")

func set_private_lobby(room_code: String) -> void:
	_queue_presence(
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
	_queue_presence(details, state, "project_1v1_logo", "Project 1v1", "weapon_" + weapon_id, weapon_short, "")

func _queue_presence(details: String, state: String, large_img: String, large_txt: String, small_img: String, small_txt: String, room_code: String) -> void:
	if DisplayServer.get_name() == "headless" or app_id.is_empty() or not _running:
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
		activity["party"] = {"id": "p1v1_" + room_code, "size": [1, 2]}
		activity["secrets"] = {"join": "room:" + room_code}

	_mutex.lock()
	_pending_activity = activity
	_has_pending = true
	_mutex.unlock()

func _worker_loop() -> void:
	var pipe: FileAccess = null
	var connected: bool = false

	while _running:
		var activity_to_send: Dictionary = {}
		var should_send: bool = false

		_mutex.lock()
		if _has_pending:
			activity_to_send = _pending_activity
			_has_pending = false
			should_send = true
		_mutex.unlock()

		if should_send:
			if not connected:
				pipe = _try_open_pipe()
				if pipe != null and _send_frame(pipe, 0, {"v": 1, "client_id": app_id}):
					connected = true
				else:
					if pipe != null:
						pipe.close()
						pipe = null

			if connected and pipe != null:
				_nonce_counter += 1
				var payload := {
					"cmd": "SET_ACTIVITY",
					"args": {"pid": OS.get_process_id(), "activity": activity_to_send},
					"nonce": str(_nonce_counter)
				}
				if not _send_frame(pipe, 1, payload):
					pipe.close()
					pipe = null
					connected = false

		OS.delay_msec(250)

	if pipe != null:
		pipe.close()

func _try_open_pipe() -> FileAccess:
	for i in range(10):
		var path := "\\\\.\\pipe\\discord-ipc-%d" % i
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ_WRITE)
			if f != null:
				return f
	return null

func _send_frame(pipe: FileAccess, opcode: int, payload: Dictionary) -> bool:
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
	_running = false
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
