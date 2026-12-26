extends Node3D

# Root scene controller for Project 1v1.
# Wires MirroredArena, MatchManager, GameHUD, F1 FPS overlay toggle,
# and a clean Main / Settings / Pause Menu.

const MirroredArenaScript := preload("res://scripts/arena/mirrored_arena.gd")
const MatchManagerScript := preload("res://scripts/game/match_manager.gd")
const GameHUDScript := preload("res://scripts/ui/hud.gd")
const SETTINGS_PATH: String = "user://player_settings.cfg"

var arena: Node3D
var match_manager: Node
var hud: CanvasLayer

var menu_layer: CanvasLayer
var main_view: VBoxContainer
var settings_view: VBoxContainer
var resume_btn: Button
var status_label: Label
var server_host_input: LineEdit
var server_port_input: LineEdit
var room_code_input: LineEdit
var diff_option: OptionButton
var fps_check: CheckBox

var match_active: bool = false

# Saved settings
var mouse_sensitivity: float = 0.0022
var player_fov: float = 84.0
var bot_difficulty: int = 1
var vsync_enabled: bool = false
var fps_cap_index: int = 0 # 0=Uncapped, 1=240, 2=144, 3=120, 4=60
var fullscreen_enabled: bool = false
var shadows_enabled: bool = true
var master_volume: float = 0.85
var show_fps: bool = false

const FPS_CAPS: Array[int] = [0, 240, 144, 120, 60]

func _ready() -> void:
	_load_player_settings()

	arena = MirroredArenaScript.new()
	add_child(arena)

	match_manager = MatchManagerScript.new()
	add_child(match_manager)

	hud = GameHUDScript.new()
	add_child(hud)

	match_manager.round_state_changed.connect(hud.update_round_state)
	match_manager.overtime_progress_changed.connect(hud.update_overtime_progress)
	match_manager.match_finished.connect(_on_match_finished)
	match_manager.event_logged.connect(hud.push_event_log)

	NetworkManager.status_changed.connect(_on_network_status)
	NetworkManager.connection_failed.connect(_on_network_status)
	NetworkManager.room_code_created.connect(_on_room_code_created)

	_apply_runtime_settings()

	if not NetworkManager.is_dedicated_server:
		_build_menu_ui()

func _load_player_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		mouse_sensitivity = float(cfg.get_value("player", "sensitivity", 0.0022))
		player_fov = float(cfg.get_value("player", "fov", 84.0))
		bot_difficulty = int(cfg.get_value("player", "bot_difficulty", 1))
		vsync_enabled = bool(cfg.get_value("video", "vsync", false))
		fps_cap_index = clampi(int(cfg.get_value("video", "fps_cap_index", 0)), 0, FPS_CAPS.size() - 1)
		fullscreen_enabled = bool(cfg.get_value("video", "fullscreen", false))
		shadows_enabled = bool(cfg.get_value("video", "shadows", true))
		master_volume = float(cfg.get_value("audio", "master_volume", 0.85))
		show_fps = bool(cfg.get_value("hud", "show_fps", false))

func _save_player_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "sensitivity", mouse_sensitivity)
	cfg.set_value("player", "fov", player_fov)
	cfg.set_value("player", "bot_difficulty", bot_difficulty)
	cfg.set_value("video", "vsync", vsync_enabled)
	cfg.set_value("video", "fps_cap_index", fps_cap_index)
	cfg.set_value("video", "fullscreen", fullscreen_enabled)
	cfg.set_value("video", "shadows", shadows_enabled)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("hud", "show_fps", show_fps)
	cfg.save(SETTINGS_PATH)

func _apply_runtime_settings() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
		)
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED
		)
	Engine.max_fps = FPS_CAPS[fps_cap_index]
	SfxManager.set_master_volume(master_volume)
	if arena:
		arena.set_shadows_enabled(shadows_enabled)
	if hud:
		hud.set_fps_visible(show_fps)
	if fps_check:
		fps_check.button_pressed = show_fps
	var local_p = match_manager.get_local_player() if match_manager else null
	if local_p:
		local_p.mouse_sensitivity = mouse_sensitivity
		local_p.base_fov = player_fov

func _unhandled_input(event: InputEvent) -> void:
	if NetworkManager.is_dedicated_server:
		return

	# F1 toggles the FPS / frame-time counter at any time!
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		show_fps = not show_fps
		_save_player_settings()
		_apply_runtime_settings()
		return

	if event.is_action_pressed("pause_menu") and match_active:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			menu_layer.visible = true
			main_view.visible = true
			settings_view.visible = false
			if resume_btn:
				resume_btn.visible = true
		else:
			_resume_match()

func _resume_match() -> void:
	_apply_runtime_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_layer.visible = false

func _make_button_style(bg: Color, radius: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

func _build_menu_ui() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 10
	add_child(menu_layer)

	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.06, 0.09, 0.84)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(center)

	var menu_panel := PanelContainer.new()
	menu_panel.custom_minimum_size = Vector2(580, 0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.11, 0.16, 0.96)
	panel_style.border_color = Color(0.22, 0.34, 0.48, 0.95)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(14)
	menu_panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(menu_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	menu_panel.add_child(margin)

	var root_box := VBoxContainer.new()
	margin.add_child(root_box)

	_build_main_view(root_box)
	_build_settings_view(root_box)

func _build_main_view(parent: VBoxContainer) -> void:
	main_view = VBoxContainer.new()
	main_view.add_theme_constant_override("separation", 12)
	parent.add_child(main_view)

	var title := Label.new()
	title.text = "PROJECT 1v1"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color(0.22, 0.78, 1.0))
	main_view.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Mirrored Arena  |  5 Shared Weapons  |  First to 7  |  Halo Shields"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
	main_view.add_child(subtitle)

	resume_btn = Button.new()
	resume_btn.text = "RESUME MATCH"
	resume_btn.visible = false
	resume_btn.add_theme_stylebox_override("normal", _make_button_style(Color(0.13, 0.65, 0.36)))
	resume_btn.add_theme_stylebox_override("hover", _make_button_style(Color(0.16, 0.74, 0.42)))
	resume_btn.pressed.connect(_resume_match)
	main_view.add_child(resume_btn)

	var solo_row := HBoxContainer.new()
	solo_row.add_theme_constant_override("separation", 10)
	main_view.add_child(solo_row)

	var btn_bot := Button.new()
	btn_bot.text = "PLAY SOLO VS PRACTICE BOT"
	btn_bot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_bot.add_theme_stylebox_override("normal", _make_button_style(Color(0.14, 0.56, 0.86)))
	btn_bot.add_theme_stylebox_override("hover", _make_button_style(Color(0.20, 0.68, 0.96)))
	btn_bot.pressed.connect(_start_bot_practice)
	solo_row.add_child(btn_bot)

	diff_option = OptionButton.new()
	diff_option.add_item("Easy Bot", 0)
	diff_option.add_item("Medium Bot", 1)
	diff_option.add_item("Sweaty Bot", 2)
	diff_option.selected = bot_difficulty
	diff_option.item_selected.connect(func(idx: int):
		bot_difficulty = idx
		_save_player_settings()
	)
	solo_row.add_child(diff_option)

	main_view.add_child(HSeparator.new())

	var online_lbl := Label.new()
	online_lbl.text = "ONLINE DEDICATED SERVER (COOLIFY / ENET UDP)"
	online_lbl.add_theme_font_size_override("font_size", 12)
	online_lbl.add_theme_color_override("font_color", Color(0.58, 0.68, 0.8))
	main_view.add_child(online_lbl)

	var host_row := HBoxContainer.new()
	main_view.add_child(host_row)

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

	var online_actions := HBoxContainer.new()
	online_actions.add_theme_constant_override("separation", 8)
	main_view.add_child(online_actions)

	var btn_quick := Button.new()
	btn_quick.text = "QUICK MATCH"
	btn_quick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_quick.pressed.connect(_on_quick_match_pressed)
	online_actions.add_child(btn_quick)

	var btn_create := Button.new()
	btn_create.text = "CREATE ROOM"
	btn_create.pressed.connect(_on_create_room_pressed)
	online_actions.add_child(btn_create)

	room_code_input = LineEdit.new()
	room_code_input.placeholder_text = "CODE"
	room_code_input.max_length = 4
	room_code_input.custom_minimum_size = Vector2(78, 0)
	online_actions.add_child(room_code_input)

	var btn_join := Button.new()
	btn_join.text = "JOIN"
	btn_join.pressed.connect(_on_join_room_pressed)
	online_actions.add_child(btn_join)

	main_view.add_child(HSeparator.new())

	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 10)
	main_view.add_child(footer_row)

	var btn_settings := Button.new()
	btn_settings.text = "SETTINGS (VIDEO / AUDIO / AIM)"
	btn_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_settings.add_theme_stylebox_override("normal", _make_button_style(Color(0.16, 0.22, 0.32)))
	btn_settings.add_theme_stylebox_override("hover", _make_button_style(Color(0.22, 0.30, 0.42)))
	btn_settings.pressed.connect(func():
		main_view.visible = false
		settings_view.visible = true
	)
	footer_row.add_child(btn_settings)

	var btn_quit := Button.new()
	btn_quit.text = "QUIT"
	btn_quit.custom_minimum_size = Vector2(100, 0)
	btn_quit.pressed.connect(func(): get_tree().quit())
	footer_row.add_child(btn_quit)

	status_label = Label.new()
	status_label.text = "Controls: WASD Move | Shift Sprint | Ctrl/C Slide | Space Jump | LMB Shoot | RMB ADS | R Reload | F1 FPS | Esc Menu"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	status_label.add_theme_font_size_override("font_size", 11)
	status_label.add_theme_color_override("font_color", Color(0.62, 0.72, 0.84))
	main_view.add_child(status_label)

func _build_settings_view(parent: VBoxContainer) -> void:
	settings_view = VBoxContainer.new()
	settings_view.add_theme_constant_override("separation", 12)
	settings_view.visible = false
	parent.add_child(settings_view)

	var title := Label.new()
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.22, 0.78, 1.0))
	settings_view.add_child(title)

	# Mouse Sensitivity
	var sens_row := HBoxContainer.new()
	settings_view.add_child(sens_row)
	var s_lbl := Label.new()
	s_lbl.text = "Mouse Sensitivity"
	s_lbl.custom_minimum_size = Vector2(170, 0)
	sens_row.add_child(s_lbl)
	var sens_slider := HSlider.new()
	sens_slider.min_value = 0.0005
	sens_slider.max_value = 0.0060
	sens_slider.step = 0.0001
	sens_slider.value = mouse_sensitivity
	sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_row.add_child(sens_slider)
	var sens_val := Label.new()
	sens_val.text = "%.1f" % (mouse_sensitivity * 1000.0)
	sens_val.custom_minimum_size = Vector2(48, 0)
	sens_row.add_child(sens_val)
	sens_slider.value_changed.connect(func(v: float):
		mouse_sensitivity = v
		sens_val.text = "%.1f" % (v * 1000.0)
		_save_player_settings()
		_apply_runtime_settings()
	)

	# Field of View
	var fov_row := HBoxContainer.new()
	settings_view.add_child(fov_row)
	var f_lbl := Label.new()
	f_lbl.text = "Field of View (FOV)"
	f_lbl.custom_minimum_size = Vector2(170, 0)
	fov_row.add_child(f_lbl)
	var fov_slider := HSlider.new()
	fov_slider.min_value = 70.0
	fov_slider.max_value = 115.0
	fov_slider.step = 1.0
	fov_slider.value = player_fov
	fov_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fov_row.add_child(fov_slider)
	var fov_val := Label.new()
	fov_val.text = "%d" % int(player_fov)
	fov_val.custom_minimum_size = Vector2(48, 0)
	fov_row.add_child(fov_val)
	fov_slider.value_changed.connect(func(v: float):
		player_fov = v
		fov_val.text = "%d" % int(v)
		_save_player_settings()
		_apply_runtime_settings()
	)

	# Master Volume
	var vol_row := HBoxContainer.new()
	settings_view.add_child(vol_row)
	var v_lbl := Label.new()
	v_lbl.text = "Master Volume"
	v_lbl.custom_minimum_size = Vector2(170, 0)
	vol_row.add_child(v_lbl)
	var vol_slider := HSlider.new()
	vol_slider.min_value = 0.0
	vol_slider.max_value = 1.0
	vol_slider.step = 0.05
	vol_slider.value = master_volume
	vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol_row.add_child(vol_slider)
	var vol_val := Label.new()
	vol_val.text = "%d%%" % int(master_volume * 100.0)
	vol_val.custom_minimum_size = Vector2(48, 0)
	vol_row.add_child(vol_val)
	vol_slider.value_changed.connect(func(v: float):
		master_volume = v
		vol_val.text = "%d%%" % int(v * 100.0)
		_save_player_settings()
		_apply_runtime_settings()
	)

	# FPS Cap dropdown
	var cap_row := HBoxContainer.new()
	settings_view.add_child(cap_row)
	var cap_lbl := Label.new()
	cap_lbl.text = "Max FPS Cap"
	cap_lbl.custom_minimum_size = Vector2(170, 0)
	cap_row.add_child(cap_lbl)
	var cap_opt := OptionButton.new()
	cap_opt.add_item("Uncapped (Max)", 0)
	cap_opt.add_item("240 FPS", 1)
	cap_opt.add_item("144 FPS", 2)
	cap_opt.add_item("120 FPS", 3)
	cap_opt.add_item("60 FPS", 4)
	cap_opt.selected = fps_cap_index
	cap_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cap_opt.item_selected.connect(func(idx: int):
		fps_cap_index = idx
		_save_player_settings()
		_apply_runtime_settings()
	)
	cap_row.add_child(cap_opt)

	# Performance & Display Toggles
	var toggles_grid := GridContainer.new()
	toggles_grid.columns = 2
	toggles_grid.add_theme_constant_override("h_separation", 24)
	toggles_grid.add_theme_constant_override("v_separation", 8)
	settings_view.add_child(toggles_grid)

	var vsync_chk := CheckBox.new()
	vsync_chk.text = "VSync (OFF = Lower Latency)"
	vsync_chk.button_pressed = vsync_enabled
	vsync_chk.toggled.connect(func(on: bool):
		vsync_enabled = on
		_save_player_settings()
		_apply_runtime_settings()
	)
	toggles_grid.add_child(vsync_chk)

	var fs_chk := CheckBox.new()
	fs_chk.text = "Fullscreen"
	fs_chk.button_pressed = fullscreen_enabled
	fs_chk.toggled.connect(func(on: bool):
		fullscreen_enabled = on
		_save_player_settings()
		_apply_runtime_settings()
	)
	toggles_grid.add_child(fs_chk)

	var shad_chk := CheckBox.new()
	shad_chk.text = "Dynamic Shadows"
	shad_chk.button_pressed = shadows_enabled
	shad_chk.toggled.connect(func(on: bool):
		shadows_enabled = on
		_save_player_settings()
		_apply_runtime_settings()
	)
	toggles_grid.add_child(shad_chk)

	fps_check = CheckBox.new()
	fps_check.text = "Show FPS Counter (F1)"
	fps_check.button_pressed = show_fps
	fps_check.toggled.connect(func(on: bool):
		show_fps = on
		_save_player_settings()
		_apply_runtime_settings()
	)
	toggles_grid.add_child(fps_check)

	settings_view.add_child(HSeparator.new())

	var btn_back := Button.new()
	btn_back.text = "BACK TO MENU"
	btn_back.add_theme_stylebox_override("normal", _make_button_style(Color(0.14, 0.56, 0.86)))
	btn_back.add_theme_stylebox_override("hover", _make_button_style(Color(0.20, 0.68, 0.96)))
	btn_back.pressed.connect(func():
		settings_view.visible = false
		main_view.visible = true
	)
	settings_view.add_child(btn_back)

func _start_bot_practice() -> void:
	match_manager.start_solo_bot_match(arena, bot_difficulty, mouse_sensitivity, player_fov)
	var local_p = match_manager.get_local_player()
	if local_p:
		local_p.stats_changed.connect(hud.update_player_stats)
		local_p.hit_confirmed.connect(hud.flash_hitmarker)
		local_p.took_damage.connect(hud.flash_damage_taken)
	match_active = true
	menu_layer.visible = false
	hud.visible = true
	_apply_runtime_settings()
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
	main_view.visible = true
	settings_view.visible = false
	if resume_btn:
		resume_btn.visible = false
	if status_label:
		var verdict := "MATCH VICTORY" if winner_slot == 0 else "MATCH DEFEAT"
		status_label.text = "%s (%d - %d). Click Play Solo to rematch!" % [verdict, score_p0, score_p1]
