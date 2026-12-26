extends Node3D

# Root scene controller for Project 1v1.
# Wires together MirroredArena, MatchManager, GameHUD, and the Main / Pause Menu.

const MirroredArenaScript := preload("res://scripts/arena/mirrored_arena.gd")
const MatchManagerScript := preload("res://scripts/game/match_manager.gd")
const GameHUDScript := preload("res://scripts/ui/hud.gd")

var arena: Node3D
var match_manager: Node
var hud: CanvasLayer

var menu_layer: CanvasLayer
var menu_panel: PanelContainer
var status_label: Label
var server_host_input: LineEdit
var server_port_input: LineEdit
var room_code_input: LineEdit
var match_active: bool = false

func _ready() -> void:
	arena = MirroredArenaScript.new()
	add_child(arena)

	match_manager = MatchManagerScript.new()
	add_child(match_manager)

	hud = GameHUDScript.new()
	add_child(hud)

	match_manager.round_state_changed.connect(hud.update_round_state)
	match_manager.overtime_progress_changed.connect(hud.update_overtime_progress)
	match_manager.match_finished.connect(_on_match_finished)

	NetworkManager.status_changed.connect(_on_network_status)
	NetworkManager.connection_failed.connect(_on_network_status)
	NetworkManager.room_code_created.connect(_on_room_code_created)

	# Only build UI when not running as a headless dedicated server.
	if not NetworkManager.is_dedicated_server:
		_build_menu_ui()

func _unhandled_input(event: InputEvent) -> void:
	if NetworkManager.is_dedicated_server:
		return
	if event.is_action_pressed("pause_menu") and match_active:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			menu_layer.visible = true
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			menu_layer.visible = false

func _build_menu_ui() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 10
	add_child(menu_layer)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.10, 0.86)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(center)

	menu_panel = PanelContainer.new()
	menu_panel.custom_minimum_size = Vector2(520, 0)
	center.add_child(menu_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	menu_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "PROJECT 1v1"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Mirrored Arena | Shared Round Weapons | First to 7 | Halo Shields"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.7, 0.78, 0.88))
	vbox.add_child(subtitle)

	var btn_bot := Button.new()
	btn_bot.text = "PLAY SOLO VS PRACTICE BOT (INSTANT)"
	btn_bot.custom_minimum_size = Vector2(0, 44)
	btn_bot.pressed.connect(_start_bot_practice)
	vbox.add_child(btn_bot)

	var sep1 := HSeparator.new()
	vbox.add_child(sep1)

	var online_lbl := Label.new()
	online_lbl.text = "ONLINE DEDICATED SERVER (COOLIFY / ENET UDP)"
	online_lbl.add_theme_font_size_override("font_size", 12)
	online_lbl.add_theme_color_override("font_color", Color(0.58, 0.68, 0.8))
	vbox.add_child(online_lbl)

	var host_row := HBoxContainer.new()
	vbox.add_child(host_row)

	server_host_input = LineEdit.new()
	server_host_input.text = NetworkManager.server_host
	server_host_input.placeholder_text = "1v1.hagenow.dev"
	server_host_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_row.add_child(server_host_input)

	server_port_input = LineEdit.new()
	server_port_input.text = str(NetworkManager.server_port)
	server_port_input.custom_minimum_size = Vector2(80, 0)
	host_row.add_child(server_port_input)

	var btn_local := Button.new()
	btn_local.text = "Localhost"
	btn_local.pressed.connect(func():
		server_host_input.text = "127.0.0.1"
		server_port_input.text = "7777"
	)
	host_row.add_child(btn_local)

	var btn_quick := Button.new()
	btn_quick.text = "QUICK MATCH (QUEUE)"
	btn_quick.custom_minimum_size = Vector2(0, 38)
	btn_quick.pressed.connect(_on_quick_match_pressed)
	vbox.add_child(btn_quick)

	var room_row := HBoxContainer.new()
	vbox.add_child(room_row)

	var btn_create := Button.new()
	btn_create.text = "CREATE ROOM"
	btn_create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_create.pressed.connect(_on_create_room_pressed)
	room_row.add_child(btn_create)

	room_code_input = LineEdit.new()
	room_code_input.placeholder_text = "4-LETTER CODE"
	room_code_input.max_length = 4
	room_code_input.custom_minimum_size = Vector2(130, 0)
	room_row.add_child(room_code_input)

	var btn_join := Button.new()
	btn_join.text = "JOIN ROOM"
	btn_join.pressed.connect(_on_join_room_pressed)
	room_row.add_child(btn_join)

	status_label = Label.new()
	status_label.text = "Controls: WASD Move | Shift Sprint | Ctrl/C Slide | Space Jump | LMB Shoot | RMB ADS | R Reload | Esc Menu"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", Color(0.65, 0.75, 0.85))
	vbox.add_child(status_label)

	var btn_quit := Button.new()
	btn_quit.text = "QUIT TO DESKTOP"
	btn_quit.pressed.connect(func(): get_tree().quit())
	vbox.add_child(btn_quit)

func _start_bot_practice() -> void:
	match_manager.start_solo_bot_match(arena)
	var local_p = match_manager.get_local_player()
	if local_p:
		local_p.stats_changed.connect(hud.update_player_stats)
		local_p.hit_confirmed.connect(hud.flash_hitmarker)
	match_active = true
	menu_layer.visible = false
	hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _save_server_fields() -> void:
	var host := server_host_input.text.strip_edges()
	var port := int(server_port_input.text.strip_edges())
	if port <= 0:
		port = NetworkManager.DEFAULT_PORT
	NetworkManager.save_server_config(host, port)

func _on_quick_match_pressed() -> void:
	_save_server_fields()
	NetworkManager.connect_to_server(NetworkManager.server_host, NetworkManager.server_port, func():
		NetworkManager.request_quick_match()
	)

func _on_create_room_pressed() -> void:
	_save_server_fields()
	NetworkManager.connect_to_server(NetworkManager.server_host, NetworkManager.server_port, func():
		NetworkManager.request_create_room()
	)

func _on_join_room_pressed() -> void:
	var code := room_code_input.text.strip_edges().to_upper()
	if code.length() != 4:
		status_label.text = "Enter a 4-letter room code first."
		return
	_save_server_fields()
	NetworkManager.connect_to_server(NetworkManager.server_host, NetworkManager.server_port, func():
		NetworkManager.request_join_room(code)
	)

func _on_room_code_created(code: String) -> void:
	room_code_input.text = code

func _on_network_status(msg: String) -> void:
	if status_label:
		status_label.text = msg

func _on_match_finished(winner_slot: int, score_p0: int, score_p1: int) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer.visible = true
	if status_label:
		var verdict := "VICTORY" if winner_slot == 0 else "DEFEAT"
		status_label.text = "%s (%d - %d). Click Play Solo to rematch!" % [verdict, score_p0, score_p1]
