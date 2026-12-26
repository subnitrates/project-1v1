extends Node3D

# Root scene controller for Project 1v1.
# - Live orbiting 3D camera over the arena behind the main menu
# - Cohesive dark-slate & cyan tactical UI with custom geometric font
# - Clean Online lobby (backend server settings tucked into Direct Connect)
# - Standard PC FPS Settings + dedicated Controls tab
# - Discord Rich Presence hooks

const MirroredArenaScript := preload("res://scripts/arena/mirrored_arena.gd")
const MatchManagerScript := preload("res://scripts/game/match_manager.gd")
const GameHUDScript := preload("res://scripts/ui/hud.gd")
const SETTINGS_PATH: String = "user://player_settings.cfg"

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440)
]
const RENDER_SCALES: Array[float] = [0.75, 1.0, 1.25]
const FPS_CAPS: Array[int] = [0, 240, 144, 120, 60]

# Cohesive UI palette
const COL_PANEL := Color(0.07, 0.09, 0.13, 0.88)
const COL_BORDER := Color(0.20, 0.25, 0.34, 0.85)
const COL_BTN := Color(0.12, 0.16, 0.23, 0.92)
const COL_BTN_HOVER := Color(0.18, 0.24, 0.34, 0.98)
const COL_ACCENT := Color(0.18, 0.68, 0.92, 0.95)
const COL_ACCENT_HOVER := Color(0.26, 0.76, 0.98, 1.0)
const COL_TEXT_MUTED := Color(0.62, 0.69, 0.78)

var arena: Node3D
var match_manager: Node
var hud: CanvasLayer
var menu_camera: Camera3D
var menu_cam_angle: float = 0.45

var menu_layer: CanvasLayer
var main_view: VBoxContainer
var online_view: VBoxContainer
var direct_view: VBoxContainer
var settings_view: VBoxContainer
var controls_view: VBoxContainer
var resume_btn: Button
var status_label: Label
var server_host_input: LineEdit
var server_port_input: LineEdit
var room_code_input: LineEdit
var discord_id_input: LineEdit
var fps_check: CheckBox

var match_active: bool = false

# Saved user settings
var sensitivity_ui: float = 3.5
var player_fov: float = 85.0
var master_volume: float = 0.80
var display_mode: int = 0
var resolution_index: int = 0
var render_scale_index: int = 1
var aa_mode: int = 0
var shadows_enabled: bool = true
var vsync_enabled: bool = false
var fps_cap_index: int = 0
var show_fps: bool = false

func _ready() -> void:
	_load_settings()

	arena = MirroredArenaScript.new()
	add_child(arena)

	# Live 3D arena flyover camera for the Main Menu background
	menu_camera = Camera3D.new()
	menu_camera.fov = 62.0
	menu_camera.current = not NetworkManager.is_dedicated_server
	add_child(menu_camera)
	_update_menu_camera(0.0)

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

	_apply_settings()

	if not NetworkManager.is_dedicated_server:
		_build_menu_ui()
		DiscordRPC.set_in_menu()

func _process(delta: float) -> void:
	if menu_camera and menu_camera.current:
		_update_menu_camera(delta)

func _update_menu_camera(delta: float) -> void:
	menu_cam_angle += delta * 0.14
	var radius := 19.5
	var cam_pos := Vector3(cos(menu_cam_angle) * radius, 8.8 + sin(menu_cam_angle * 0.7) * 1.2, sin(menu_cam_angle) * radius)
	menu_camera.global_position = cam_pos
	menu_camera.look_at(Vector3(0.0, 2.0, 0.0), Vector3.UP)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		sensitivity_ui = float(cfg.get_value("controls", "sensitivity_ui", 3.5))
		player_fov = float(cfg.get_value("video", "fov", 85.0))
		master_volume = float(cfg.get_value("audio", "volume", 0.80))
		display_mode = clampi(int(cfg.get_value("video", "display_mode", 0)), 0, 2)
		resolution_index = clampi(int(cfg.get_value("video", "resolution_index", 0)), 0, RESOLUTIONS.size() - 1)
		render_scale_index = clampi(int(cfg.get_value("video", "render_scale_index", 1)), 0, RENDER_SCALES.size() - 1)
		aa_mode = clampi(int(cfg.get_value("video", "aa_mode", 0)), 0, 2)
		shadows_enabled = bool(cfg.get_value("video", "shadows", true))
		vsync_enabled = bool(cfg.get_value("video", "vsync", false))
		fps_cap_index = clampi(int(cfg.get_value("video", "fps_cap_index", 0)), 0, FPS_CAPS.size() - 1)
		show_fps = bool(cfg.get_value("hud", "show_fps", false))

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "sensitivity_ui", sensitivity_ui)
	cfg.set_value("video", "fov", player_fov)
	cfg.set_value("audio", "volume", master_volume)
	cfg.set_value("video", "display_mode", display_mode)
	cfg.set_value("video", "resolution_index", resolution_index)
	cfg.set_value("video", "render_scale_index", render_scale_index)
	cfg.set_value("video", "aa_mode", aa_mode)
	cfg.set_value("video", "shadows", shadows_enabled)
	cfg.set_value("video", "vsync", vsync_enabled)
	cfg.set_value("video", "fps_cap_index", fps_cap_index)
	cfg.set_value("hud", "show_fps", show_fps)
	cfg.save(SETTINGS_PATH)

func _sens_to_radians() -> float:
	return sensitivity_ui * 0.0006

func _apply_settings() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
		)
		match display_mode:
			0:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_size(RESOLUTIONS[resolution_index])
			1:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			2:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)

	var vp := get_viewport()
	if vp:
		vp.scaling_3d_scale = RENDER_SCALES[render_scale_index]
		match aa_mode:
			0: vp.msaa_3d = Viewport.MSAA_DISABLED
			1: vp.msaa_3d = Viewport.MSAA_2X
			2: vp.msaa_3d = Viewport.MSAA_4X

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
		local_p.mouse_sensitivity = _sens_to_radians()
		local_p.base_fov = player_fov

func _unhandled_input(event: InputEvent) -> void:
	if NetworkManager.is_dedicated_server:
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		show_fps = not show_fps
		_save_settings()
		_apply_settings()
		return

	if event.is_action_pressed("pause_menu") and match_active:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			menu_layer.visible = true
			_show_view(main_view)
			if resume_btn:
				resume_btn.visible = true
		else:
			_resume_match()

func _show_view(target: VBoxContainer) -> void:
	main_view.visible = (target == main_view)
	online_view.visible = (target == online_view)
	direct_view.visible = (target == direct_view)
	settings_view.visible = (target == settings_view)
	controls_view.visible = (target == controls_view)

func _resume_match() -> void:
	_apply_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_layer.visible = false

func _build_ui_theme() -> Theme:
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Inter", "Arial"])
	t.default_font = font
	t.default_font_size = 15
	return t

func _make_btn(text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 42)
	var base_c := COL_ACCENT if primary else COL_BTN
	var hover_c := COL_ACCENT_HOVER if primary else COL_BTN_HOVER
	var fg_c := Color(0.05, 0.08, 0.12) if primary else Color(0.93, 0.96, 0.99)

	var s_norm := StyleBoxFlat.new()
	s_norm.bg_color = base_c
	s_norm.set_corner_radius_all(6)
	s_norm.content_margin_left = 18
	s_norm.content_margin_right = 18

	var s_hov := s_norm.duplicate()
	s_hov.bg_color = hover_c

	b.add_theme_stylebox_override("normal", s_norm)
	b.add_theme_stylebox_override("hover", s_hov)
	b.add_theme_stylebox_override("pressed", s_hov)
	b.add_theme_color_override("font_color", fg_c)
	b.add_theme_color_override("font_hover_color", fg_c)
	return b

func _build_menu_ui() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 10
	add_child(menu_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = _build_ui_theme()
	menu_layer.add_child(root)

	# Subtle left-edge vignette so the live 3D arena remains clearly visible
	var scrim := ColorRect.new()
	scrim.color = Color(0.04, 0.06, 0.10, 0.35)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(scrim)

	# Left-aligned floating panel
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	panel.offset_left = 56
	panel.offset_right = 516
	panel.offset_top = -270
	panel.offset_bottom = 270
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = COL_PANEL
	pstyle.border_color = COL_BORDER
	pstyle.set_border_width_all(1)
	pstyle.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", pstyle)
	root.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var container := VBoxContainer.new()
	margin.add_child(container)

	_build_main_view(container)
	_build_online_view(container)
	_build_direct_connect_view(container)
	_build_settings_view(container)
	_build_controls_view(container)
	_show_view(main_view)

func _build_main_view(parent: VBoxContainer) -> void:
	main_view = VBoxContainer.new()
	main_view.add_theme_constant_override("separation", 10)
	parent.add_child(main_view)

	var title := Label.new()
	title.text = "PROJECT 1v1"
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color.WHITE)
	main_view.add_child(title)

	var sub := Label.new()
	sub.text = "MIRRORED ARENA  |  FIRST TO 7"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", COL_ACCENT)
	main_view.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	main_view.add_child(spacer)

	resume_btn = _make_btn("RESUME MATCH", true)
	resume_btn.visible = false
	resume_btn.pressed.connect(_resume_match)
	main_view.add_child(resume_btn)

	var btn_bot := _make_btn("PLAY VS BOT", true)
	btn_bot.pressed.connect(_start_bot_practice)
	main_view.add_child(btn_bot)

	var btn_online := _make_btn("PLAY ONLINE")
	btn_online.pressed.connect(func(): _show_view(online_view))
	main_view.add_child(btn_online)

	var btn_settings := _make_btn("SETTINGS")
	btn_settings.pressed.connect(func(): _show_view(settings_view))
	main_view.add_child(btn_settings)

	var btn_quit := _make_btn("QUIT")
	btn_quit.pressed.connect(func(): get_tree().quit())
	main_view.add_child(btn_quit)

	status_label = Label.new()
	status_label.text = ""
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", COL_TEXT_MUTED)
	main_view.add_child(status_label)

func _build_online_view(parent: VBoxContainer) -> void:
	online_view = VBoxContainer.new()
	online_view.add_theme_constant_override("separation", 10)
	parent.add_child(online_view)

	var title := Label.new()
	title.text = "PLAY ONLINE"
	title.add_theme_font_size_override("font_size", 24)
	online_view.add_child(title)

	var btn_quick := _make_btn("QUICK MATCH", true)
	btn_quick.pressed.connect(_on_quick_match_pressed)
	online_view.add_child(btn_quick)

	var btn_create := _make_btn("CREATE PRIVATE MATCH")
	btn_create.pressed.connect(_on_create_room_pressed)
	online_view.add_child(btn_create)

	var room_row := HBoxContainer.new()
	room_row.add_theme_constant_override("separation", 8)
	online_view.add_child(room_row)

	room_code_input = LineEdit.new()
	room_code_input.placeholder_text = "Enter 4-letter code"
	room_code_input.max_length = 4
	room_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_row.add_child(room_code_input)

	var btn_join := _make_btn("JOIN")
	btn_join.custom_minimum_size = Vector2(96, 38)
	btn_join.pressed.connect(_on_join_room_pressed)
	room_row.add_child(btn_join)

	var btn_direct := _make_btn("DIRECT CONNECT")
	btn_direct.pressed.connect(func(): _show_view(direct_view))
	online_view.add_child(btn_direct)

	var btn_back := _make_btn("BACK")
	btn_back.pressed.connect(func(): _show_view(main_view))
	online_view.add_child(btn_back)

func _build_direct_connect_view(parent: VBoxContainer) -> void:
	direct_view = VBoxContainer.new()
	direct_view.add_theme_constant_override("separation", 10)
	parent.add_child(direct_view)

	var title := Label.new()
	title.text = "DIRECT CONNECT"
	title.add_theme_font_size_override("font_size", 22)
	direct_view.add_child(title)

	var lbl := Label.new()
	lbl.text = "Custom Server Address & Port"
	lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	direct_view.add_child(lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	direct_view.add_child(row)

	server_host_input = LineEdit.new()
	server_host_input.text = NetworkManager.server_host
	server_host_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(server_host_input)

	server_port_input = LineEdit.new()
	server_port_input.text = str(NetworkManager.server_port)
	server_port_input.custom_minimum_size = Vector2(76, 0)
	row.add_child(server_port_input)

	var btn_save := _make_btn("SAVE SERVER", true)
	btn_save.pressed.connect(func():
		_save_server_fields()
		_show_view(online_view)
	)
	direct_view.add_child(btn_save)

	var btn_back := _make_btn("BACK")
	btn_back.pressed.connect(func(): _show_view(online_view))
	direct_view.add_child(btn_back)

func _add_option_row(parent: VBoxContainer, label_text: String, items: Array[String], selected: int, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(165, 0)
	lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	row.add_child(lbl)
	var opt := OptionButton.new()
	for i in range(items.size()):
		opt.add_item(items[i], i)
	opt.selected = selected
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.item_selected.connect(on_change)
	row.add_child(opt)

func _build_settings_view(parent: VBoxContainer) -> void:
	settings_view = VBoxContainer.new()
	settings_view.add_theme_constant_override("separation", 8)
	parent.add_child(settings_view)

	var header := HBoxContainer.new()
	settings_view.add_child(header)
	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var btn_controls := _make_btn("CONTROLS")
	btn_controls.custom_minimum_size = Vector2(118, 32)
	btn_controls.pressed.connect(func(): _show_view(controls_view))
	header.add_child(btn_controls)

	_add_option_row(settings_view, "Display Mode", ["Windowed", "Borderless Fullscreen", "Fullscreen"], display_mode, func(i: int):
		display_mode = i
		_save_settings()
		_apply_settings()
	)
	_add_option_row(settings_view, "Resolution", ["1280 x 720", "1600 x 900", "1920 x 1080", "2560 x 1440"], resolution_index, func(i: int):
		resolution_index = i
		_save_settings()
		_apply_settings()
	)
	_add_option_row(settings_view, "3D Sharpness", ["75% (Performance)", "100% (Native)", "125% (Crisp)"], render_scale_index, func(i: int):
		render_scale_index = i
		_save_settings()
		_apply_settings()
	)
	_add_option_row(settings_view, "Anti-Aliasing", ["Off (Sharpest)", "2x MSAA", "4x MSAA"], aa_mode, func(i: int):
		aa_mode = i
		_save_settings()
		_apply_settings()
	)
	_add_option_row(settings_view, "FPS Limit", ["Unlimited", "240 FPS", "144 FPS", "120 FPS", "60 FPS"], fps_cap_index, func(i: int):
		fps_cap_index = i
		_save_settings()
		_apply_settings()
	)

	# Sensitivity
	var sens_row := HBoxContainer.new()
	settings_view.add_child(sens_row)
	var s_lbl := Label.new()
	s_lbl.text = "Sensitivity"
	s_lbl.custom_minimum_size = Vector2(165, 0)
	s_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	sens_row.add_child(s_lbl)
	var sens_slider := HSlider.new()
	sens_slider.min_value = 1.0
	sens_slider.max_value = 10.0
	sens_slider.step = 0.25
	sens_slider.value = sensitivity_ui
	sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_row.add_child(sens_slider)
	var sens_val := Label.new()
	sens_val.text = "%.1f" % sensitivity_ui
	sens_val.custom_minimum_size = Vector2(40, 0)
	sens_row.add_child(sens_val)
	sens_slider.value_changed.connect(func(v: float):
		sensitivity_ui = v
		sens_val.text = "%.1f" % v
		_save_settings()
		_apply_settings()
	)

	# FOV
	var fov_row := HBoxContainer.new()
	settings_view.add_child(fov_row)
	var f_lbl := Label.new()
	f_lbl.text = "Field of View"
	f_lbl.custom_minimum_size = Vector2(165, 0)
	f_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	fov_row.add_child(f_lbl)
	var fov_slider := HSlider.new()
	fov_slider.min_value = 75.0
	fov_slider.max_value = 110.0
	fov_slider.step = 1.0
	fov_slider.value = player_fov
	fov_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fov_row.add_child(fov_slider)
	var fov_val := Label.new()
	fov_val.text = "%d" % int(player_fov)
	fov_val.custom_minimum_size = Vector2(40, 0)
	fov_row.add_child(fov_val)
	fov_slider.value_changed.connect(func(v: float):
		player_fov = v
		fov_val.text = "%d" % int(v)
		_save_settings()
		_apply_settings()
	)

	# Volume
	var vol_row := HBoxContainer.new()
	settings_view.add_child(vol_row)
	var v_lbl := Label.new()
	v_lbl.text = "Volume"
	v_lbl.custom_minimum_size = Vector2(165, 0)
	v_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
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
	vol_val.custom_minimum_size = Vector2(40, 0)
	vol_row.add_child(vol_val)
	vol_slider.value_changed.connect(func(v: float):
		master_volume = v
		vol_val.text = "%d%%" % int(v * 100.0)
		_save_settings()
		_apply_settings()
	)

	# Discord App ID (optional)
	var disc_row := HBoxContainer.new()
	settings_view.add_child(disc_row)
	var d_lbl := Label.new()
	d_lbl.text = "Discord App ID"
	d_lbl.custom_minimum_size = Vector2(165, 0)
	d_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	disc_row.add_child(d_lbl)
	discord_id_input = LineEdit.new()
	discord_id_input.text = DiscordRPC.app_id
	discord_id_input.placeholder_text = "Optional"
	discord_id_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	discord_id_input.text_submitted.connect(func(val: String): DiscordRPC.save_app_id(val))
	discord_id_input.focus_exited.connect(func(): DiscordRPC.save_app_id(discord_id_input.text))
	disc_row.add_child(discord_id_input)

	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 16)
	settings_view.add_child(toggles)

	var vsync_chk := CheckBox.new()
	vsync_chk.text = "VSync"
	vsync_chk.button_pressed = vsync_enabled
	vsync_chk.toggled.connect(func(on: bool):
		vsync_enabled = on
		_save_settings()
		_apply_settings()
	)
	toggles.add_child(vsync_chk)

	var shad_chk := CheckBox.new()
	shad_chk.text = "Shadows"
	shad_chk.button_pressed = shadows_enabled
	shad_chk.toggled.connect(func(on: bool):
		shadows_enabled = on
		_save_settings()
		_apply_settings()
	)
	toggles.add_child(shad_chk)

	fps_check = CheckBox.new()
	fps_check.text = "Show FPS (F1)"
	fps_check.button_pressed = show_fps
	fps_check.toggled.connect(func(on: bool):
		show_fps = on
		_save_settings()
		_apply_settings()
	)
	toggles.add_child(fps_check)

	var btn_back := _make_btn("BACK", true)
	btn_back.pressed.connect(func(): _show_view(main_view))
	settings_view.add_child(btn_back)

func _build_controls_view(parent: VBoxContainer) -> void:
	controls_view = VBoxContainer.new()
	controls_view.add_theme_constant_override("separation", 8)
	parent.add_child(controls_view)

	var title := Label.new()
	title.text = "CONTROLS"
	title.add_theme_font_size_override("font_size", 22)
	controls_view.add_child(title)

	var binds: Array = [
		["Move", "W / A / S / D"],
		["Sprint", "Left Shift"],
		["Slide", "Left Ctrl or C (while sprinting)"],
		["Jump", "Space"],
		["Fire", "Left Mouse"],
		["Aim Down Sights", "Right Mouse"],
		["Reload", "R"],
		["Toggle FPS Counter", "F1"],
		["Pause / Menu", "Escape"]
	]
	for pair in binds:
		var row := HBoxContainer.new()
		controls_view.add_child(row)
		var act := Label.new()
		act.text = pair[0]
		act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act.add_theme_color_override("font_color", COL_TEXT_MUTED)
		row.add_child(act)
		var key := Label.new()
		key.text = pair[1]
		key.add_theme_color_override("font_color", Color.WHITE)
		row.add_child(key)

	var btn_back := _make_btn("BACK TO SETTINGS", true)
	btn_back.pressed.connect(func(): _show_view(settings_view))
	controls_view.add_child(btn_back)

func _start_bot_practice() -> void:
	if menu_camera:
		menu_camera.current = false
	match_manager.start_solo_bot_match(arena, 1, _sens_to_radians(), player_fov)
	var local_p = match_manager.get_local_player()
	if local_p:
		local_p.stats_changed.connect(hud.update_player_stats)
		local_p.hit_confirmed.connect(hud.flash_hitmarker)
		local_p.took_damage.connect(hud.flash_damage_taken)
	match_active = true
	menu_layer.visible = false
	hud.visible = true
	_apply_settings()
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
		status_label.text = "Enter a 4-letter room code."
		return
	_save_server_fields()
	NetworkManager.connect_to_server(NetworkManager.server_host, NetworkManager.server_port, func():
		NetworkManager.request_join_room(code)
	)

func _on_room_code_created(code: String) -> void:
	room_code_input.text = code
	DiscordRPC.set_private_lobby(code)

func _on_network_status(msg: String) -> void:
	if status_label:
		status_label.text = msg

func _on_match_finished(winner_slot: int, score_p0: int, score_p1: int) -> void:
	if menu_camera:
		menu_camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer.visible = true
	_show_view(main_view)
	DiscordRPC.set_in_menu()
	if resume_btn:
		resume_btn.visible = false
	if status_label:
		var verdict := "Victory" if winner_slot == 0 else "Defeat"
		status_label.text = "%s (%d - %d)" % [verdict, score_p0, score_p1]
