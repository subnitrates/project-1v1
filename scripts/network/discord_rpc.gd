extends Node

# Lightweight live Discord Rich Presence state publisher for Project 1v1.
# Writes current match state (In Menu, Round/Score, Weapon, Private Lobby) to
# user://discord_state.json, which Sub Studio Launcher bridges to Discord IPC
# natively without blocking the game loop.

const STATE_PATH: String = "user://discord_state.json"

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	set_in_menu()

func set_in_menu() -> void:
	_write_state("In Menu", "Preparing for a 1v1", "project_1v1_logo", "Project 1v1", "", "", "")

func set_private_lobby(room_code: String) -> void:
	_write_state(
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
	_write_state(details, state, "project_1v1_logo", "Project 1v1", "weapon_" + weapon_id, weapon_short, "")

func _write_state(details: String, state: String, large_img: String, large_txt: String, small_img: String, small_txt: String, room_code: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var data := {
		"details": details,
		"state": state,
		"large_image": large_img,
		"large_text": large_txt,
		"small_image": small_img,
		"small_text": small_txt,
		"room_code": room_code
	}
	var f := FileAccess.open(STATE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()

func _exit_tree() -> void:
	if FileAccess.file_exists(STATE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STATE_PATH))
