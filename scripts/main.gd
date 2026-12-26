extends Node3D

# Root scene controller for Project 1v1.
# - Defaults to Borderless Fullscreen
# - Live orbiting 3D camera over the selected arena behind the menu
# - Quick Match, Online Custom Rooms (2-12 players), Local Custom Games with Bots, Direct Connect
# - Full Custom Game Lobby with 6 built-in presets, Map selector, Team swap, and collapsible Custom Settings
# - Tabbed Settings overlay (Video | Audio | Controls with live Keybind Rebinding | General)

const MirroredArenaScript := preload("res://scripts/arena/mirrored_arena.gd")
const MatchManagerScript := preload("res://scripts/game/match_manager.gd")
const GameHUDScript := preload("res://scripts/ui/hud.gd")
const GameModeConfigScript := preload("res://scripts/game/game_mode_config.gd")
const SETTINGS_PATH: String = "user://player_settings.cfg"

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440)
]
const RENDER_SCALES: Array[float] = [0.75, 1.0, 1.25]
const FPS_CAPS: Array[int] = [0, 240, 144, 120, 60]

const REBINDABLE_ACTIONS: Array = [
	["move_forward", "Move Forward"],
	["move_back", "Move Back"],
	["move_left", "Move Left"],
	["move_right", "Move Right"],
	["sprint", "Sprint"],
	["crouch_slide", "Slide / Crouch"],
	["jump", "Jump"],
	["fire", "Fire"],
	["ads", "Aim Down Sights"],
	["reload", "Reload"]
]

# Cohesive UI palette
const COL_PANEL := Color(0.06, 0.08, 0.12, 0.90)
const COL_PANEL_SOLID := Color(0.07, 0.09, 0.14, 0.96)
const COL_ROW_BG := Color(0.10, 0.13, 0.19, 0.65)
const COL_BORDER := Color(0.20, 0.26, 0.36, 0.85)
const COL_BTN := Color(0.12, 0.16, 0.23, 0.94)
const COL_BTN_HOVER := Color(0.18, 0.24, 0.34, 1.0)
const COL_ACCENT := Color(0.18, 0.68, 0.92, 0.96)
const COL_ACCENT_HOVER := Color(0.28, 0.78, 0.99, 1.0)
const COL_TEXT_MUTED := Color(0.62, 0.69, 0.78)
const COL_TEAM_A := Color(0.20, 0.66, 0.92)
const COL_TEAM_B := Color(0.92, 0.54, 0.14)

var arena: Node3D
var match_manager: Node
var hud: CanvasLayer
var menu_camera: Camera3D
var menu_cam_angle: float = 0.45

var menu_layer: CanvasLayer
var left_panel: PanelContainer
var settings_panel: PanelContainer
var custom_lobby_panel: PanelContainer

var main_view: VBoxContainer
var pause_view: VBoxContainer
var queue_view: VBoxContainer
var direct_view: VBoxContainer

var tab_buttons: Array[Button] = []
var tab_pages: Array[VBoxContainer] = []
var active_tab_index: int = 0

var status_label: Label
var queue_title_label: Label
var queue_timer_label: Label
var queue_hint_label: Label
var join_room_btn: Button
var server_url_input: LineEdit
var room_code_input: LineEdit
var queue_elapsed: float = 0.0
var is_searching_quick_match: bool = false

# Custom Lobby UI references
var lobby_config = null
var is_lobby_online: bool = false
var current_room_code: String = ""
var lobby_header_title: Label
var lobby_code_badge: Label
var lobby_copy_btn: Button
var lobby_host_online_btn: Button
var lobby_player_count_lbl: Label
var lobby_members_box: VBoxContainer
var lobby_swap_team_btn: Button
var lobby_start_btn: Button
var lobby_preset_buttons: Dictionary = {} # preset_id -> Button
var lobby_map_opt: OptionButton
var lobby_bots_slider: HSlider
var lobby_bots_val: Label
var lobby_bots_row: Control
var lobby_maxp_slider: HSlider
var lobby_maxp_val: Label
var lobby_maxp_row: Control
var lobby_custom_drawer: VBoxContainer
var lobby_custom_toggle_btn: Button
var lobby_syncing_ui: bool = false

# Custom Settings drawer widgets
var cs_team_mode: OptionButton
var cs_flow_type: OptionButton
var cs_score_slider: HSlider
var cs_score_val: Label
var cs_time_slider: HSlider
var cs_time_val: Label
var cs_shield_slider: HSlider
var cs_shield_val: Label
var cs_health_slider: HSlider
var cs_health_val: Label
var cs_grav_slider: HSlider
var cs_grav_val: Label
var cs_speed_slider: HSlider
var cs_speed_val: Label
var cs_wep_mode: OptionButton
var cs_locked_wep: OptionButton
var cs_ff_chk: CheckBox
var cs_inf_ammo_chk: CheckBox
var cs_preset_status_lbl: Label

# Settings controls references
var opt_display_mode: OptionButton
var opt_resolution: OptionButton
var opt_sharpness: OptionButton
var opt_aa: OptionButton
var opt_fps_cap: OptionButton
var chk_vsync: CheckBox
var chk_shadows: CheckBox
var chk_fps: CheckBox
var slider_fov: HSlider
var lbl_fov_val: Label
var slider_vol: HSlider
var lbl_vol_val: Label
var slider_sens: HSlider
var lbl_sens_val: Label
var player_name_input: LineEdit

# Keybind rebinding state
var keybind_buttons: Dictionary = {}
var default_keybinds: Dictionary = {}
var waiting_rebind_action: String = ""

var match_active: bool = false

# Saved user settings (defaults to Borderless Fullscreen)
var player_display_name: String = "Player"
var sensitivity_ui: float = 3.5
var player_fov: float = 85.0
var master_volume: float = 0.80
var display_mode: int = 1
var resolution_index: int = 2
var render_scale_index: int = 1
var aa_mode: int = 0
var shadows_enabled: bool = true
var vsync_enabled: bool = false
var fps_cap_index: int = 0
var show_fps: bool = false

func _ready() -> void:
	lobby_config = GameModeConfigScript.duel_1v1()
	_capture_default_keybinds()
	_load_settings()

	arena = MirroredArenaScript.new()
	add_child(arena)

	menu_camera = Camera3D.new()
	menu_camera.fov = 60.0
	menu_camera.current = not NetworkManager.is_dedicated_server
	add_child(menu_camera)
	_update_menu_camera(0.0)

	match_manager = MatchManagerScript.new()
	add_child(match_manager)

	hud = GameHUDScript.new()
	add_child(hud)

	match_manager.match_state_changed.connect(hud.update_match_state)
	match_manager.scoreboard_updated.connect(hud.update_scoreboard)
	match_manager.overtime_progress_changed.connect(hud.update_overtime_progress)
	match_manager.event_logged.connect(hud.push_event_log)
	match_manager.match_finished.connect(_on_match_finished)

	NetworkManager.status_changed.connect(_on_network_status)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.room_updated.connect(_on_room_updated)
	NetworkManager.room_match_started.connect(_on_room_match_started)
	NetworkManager.room_peer_left.connect(_on_room_peer_left)

	_apply_settings()

	if not NetworkManager.is_dedicated_server:
		_build_menu_ui()
		DiscordRPC.set_in_menu()

func _capture_default_keybinds() -> void:
	for entry in REBINDABLE_ACTIONS:
		var act: String = entry[0]
		if InputMap.has_action(act):
			default_keybinds[act] = InputMap.action_get_events(act).duplicate(true)

func _process(delta: float) -> void:
	if menu_camera and menu_camera.current:
		_update_menu_camera(delta)
	if is_searching_quick_match and queue_view and queue_view.visible:
		queue_elapsed += delta
		var secs := int(queue_elapsed)
		queue_timer_label.text = "%d:%02d" % [secs / 60, secs % 60]

func _update_menu_camera(delta: float) -> void:
	menu_cam_angle += delta * 0.12
	var radius := 33.0 if (arena and arena.current_map_id == "yard") else 24.5
	var height := 14.5 if (arena and arena.current_map_id == "yard") else 11.5
	var cam_pos := Vector3(cos(menu_cam_angle) * radius, height + sin(menu_cam_angle * 0.7) * 1.4, sin(menu_cam_angle) * radius)
	menu_camera.global_position = cam_pos
	menu_camera.look_at(Vector3(0.0, 2.2, 0.0), Vector3.UP)

# --- Settings Persistence ---

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		player_display_name = str(cfg.get_value("general", "player_name", "Player")).strip_edges()
		if player_display_name.is_empty():
			player_display_name = "Player"
		sensitivity_ui = float(cfg.get_value("controls", "sensitivity_ui", 3.5))
		player_fov = float(cfg.get_value("video", "fov", 85.0))
		master_volume = float(cfg.get_value("audio", "volume", 0.80))
		display_mode = clampi(int(cfg.get_value("video", "display_mode", 1)), 0, 2)
		resolution_index = clampi(int(cfg.get_value("video", "resolution_index", 2)), 0, RESOLUTIONS.size() - 1)
		render_scale_index = clampi(int(cfg.get_value("video", "render_scale_index", 1)), 0, RENDER_SCALES.size() - 1)
		aa_mode = clampi(int(cfg.get_value("video", "aa_mode", 0)), 0, 2)
		shadows_enabled = bool(cfg.get_value("video", "shadows", true))
		vsync_enabled = bool(cfg.get_value("video", "vsync", false))
		fps_cap_index = clampi(int(cfg.get_value("video", "fps_cap_index", 0)), 0, FPS_CAPS.size() - 1)
		show_fps = bool(cfg.get_value("hud", "show_fps", false))

		for entry in REBINDABLE_ACTIONS:
			var act: String = entry[0]
			if cfg.has_section_key("keybinds", act):
				var bind_data: Dictionary = cfg.get_value("keybinds", act, {})
				var ev := _deserialize_input_event(bind_data)
				if ev != null and InputMap.has_action(act):
					InputMap.action_erase_events(act)
					InputMap.action_add_event(act, ev)

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("general", "player_name", player_display_name)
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

	for entry in REBINDABLE_ACTIONS:
		var act: String = entry[0]
		if InputMap.has_action(act):
			var evs := InputMap.action_get_events(act)
			if not evs.is_empty():
				cfg.set_value("keybinds", act, _serialize_input_event(evs[0]))

	cfg.save(SETTINGS_PATH)

func _serialize_input_event(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var code: Key = ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
		return {"type": "key", "code": int(code)}
	elif ev is InputEventMouseButton:
		return {"type": "mouse", "button": int(ev.button_index)}
	return {}

func _deserialize_input_event(data: Dictionary) -> InputEvent:
	var t := str(data.get("type", ""))
	if t == "key":
		var ev := InputEventKey.new()
		ev.physical_keycode = int(data.get("code", 0)) as Key
		return ev
	elif t == "mouse":
		var ev := InputEventMouseButton.new()
		ev.button_index = int(data.get("button", 1)) as MouseButton
		return ev
	return null

func _format_action_key(act: String) -> String:
	if not InputMap.has_action(act):
		return "Unbound"
	var evs := InputMap.action_get_events(act)
	if evs.is_empty():
		return "Unbound"
	var ev := evs[0]
	if ev is InputEventKey:
		var code: Key = ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
		return OS.get_keycode_string(code)
	elif ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_LEFT: return "Mouse Left"
			MOUSE_BUTTON_RIGHT: return "Mouse Right"
			MOUSE_BUTTON_MIDDLE: return "Mouse Middle"
			MOUSE_BUTTON_XBUTTON1: return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2: return "Mouse 5"
			_: return "Mouse %d" % ev.button_index
	return ev.as_text()

func _reset_default_settings() -> void:
	sensitivity_ui = 3.5
	player_fov = 85.0
	master_volume = 0.80
	display_mode = 1
	resolution_index = 2
	render_scale_index = 1
	aa_mode = 0
	shadows_enabled = true
	vsync_enabled = false
	fps_cap_index = 0
	show_fps = false
	waiting_rebind_action = ""

	for act in default_keybinds.keys():
		if InputMap.has_action(act):
			InputMap.action_erase_events(act)
			for ev in default_keybinds[act]:
				InputMap.action_add_event(act, ev.duplicate())

	_save_settings()
	_sync_settings_ui()
	_apply_settings()

func _sync_settings_ui() -> void:
	if opt_display_mode: opt_display_mode.selected = display_mode
	if opt_resolution: opt_resolution.selected = resolution_index
	if opt_sharpness: opt_sharpness.selected = render_scale_index
	if opt_aa: opt_aa.selected = aa_mode
	if opt_fps_cap: opt_fps_cap.selected = fps_cap_index
	if chk_vsync: chk_vsync.button_pressed = vsync_enabled
	if chk_shadows: chk_shadows.button_pressed = shadows_enabled
	if chk_fps: chk_fps.button_pressed = show_fps
	if slider_fov: slider_fov.value = player_fov
	if lbl_fov_val: lbl_fov_val.text = "%d" % int(player_fov)
	if slider_vol: slider_vol.value = master_volume
	if lbl_vol_val: lbl_vol_val.text = "%d%%" % int(master_volume * 100.0)
	if slider_sens: slider_sens.value = sensitivity_ui
	if lbl_sens_val: lbl_sens_val.text = "%.1f" % sensitivity_ui
	if player_name_input: player_name_input.text = player_display_name
	for act in keybind_buttons.keys():
		var btn: Button = keybind_buttons[act]
		btn.text = _format_action_key(act)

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
	if chk_fps:
		chk_fps.button_pressed = show_fps
	var local_p = match_manager.get_local_player() if match_manager else null
	if local_p:
		local_p.mouse_sensitivity = _sens_to_radians()
		local_p.base_fov = player_fov

# --- Input Handling ---

func _input(event: InputEvent) -> void:
	if waiting_rebind_action.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		var act := waiting_rebind_action
		waiting_rebind_action = ""
		if event.keycode != KEY_ESCAPE:
			var new_ev := InputEventKey.new()
			new_ev.physical_keycode = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			InputMap.action_erase_events(act)
			InputMap.action_add_event(act, new_ev)
			_save_settings()
		_sync_settings_ui()
	elif event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()
		var act := waiting_rebind_action
		waiting_rebind_action = ""
		var new_ev := InputEventMouseButton.new()
		new_ev.button_index = event.button_index
		InputMap.action_erase_events(act)
		InputMap.action_add_event(act, new_ev)
		_save_settings()
		_sync_settings_ui()

func _unhandled_input(event: InputEvent) -> void:
	if NetworkManager.is_dedicated_server or not waiting_rebind_action.is_empty():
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
			_show_left_view(pause_view)
		else:
			_resume_match()

# --- View Switching ---

func _show_left_view(target: VBoxContainer) -> void:
	waiting_rebind_action = ""
	settings_panel.visible = false
	custom_lobby_panel.visible = false
	left_panel.visible = true
	main_view.visible = (target == main_view)
	pause_view.visible = (target == pause_view)
	queue_view.visible = (target == queue_view)
	direct_view.visible = (target == direct_view)

func _show_custom_lobby() -> void:
	waiting_rebind_action = ""
	left_panel.visible = false
	settings_panel.visible = false
	custom_lobby_panel.visible = true
	_refresh_lobby_ui()

func _open_settings() -> void:
	left_panel.visible = false
	custom_lobby_panel.visible = false
	settings_panel.visible = true
	_select_settings_tab(active_tab_index)

func _close_settings() -> void:
	waiting_rebind_action = ""
	_sync_settings_ui()
	settings_panel.visible = false
	left_panel.visible = true

func _select_settings_tab(idx: int) -> void:
	active_tab_index = idx
	for i in range(tab_pages.size()):
		tab_pages[i].visible = (i == idx)
	for i in range(tab_buttons.size()):
		var b := tab_buttons[i]
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.12, 0.16, 0.24, 0.95) if i == idx else Color(0.0, 0.0, 0.0, 0.0)
		if i == idx:
			s.border_width_bottom = 3
			s.border_color = COL_ACCENT
		s.content_margin_left = 18
		s.content_margin_right = 18
		s.content_margin_top = 10
		s.content_margin_bottom = 10
		b.add_theme_stylebox_override("normal", s)
		b.add_theme_stylebox_override("hover", s)
		b.add_theme_color_override("font_color", Color.WHITE if i == idx else COL_TEXT_MUTED)

func _resume_match() -> void:
	_apply_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_layer.visible = false

# --- UI Builders ---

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
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(0, 40)
	_style_btn(b, primary)
	return b

func _style_btn(b: Button, primary: bool) -> void:
	var base_c := COL_ACCENT if primary else COL_BTN
	var hover_c := COL_ACCENT_HOVER if primary else COL_BTN_HOVER
	var fg_c := Color(0.05, 0.08, 0.12) if primary else Color(0.93, 0.96, 0.99)

	var s_norm := StyleBoxFlat.new()
	s_norm.bg_color = base_c
	s_norm.set_corner_radius_all(6)
	s_norm.content_margin_left = 14
	s_norm.content_margin_right = 14

	var s_hov := s_norm.duplicate()
	s_hov.bg_color = hover_c

	var s_dis := s_norm.duplicate()
	s_dis.bg_color = Color(0.10, 0.13, 0.18, 0.55)

	b.add_theme_stylebox_override("normal", s_norm)
	b.add_theme_stylebox_override("hover", s_hov)
	b.add_theme_stylebox_override("pressed", s_hov)
	b.add_theme_stylebox_override("disabled", s_dis)
	b.add_theme_color_override("font_color", fg_c)
	b.add_theme_color_override("font_hover_color", fg_c)
	b.add_theme_color_override("font_disabled_color", Color(0.42, 0.48, 0.56))

func _make_setting_row(parent: VBoxContainer, title_text: String, subtitle_text: String) -> HBoxContainer:
	var card := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = COL_ROW_BG
	s.set_corner_radius_all(6)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", s)
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 2)
	row.add_child(left)

	var t := Label.new()
	t.text = title_text
	t.add_theme_font_size_override("font_size", 14)
	t.add_theme_color_override("font_color", Color.WHITE)
	left.add_child(t)

	if not subtitle_text.is_empty():
		var sub := Label.new()
		sub.text = subtitle_text
		sub.add_theme_font_size_override("font_size", 11)
		sub.add_theme_color_override("font_color", COL_TEXT_MUTED)
		left.add_child(sub)

	return row

func _build_menu_ui() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 10
	add_child(menu_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = _build_ui_theme()
	menu_layer.add_child(root)

	var scrim := ColorRect.new()
	scrim.color = Color(0.03, 0.05, 0.09, 0.30)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(scrim)

	# Left-aligned auto-sizing menu card
	var left_anchor := CenterContainer.new()
	left_anchor.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_anchor.offset_left = 64
	left_anchor.offset_right = 478
	root.add_child(left_anchor)

	left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(414, 0)
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = COL_PANEL
	pstyle.border_color = COL_BORDER
	pstyle.set_border_width_all(1)
	pstyle.set_corner_radius_all(10)
	left_panel.add_theme_stylebox_override("panel", pstyle)
	left_anchor.add_child(left_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	left_panel.add_child(margin)

	var left_container := VBoxContainer.new()
	margin.add_child(left_container)

	_build_main_view(left_container)
	_build_pause_view(left_container)
	_build_queue_view(left_container)
	_build_direct_connect_view(left_container)

	_build_custom_lobby_panel(root)
	_build_settings_overlay(root)
	_show_left_view(main_view)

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
	sub.text = "ARENA FPS  |  CUSTOM GAMES & 1v1"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", COL_ACCENT)
	main_view.add_child(sub)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 10)
	main_view.add_child(sp)

	var btn_quick := _make_btn("QUICK MATCH (1v1 DUEL)", true)
	btn_quick.pressed.connect(_on_quick_match_pressed)
	main_view.add_child(btn_quick)

	var btn_create := _make_btn("CUSTOM GAME (ONLINE / INVITE)")
	btn_create.pressed.connect(_on_create_room_pressed)
	main_view.add_child(btn_create)

	var room_row := HBoxContainer.new()
	room_row.add_theme_constant_override("separation", 8)
	main_view.add_child(room_row)

	room_code_input = LineEdit.new()
	room_code_input.placeholder_text = "Join room code (e.g. A7KM)"
	room_code_input.max_length = 4
	room_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_row.add_child(room_code_input)

	join_room_btn = _make_btn("JOIN ROOM")
	join_room_btn.custom_minimum_size = Vector2(116, 40)
	join_room_btn.disabled = true
	join_room_btn.pressed.connect(_on_join_room_pressed)
	room_row.add_child(join_room_btn)

	room_code_input.text_changed.connect(func(raw: String):
		var cleaned := raw.replace(" ", "").to_upper()
		if cleaned != raw:
			var pos := room_code_input.caret_column
			room_code_input.text = cleaned
			room_code_input.caret_column = mini(pos, cleaned.length())
		join_room_btn.disabled = cleaned.length() < 4
	)

	var btn_local_custom := _make_btn("CUSTOM GAME (LOCAL + BOTS)")
	btn_local_custom.pressed.connect(_on_local_custom_pressed)
	main_view.add_child(btn_local_custom)

	var btn_bot := _make_btn("PRACTICE VS BOT")
	btn_bot.pressed.connect(_start_bot_practice)
	main_view.add_child(btn_bot)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8)
	main_view.add_child(bottom_row)

	var btn_settings := _make_btn("SETTINGS")
	btn_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_settings.pressed.connect(_open_settings)
	bottom_row.add_child(btn_settings)

	var btn_direct := _make_btn("SERVER")
	btn_direct.custom_minimum_size = Vector2(100, 40)
	btn_direct.pressed.connect(func(): _show_left_view(direct_view))
	bottom_row.add_child(btn_direct)

	var btn_quit := _make_btn("QUIT")
	btn_quit.custom_minimum_size = Vector2(82, 40)
	btn_quit.pressed.connect(func(): get_tree().quit())
	bottom_row.add_child(btn_quit)

	status_label = Label.new()
	status_label.text = ""
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color(0.98, 0.55, 0.35))
	main_view.add_child(status_label)

func _build_pause_view(parent: VBoxContainer) -> void:
	pause_view = VBoxContainer.new()
	pause_view.add_theme_constant_override("separation", 10)
	parent.add_child(pause_view)

	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color.WHITE)
	pause_view.add_child(title)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 12)
	pause_view.add_child(sp)

	var btn_res := _make_btn("RESUME", true)
	btn_res.pressed.connect(_resume_match)
	pause_view.add_child(btn_res)

	var btn_set := _make_btn("SETTINGS")
	btn_set.pressed.connect(_open_settings)
	pause_view.add_child(btn_set)

	var btn_leave := _make_btn("LEAVE MATCH")
	btn_leave.pressed.connect(_leave_match_to_menu)
	pause_view.add_child(btn_leave)

	var btn_quit := _make_btn("QUIT TO DESKTOP")
	btn_quit.pressed.connect(func(): get_tree().quit())
	pause_view.add_child(btn_quit)

func _build_queue_view(parent: VBoxContainer) -> void:
	queue_view = VBoxContainer.new()
	queue_view.add_theme_constant_override("separation", 14)
	parent.add_child(queue_view)

	queue_title_label = Label.new()
	queue_title_label.text = "QUICK MATCH"
	queue_title_label.add_theme_font_size_override("font_size", 22)
	queue_view.add_child(queue_title_label)

	queue_timer_label = Label.new()
	queue_timer_label.text = "0:00"
	queue_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	queue_timer_label.add_theme_font_size_override("font_size", 38)
	queue_timer_label.add_theme_color_override("font_color", COL_ACCENT)
	queue_view.add_child(queue_timer_label)

	queue_hint_label = Label.new()
	queue_hint_label.text = "Searching for an opponent..."
	queue_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	queue_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	queue_hint_label.add_theme_font_size_override("font_size", 13)
	queue_hint_label.add_theme_color_override("font_color", COL_TEXT_MUTED)
	queue_view.add_child(queue_hint_label)

	var btn_cancel := _make_btn("CANCEL")
	btn_cancel.pressed.connect(func():
		is_searching_quick_match = false
		NetworkManager.disconnect_network()
		current_room_code = ""
		status_label.text = ""
		DiscordRPC.set_in_menu()
		_show_left_view(main_view)
	)
	queue_view.add_child(btn_cancel)

func _build_direct_connect_view(parent: VBoxContainer) -> void:
	direct_view = VBoxContainer.new()
	direct_view.add_theme_constant_override("separation", 10)
	parent.add_child(direct_view)

	var title := Label.new()
	title.text = "SERVER ADDRESS"
	title.add_theme_font_size_override("font_size", 22)
	direct_view.add_child(title)

	var lbl := Label.new()
	lbl.text = "WebSocket Server URL (default: wss://1v1.hagenow.dev)"
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	direct_view.add_child(lbl)

	server_url_input = LineEdit.new()
	server_url_input.text = NetworkManager.server_url
	direct_view.add_child(server_url_input)

	var btn_save := _make_btn("SAVE SERVER", true)
	btn_save.pressed.connect(func():
		NetworkManager.save_server_config(server_url_input.text)
		_show_left_view(main_view)
	)
	direct_view.add_child(btn_save)

	var btn_back := _make_btn("BACK")
	btn_back.pressed.connect(func(): _show_left_view(main_view))
	direct_view.add_child(btn_back)

# --- Custom Game / Multi-Mode Lobby Overlay ---

func _build_custom_lobby_panel(root: Control) -> void:
	custom_lobby_panel = PanelContainer.new()
	custom_lobby_panel.set_anchors_preset(Control.PRESET_CENTER)
	custom_lobby_panel.offset_left = -450
	custom_lobby_panel.offset_right = 450
	custom_lobby_panel.offset_top = -300
	custom_lobby_panel.offset_bottom = 300
	custom_lobby_panel.visible = false

	var s := StyleBoxFlat.new()
	s.bg_color = COL_PANEL_SOLID
	s.border_color = COL_BORDER
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	custom_lobby_panel.add_theme_stylebox_override("panel", s)
	root.add_child(custom_lobby_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	custom_lobby_panel.add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	margin.add_child(outer)

	# Header bar
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	outer.add_child(hdr)

	lobby_header_title = Label.new()
	lobby_header_title.text = "CUSTOM GAME LOBBY"
	lobby_header_title.add_theme_font_size_override("font_size", 24)
	lobby_header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lobby_header_title)

	lobby_player_count_lbl = Label.new()
	lobby_player_count_lbl.text = "1 / 8"
	lobby_player_count_lbl.add_theme_font_size_override("font_size", 15)
	lobby_player_count_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	hdr.add_child(lobby_player_count_lbl)

	lobby_code_badge = Label.new()
	lobby_code_badge.text = "LOCAL"
	lobby_code_badge.add_theme_font_size_override("font_size", 20)
	lobby_code_badge.add_theme_color_override("font_color", COL_ACCENT)
	hdr.add_child(lobby_code_badge)

	lobby_copy_btn = _make_btn("COPY INVITE CODE", true)
	lobby_copy_btn.custom_minimum_size = Vector2(158, 34)
	lobby_copy_btn.pressed.connect(func():
		if not current_room_code.is_empty():
			DisplayServer.clipboard_set(current_room_code)
			lobby_copy_btn.text = "COPIED!"
	)
	hdr.add_child(lobby_copy_btn)

	lobby_host_online_btn = _make_btn("HOST ONLINE / INVITE", true)
	lobby_host_online_btn.custom_minimum_size = Vector2(184, 34)
	lobby_host_online_btn.pressed.connect(_on_create_room_pressed)
	hdr.add_child(lobby_host_online_btn)

	# Main 2-column body
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)

	# Left column: Player Roster
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(265, 0)
	left_col.add_theme_constant_override("separation", 8)
	body.add_child(left_col)

	var roster_lbl := Label.new()
	roster_lbl.text = "PLAYERS"
	roster_lbl.add_theme_font_size_override("font_size", 13)
	roster_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	left_col.add_child(roster_lbl)

	var roster_scroll := ScrollContainer.new()
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_child(roster_scroll)

	lobby_members_box = VBoxContainer.new()
	lobby_members_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_members_box.add_theme_constant_override("separation", 6)
	roster_scroll.add_child(lobby_members_box)

	lobby_swap_team_btn = _make_btn("SWAP TEAM")
	lobby_swap_team_btn.custom_minimum_size = Vector2(0, 36)
	lobby_swap_team_btn.pressed.connect(_on_swap_team_pressed)
	left_col.add_child(lobby_swap_team_btn)

	# Right column: Presets, Map, Bots/MaxPlayers, Custom Settings Drawer
	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right_scroll)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 10)
	right_scroll.add_child(right_col)

	var preset_lbl := Label.new()
	preset_lbl.text = "MODE PRESET"
	preset_lbl.add_theme_font_size_override("font_size", 13)
	preset_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	right_col.add_child(preset_lbl)

	var preset_grid := GridContainer.new()
	preset_grid.columns = 3
	preset_grid.add_theme_constant_override("h_separation", 8)
	preset_grid.add_theme_constant_override("v_separation", 8)
	right_col.add_child(preset_grid)

	lobby_preset_buttons.clear()
	for pid in GameModeConfigScript.get_all_preset_ids():
		var pb := _make_btn(GameModeConfigScript.get_preset_label(pid))
		pb.custom_minimum_size = Vector2(0, 36)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(_on_lobby_preset_selected.bind(pid))
		preset_grid.add_child(pb)
		lobby_preset_buttons[pid] = pb

	# Map selector
	var r_map := _make_setting_row(right_col, "Arena Map", "Switches live behind the lobby")
	lobby_map_opt = OptionButton.new()
	lobby_map_opt.add_item("Mirrored Arena (46x32m)")
	lobby_map_opt.add_item("Yard (64x48m)")
	lobby_map_opt.custom_minimum_size = Vector2(210, 32)
	lobby_map_opt.item_selected.connect(func(idx: int):
		if lobby_syncing_ui: return
		lobby_config.map_id = "yard" if idx == 1 else "mirrored_arena"
		arena.load_map(lobby_config.map_id)
		_push_lobby_config()
	)
	r_map.add_child(lobby_map_opt)

	# Bot fill slider (available in both Local and Online Custom Games)
	var r_bots := _make_setting_row(right_col, "Bot Backfill", "AI players added alongside humans (0-11)")
	lobby_bots_row = r_bots.get_parent()
	lobby_bots_slider = HSlider.new()
	lobby_bots_slider.min_value = 0
	lobby_bots_slider.max_value = 11
	lobby_bots_slider.step = 1
	lobby_bots_slider.value = 0
	lobby_bots_slider.custom_minimum_size = Vector2(150, 24)
	r_bots.add_child(lobby_bots_slider)
	lobby_bots_val = Label.new()
	lobby_bots_val.text = "0"
	lobby_bots_val.custom_minimum_size = Vector2(30, 0)
	r_bots.add_child(lobby_bots_val)
	lobby_bots_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.bot_fill_count = int(v)
		if not is_lobby_online:
			lobby_config.bot_fill_count = maxi(1, lobby_config.bot_fill_count)
		lobby_config.max_players = maxi(lobby_config.max_players, lobby_config.bot_fill_count + 1)
		lobby_bots_val.text = str(lobby_config.bot_fill_count)
		_push_lobby_config()
	)

	# Max players slider (online room)
	var r_maxp := _make_setting_row(right_col, "Max Players", "Room capacity (2 to 12 peers)")
	lobby_maxp_row = r_maxp.get_parent()
	lobby_maxp_slider = HSlider.new()
	lobby_maxp_slider.min_value = 2
	lobby_maxp_slider.max_value = 12
	lobby_maxp_slider.step = 1
	lobby_maxp_slider.value = 8
	lobby_maxp_slider.custom_minimum_size = Vector2(150, 24)
	r_maxp.add_child(lobby_maxp_slider)
	lobby_maxp_val = Label.new()
	lobby_maxp_val.text = "8"
	lobby_maxp_val.custom_minimum_size = Vector2(30, 0)
	r_maxp.add_child(lobby_maxp_val)
	lobby_maxp_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.max_players = int(v)
		lobby_maxp_val.text = str(int(v))
		_push_lobby_config()
	)

	# Collapsible Custom Settings Drawer
	lobby_custom_toggle_btn = _make_btn("CUSTOM SETTINGS  +")
	lobby_custom_toggle_btn.custom_minimum_size = Vector2(0, 34)
	lobby_custom_toggle_btn.pressed.connect(func():
		lobby_custom_drawer.visible = not lobby_custom_drawer.visible
		lobby_custom_toggle_btn.text = "CUSTOM SETTINGS  -" if lobby_custom_drawer.visible else "CUSTOM SETTINGS  +"
	)
	right_col.add_child(lobby_custom_toggle_btn)

	lobby_custom_drawer = VBoxContainer.new()
	lobby_custom_drawer.visible = false
	lobby_custom_drawer.add_theme_constant_override("separation", 6)
	right_col.add_child(lobby_custom_drawer)

	_build_custom_settings_drawer(lobby_custom_drawer)

	# Footer
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	outer.add_child(footer)

	var btn_leave := _make_btn("LEAVE LOBBY")
	btn_leave.custom_minimum_size = Vector2(150, 40)
	btn_leave.pressed.connect(_on_leave_lobby_pressed)
	footer.add_child(btn_leave)

	var f_sp := Control.new()
	f_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(f_sp)

	lobby_start_btn = _make_btn("START MATCH", true)
	lobby_start_btn.custom_minimum_size = Vector2(200, 40)
	lobby_start_btn.pressed.connect(_on_lobby_start_pressed)
	footer.add_child(lobby_start_btn)

func _build_custom_settings_drawer(parent: VBoxContainer) -> void:
	var r_tm := _make_setting_row(parent, "Team Mode", "2 Teams or Free-For-All")
	cs_team_mode = OptionButton.new()
	cs_team_mode.add_item("2 Teams")
	cs_team_mode.add_item("Free-For-All")
	cs_team_mode.custom_minimum_size = Vector2(160, 30)
	cs_team_mode.item_selected.connect(func(i: int):
		if lobby_syncing_ui: return
		lobby_config.team_mode = "ffa" if i == 1 else "2_team"
		lobby_config.preset_id = "custom"
		_push_lobby_config()
	)
	r_tm.add_child(cs_team_mode)

	var r_fl := _make_setting_row(parent, "Match Flow", "Round elimination or continuous Respawn")
	cs_flow_type = OptionButton.new()
	cs_flow_type.add_item("Round-Based")
	cs_flow_type.add_item("Respawn")
	cs_flow_type.custom_minimum_size = Vector2(160, 30)
	cs_flow_type.item_selected.connect(func(i: int):
		if lobby_syncing_ui: return
		lobby_config.flow_type = "respawn" if i == 1 else "round"
		lobby_config.preset_id = "custom"
		_push_lobby_config()
	)
	r_fl.add_child(cs_flow_type)

	var r_sc := _make_setting_row(parent, "Score Limit", "Rounds, Kills, or KOTH seconds to win")
	cs_score_slider = HSlider.new()
	cs_score_slider.min_value = 3
	cs_score_slider.max_value = 150
	cs_score_slider.step = 1
	cs_score_slider.custom_minimum_size = Vector2(140, 24)
	r_sc.add_child(cs_score_slider)
	cs_score_val = Label.new()
	cs_score_val.custom_minimum_size = Vector2(38, 0)
	r_sc.add_child(cs_score_val)
	cs_score_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.score_limit = int(v)
		lobby_config.preset_id = "custom"
		cs_score_val.text = str(int(v))
		_push_lobby_config()
	)

	var r_tl := _make_setting_row(parent, "Time Limit (sec)", "Round timer or total match duration")
	cs_time_slider = HSlider.new()
	cs_time_slider.min_value = 30
	cs_time_slider.max_value = 900
	cs_time_slider.step = 15
	cs_time_slider.custom_minimum_size = Vector2(140, 24)
	r_tl.add_child(cs_time_slider)
	cs_time_val = Label.new()
	cs_time_val.custom_minimum_size = Vector2(42, 0)
	r_tl.add_child(cs_time_val)
	cs_time_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.time_limit_s = v
		lobby_config.preset_id = "custom"
		cs_time_val.text = "%ds" % int(v)
		_push_lobby_config()
	)

	var r_sh := _make_setting_row(parent, "Max Shield", "Set to 0 for Instagib / Tactical modes")
	cs_shield_slider = HSlider.new()
	cs_shield_slider.min_value = 0
	cs_shield_slider.max_value = 200
	cs_shield_slider.step = 25
	cs_shield_slider.custom_minimum_size = Vector2(140, 24)
	r_sh.add_child(cs_shield_slider)
	cs_shield_val = Label.new()
	cs_shield_val.custom_minimum_size = Vector2(38, 0)
	r_sh.add_child(cs_shield_val)
	cs_shield_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.max_shield = v
		lobby_config.preset_id = "custom"
		cs_shield_val.text = str(int(v))
		_push_lobby_config()
	)

	var r_hp := _make_setting_row(parent, "Max Health", "Base health beneath shields")
	cs_health_slider = HSlider.new()
	cs_health_slider.min_value = 25
	cs_health_slider.max_value = 200
	cs_health_slider.step = 25
	cs_health_slider.custom_minimum_size = Vector2(140, 24)
	r_hp.add_child(cs_health_slider)
	cs_health_val = Label.new()
	cs_health_val.custom_minimum_size = Vector2(38, 0)
	r_hp.add_child(cs_health_val)
	cs_health_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.max_health = v
		lobby_config.preset_id = "custom"
		cs_health_val.text = str(int(v))
		_push_lobby_config()
	)

	var r_gr := _make_setting_row(parent, "Gravity Multiplier", "Lower for moon-jump instagib")
	cs_grav_slider = HSlider.new()
	cs_grav_slider.min_value = 0.4
	cs_grav_slider.max_value = 1.6
	cs_grav_slider.step = 0.05
	cs_grav_slider.custom_minimum_size = Vector2(140, 24)
	r_gr.add_child(cs_grav_slider)
	cs_grav_val = Label.new()
	cs_grav_val.custom_minimum_size = Vector2(44, 0)
	r_gr.add_child(cs_grav_val)
	cs_grav_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.gravity_mult = v
		lobby_config.preset_id = "custom"
		cs_grav_val.text = "%.2fx" % v
		_push_lobby_config()
	)

	var r_sp := _make_setting_row(parent, "Move Speed Multiplier", "Scales walk, sprint & slide speed")
	cs_speed_slider = HSlider.new()
	cs_speed_slider.min_value = 0.7
	cs_speed_slider.max_value = 1.6
	cs_speed_slider.step = 0.05
	cs_speed_slider.custom_minimum_size = Vector2(140, 24)
	r_sp.add_child(cs_speed_slider)
	cs_speed_val = Label.new()
	cs_speed_val.custom_minimum_size = Vector2(44, 0)
	r_sp.add_child(cs_speed_val)
	cs_speed_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.move_speed_mult = v
		lobby_config.preset_id = "custom"
		cs_speed_val.text = "%.2fx" % v
		_push_lobby_config()
	)

	var r_wm := _make_setting_row(parent, "Weapon Rules", "Rotation, random, Gun Game ladder, or locked")
	cs_wep_mode = OptionButton.new()
	for lbl in ["Shared Rotation", "Random Respawn", "Gun Game Ladder", "Locked Weapon"]:
		cs_wep_mode.add_item(lbl)
	cs_wep_mode.custom_minimum_size = Vector2(160, 30)
	cs_wep_mode.item_selected.connect(func(i: int):
		if lobby_syncing_ui: return
		var modes := ["shared_rotation", "random_respawn", "gun_game_ladder", "locked"]
		lobby_config.weapon_mode = modes[i]
		lobby_config.preset_id = "custom"
		_push_lobby_config()
	)
	r_wm.add_child(cs_wep_mode)

	var r_lw := _make_setting_row(parent, "Locked Weapon", "Used when Weapon Rules is Locked")
	cs_locked_wep = OptionButton.new()
	for wid in WeaponCatalog.ROTATION_ORDER:
		cs_locked_wep.add_item(str(WeaponCatalog.get_weapon(wid)["short_name"]))
	cs_locked_wep.custom_minimum_size = Vector2(160, 30)
	cs_locked_wep.item_selected.connect(func(i: int):
		if lobby_syncing_ui: return
		lobby_config.locked_weapon_id = WeaponCatalog.ROTATION_ORDER[i]
		lobby_config.preset_id = "custom"
		_push_lobby_config()
	)
	r_lw.add_child(cs_locked_wep)

	var r_ff := _make_setting_row(parent, "Friendly Fire", "Allow damaging teammates in 2-Team modes")
	cs_ff_chk = CheckBox.new()
	cs_ff_chk.toggled.connect(func(on: bool):
		if lobby_syncing_ui: return
		lobby_config.friendly_fire = on
		lobby_config.preset_id = "custom"
		_push_lobby_config()
	)
	r_ff.add_child(cs_ff_chk)

	var r_ia := _make_setting_row(parent, "Infinite Ammo", "No reloading required")
	cs_inf_ammo_chk = CheckBox.new()
	cs_inf_ammo_chk.toggled.connect(func(on: bool):
		if lobby_syncing_ui: return
		lobby_config.infinite_ammo = on
		lobby_config.preset_id = "custom"
		_push_lobby_config()
	)
	r_ia.add_child(cs_inf_ammo_chk)

	# Save / Load custom preset locally
	var preset_io_row := HBoxContainer.new()
	preset_io_row.add_theme_constant_override("separation", 8)
	parent.add_child(preset_io_row)

	var btn_save_p := _make_btn("SAVE CUSTOM PRESET")
	btn_save_p.custom_minimum_size = Vector2(0, 34)
	btn_save_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save_p.pressed.connect(func():
		GameModeConfigScript.save_custom_preset("My Custom Mode", lobby_config)
		cs_preset_status_lbl.text = "Saved 'My Custom Mode' locally."
	)
	preset_io_row.add_child(btn_save_p)

	var btn_load_p := _make_btn("LOAD CUSTOM PRESET")
	btn_load_p.custom_minimum_size = Vector2(0, 34)
	btn_load_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_load_p.pressed.connect(func():
		var saved: Dictionary = GameModeConfigScript.load_all_custom_presets()
		if saved.has("My Custom Mode"):
			lobby_config = GameModeConfigScript.from_dict(saved["My Custom Mode"])
			arena.load_map(lobby_config.map_id)
			_push_lobby_config()
			cs_preset_status_lbl.text = "Loaded 'My Custom Mode'."
		else:
			cs_preset_status_lbl.text = "No saved custom preset found yet."
	)
	preset_io_row.add_child(btn_load_p)

	cs_preset_status_lbl = Label.new()
	cs_preset_status_lbl.text = ""
	cs_preset_status_lbl.add_theme_font_size_override("font_size", 12)
	cs_preset_status_lbl.add_theme_color_override("font_color", COL_ACCENT)
	parent.add_child(cs_preset_status_lbl)

func _on_lobby_preset_selected(preset_id: String) -> void:
	if is_lobby_online and not NetworkManager.is_room_host():
		return
	var prev_bots: int = lobby_config.bot_fill_count
	lobby_config = GameModeConfigScript.get_preset(preset_id)
	if not is_lobby_online:
		lobby_config.bot_fill_count = clampi(prev_bots if prev_bots > 0 else (1 if preset_id == "duel_1v1" else 5), 1, 11)
		lobby_config.max_players = maxi(lobby_config.max_players, lobby_config.bot_fill_count + 1)
	arena.load_map(lobby_config.map_id)
	_push_lobby_config()

func _push_lobby_config() -> void:
	if is_lobby_online and NetworkManager.is_room_host():
		NetworkManager.request_update_room_config(lobby_config.to_dict())
	_refresh_lobby_ui()

func _refresh_lobby_ui() -> void:
	lobby_syncing_ui = true
	var can_edit := (not is_lobby_online) or NetworkManager.is_room_host()

	lobby_header_title.text = "ONLINE CUSTOM ROOM" if is_lobby_online else "LOCAL CUSTOM GAME"
	lobby_copy_btn.visible = is_lobby_online and not current_room_code.is_empty()
	lobby_host_online_btn.visible = not is_lobby_online
	lobby_code_badge.text = ("CODE: %s" % current_room_code) if is_lobby_online else "OFFLINE"
	lobby_bots_row.visible = true
	lobby_maxp_row.visible = is_lobby_online

	for pid in lobby_preset_buttons.keys():
		var pb: Button = lobby_preset_buttons[pid]
		_style_btn(pb, pid == lobby_config.preset_id)
		pb.disabled = not can_edit

	lobby_map_opt.selected = 1 if lobby_config.map_id == "yard" else 0
	lobby_map_opt.disabled = not can_edit
	var shown_bots: int = lobby_config.bot_fill_count if is_lobby_online else maxi(1, lobby_config.bot_fill_count)
	lobby_bots_slider.min_value = 0 if is_lobby_online else 1
	lobby_bots_slider.value = shown_bots
	lobby_bots_slider.editable = can_edit
	lobby_bots_val.text = str(shown_bots)
	lobby_maxp_slider.value = lobby_config.max_players
	lobby_maxp_slider.editable = can_edit
	lobby_maxp_val.text = str(lobby_config.max_players)

	cs_team_mode.selected = 1 if lobby_config.team_mode == "ffa" else 0
	cs_team_mode.disabled = not can_edit
	cs_flow_type.selected = 1 if lobby_config.flow_type == "respawn" else 0
	cs_flow_type.disabled = not can_edit
	cs_score_slider.value = lobby_config.score_limit
	cs_score_slider.editable = can_edit
	cs_score_val.text = str(lobby_config.score_limit)
	cs_time_slider.value = lobby_config.time_limit_s
	cs_time_slider.editable = can_edit
	cs_time_val.text = "%ds" % int(lobby_config.time_limit_s)
	cs_shield_slider.value = lobby_config.max_shield
	cs_shield_slider.editable = can_edit
	cs_shield_val.text = str(int(lobby_config.max_shield))
	cs_health_slider.value = lobby_config.max_health
	cs_health_slider.editable = can_edit
	cs_health_val.text = str(int(lobby_config.max_health))
	cs_grav_slider.value = lobby_config.gravity_mult
	cs_grav_slider.editable = can_edit
	cs_grav_val.text = "%.2fx" % lobby_config.gravity_mult
	cs_speed_slider.value = lobby_config.move_speed_mult
	cs_speed_slider.editable = can_edit
	cs_speed_val.text = "%.2fx" % lobby_config.move_speed_mult

	var wm_list := ["shared_rotation", "random_respawn", "gun_game_ladder", "locked"]
	cs_wep_mode.selected = maxi(0, wm_list.find(lobby_config.weapon_mode))
	cs_wep_mode.disabled = not can_edit
	cs_locked_wep.selected = maxi(0, WeaponCatalog.ROTATION_ORDER.find(lobby_config.locked_weapon_id))
	cs_locked_wep.disabled = not can_edit
	cs_ff_chk.button_pressed = lobby_config.friendly_fire
	cs_ff_chk.disabled = not can_edit
	cs_inf_ammo_chk.button_pressed = lobby_config.infinite_ammo
	cs_inf_ammo_chk.disabled = not can_edit

	lobby_swap_team_btn.visible = is_lobby_online and lobby_config.team_mode == "2_team"

	# Populate roster list
	for c in lobby_members_box.get_children():
		c.queue_free()

	if is_lobby_online:
		var members: Array = NetworkManager.current_room.get("members", [])
		var host_id: int = int(NetworkManager.current_room.get("host_peer_id", -1))
		var bot_slots := clampi(lobby_config.bot_fill_count, 0, maxi(0, lobby_config.max_players - members.size()))
		var total_online := members.size() + bot_slots
		lobby_player_count_lbl.text = "%d / %d" % [total_online, lobby_config.max_players]
		var count_a := 0
		var count_b := 0
		for m in members:
			var is_host := int(m["peer_id"]) == host_id
			var team_idx := int(m["team"])
			if team_idx == 0: count_a += 1
			else: count_b += 1
			var badge := "FFA" if lobby_config.team_mode == "ffa" else ("BLUE" if team_idx == 0 else "ORANGE")
			var col := Color.WHITE if lobby_config.team_mode == "ffa" else (COL_TEAM_A if team_idx == 0 else COL_TEAM_B)
			var crown := "[HOST] " if is_host else ""
			lobby_members_box.add_child(_make_roster_card(crown + str(m["name"]), badge, col))
		for i in range(bot_slots):
			var bteam := 0
			if lobby_config.team_mode == "2_team":
				if count_a <= count_b:
					bteam = 0
					count_a += 1
				else:
					bteam = 1
					count_b += 1
			var bbadge := "FFA" if lobby_config.team_mode == "ffa" else ("BLUE" if bteam == 0 else "ORANGE")
			var bcol := COL_TEXT_MUTED if lobby_config.team_mode == "ffa" else (COL_TEAM_A if bteam == 0 else COL_TEAM_B)
			lobby_members_box.add_child(_make_roster_card("Bot %d (AI)" % (i + 1), bbadge, bcol))
		lobby_start_btn.disabled = (not can_edit) or total_online < 2
		lobby_start_btn.text = "START MATCH" if can_edit else "WAITING FOR HOST..."
		DiscordRPC.set_private_lobby(current_room_code, lobby_config.preset_name, total_online, lobby_config.max_players)
	else:
		var total_p := 1 + maxi(1, lobby_config.bot_fill_count)
		lobby_player_count_lbl.text = "%d Players (1 + %d Bots)" % [total_p, total_p - 1]
		var my_badge := "FFA" if lobby_config.team_mode == "ffa" else "BLUE"
		lobby_members_box.add_child(_make_roster_card("[HOST] " + player_display_name, my_badge, COL_TEAM_A))
		for i in range(total_p - 1):
			var bteam := ((i + 1) % 2)
			var bbadge := "FFA" if lobby_config.team_mode == "ffa" else ("BLUE" if bteam == 0 else "ORANGE")
			var bcol := COL_TEXT_MUTED if lobby_config.team_mode == "ffa" else (COL_TEAM_A if bteam == 0 else COL_TEAM_B)
			lobby_members_box.add_child(_make_roster_card("Bot %d" % (i + 1), bbadge, bcol))
		lobby_start_btn.disabled = false
		lobby_start_btn.text = "START MATCH"

	lobby_syncing_ui = false

func _make_roster_card(name_text: String, badge_text: String, col: Color) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_ROW_BG
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	card.add_child(h)
	var n_lbl := Label.new()
	n_lbl.text = name_text
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_lbl.add_theme_font_size_override("font_size", 14)
	n_lbl.add_theme_color_override("font_color", Color.WHITE)
	h.add_child(n_lbl)

	var b_lbl := Label.new()
	b_lbl.text = badge_text
	b_lbl.add_theme_font_size_override("font_size", 12)
	b_lbl.add_theme_color_override("font_color", col)
	h.add_child(b_lbl)
	return card

func _on_swap_team_pressed() -> void:
	if not is_lobby_online:
		return
	var members: Array = NetworkManager.current_room.get("members", [])
	for m in members:
		if int(m["peer_id"]) == NetworkManager.local_peer_id:
			var next_team := 1 - int(m["team"])
			NetworkManager.request_set_team(next_team)
			return

func _on_leave_lobby_pressed() -> void:
	if is_lobby_online:
		NetworkManager.disconnect_network()
	is_lobby_online = false
	current_room_code = ""
	DiscordRPC.set_in_menu()
	_show_left_view(main_view)

func _on_lobby_start_pressed() -> void:
	if is_lobby_online:
		NetworkManager.request_start_room_match()
	else:
		if menu_camera:
			menu_camera.current = false
		hud.clear_killfeed()
		match_manager.start_offline_match(arena, lobby_config, player_display_name, 1, _sens_to_radians(), player_fov)
		_attach_local_player_hud()

# --- Settings Overlay ---

func _build_settings_overlay(root: Control) -> void:
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	settings_panel.offset_left = -390
	settings_panel.offset_right = 390
	settings_panel.offset_top = -275
	settings_panel.offset_bottom = 275
	settings_panel.visible = false
	var s := StyleBoxFlat.new()
	s.bg_color = COL_PANEL_SOLID
	s.border_color = COL_BORDER
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	settings_panel.add_theme_stylebox_override("panel", s)
	root.add_child(settings_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 20)
	settings_panel.add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	margin.add_child(outer)

	var header := HBoxContainer.new()
	outer.add_child(header)
	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 4)
	header.add_child(tab_bar)

	var tab_names := ["VIDEO", "AUDIO", "CONTROLS", "GENERAL"]
	tab_buttons.clear()
	tab_pages.clear()

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)

	var pages_holder := VBoxContainer.new()
	pages_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages_holder)

	for i in range(tab_names.size()):
		var tb := Button.new()
		tb.text = tab_names[i]
		tb.pressed.connect(_select_settings_tab.bind(i))
		tab_bar.add_child(tb)
		tab_buttons.append(tb)

		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 8)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pages_holder.add_child(page)
		tab_pages.append(page)

	# TAB 0: VIDEO
	var p_vid := tab_pages[0]

	var r_dm := _make_setting_row(p_vid, "Display Mode", "Borderless Fullscreen recommended for fast Alt-Tab")
	opt_display_mode = OptionButton.new()
	for label in ["Windowed", "Borderless Fullscreen", "Exclusive Fullscreen"]:
		opt_display_mode.add_item(label)
	opt_display_mode.selected = display_mode
	opt_display_mode.custom_minimum_size = Vector2(220, 32)
	opt_display_mode.item_selected.connect(func(i: int): display_mode = i; _save_settings(); _apply_settings())
	r_dm.add_child(opt_display_mode)

	var r_res := _make_setting_row(p_vid, "Window Resolution", "Applies when Display Mode is set to Windowed")
	opt_resolution = OptionButton.new()
	for label in ["1280 x 720", "1600 x 900", "1920 x 1080", "2560 x 1440"]:
		opt_resolution.add_item(label)
	opt_resolution.selected = resolution_index
	opt_resolution.custom_minimum_size = Vector2(220, 32)
	opt_resolution.item_selected.connect(func(i: int): resolution_index = i; _save_settings(); _apply_settings())
	r_res.add_child(opt_resolution)

	var r_scale := _make_setting_row(p_vid, "3D Render Scale", "100% renders at native monitor sharpness")
	opt_sharpness = OptionButton.new()
	for label in ["75% (Higher FPS)", "100% (Native)", "125% (Extra Crisp)"]:
		opt_sharpness.add_item(label)
	opt_sharpness.selected = render_scale_index
	opt_sharpness.custom_minimum_size = Vector2(220, 32)
	opt_sharpness.item_selected.connect(func(i: int): render_scale_index = i; _save_settings(); _apply_settings())
	r_scale.add_child(opt_sharpness)

	var r_aa := _make_setting_row(p_vid, "Anti-Aliasing", "Smooths jagged edges; Off gives highest FPS and sharpness")
	opt_aa = OptionButton.new()
	for label in ["Off", "2x MSAA", "4x MSAA"]:
		opt_aa.add_item(label)
	opt_aa.selected = aa_mode
	opt_aa.custom_minimum_size = Vector2(220, 32)
	opt_aa.item_selected.connect(func(i: int): aa_mode = i; _save_settings(); _apply_settings())
	r_aa.add_child(opt_aa)

	var r_fps := _make_setting_row(p_vid, "Max FPS Limit", "Cap frame rate or leave Unlimited")
	opt_fps_cap = OptionButton.new()
	for label in ["Unlimited", "240 FPS", "144 FPS", "120 FPS", "60 FPS"]:
		opt_fps_cap.add_item(label)
	opt_fps_cap.selected = fps_cap_index
	opt_fps_cap.custom_minimum_size = Vector2(220, 32)
	opt_fps_cap.item_selected.connect(func(i: int): fps_cap_index = i; _save_settings(); _apply_settings())
	r_fps.add_child(opt_fps_cap)

	var r_fov := _make_setting_row(p_vid, "Field of View", "Horizontal camera view angle (75 - 110)")
	slider_fov = HSlider.new()
	slider_fov.min_value = 75.0
	slider_fov.max_value = 110.0
	slider_fov.step = 1.0
	slider_fov.value = player_fov
	slider_fov.custom_minimum_size = Vector2(170, 24)
	r_fov.add_child(slider_fov)
	lbl_fov_val = Label.new()
	lbl_fov_val.text = "%d" % int(player_fov)
	lbl_fov_val.custom_minimum_size = Vector2(40, 0)
	r_fov.add_child(lbl_fov_val)
	slider_fov.value_changed.connect(func(v: float): player_fov = v; lbl_fov_val.text = "%d" % int(v); _save_settings(); _apply_settings())

	var r_vsync := _make_setting_row(p_vid, "VSync", "Disable for lowest mouse input latency")
	chk_vsync = CheckBox.new()
	chk_vsync.button_pressed = vsync_enabled
	chk_vsync.toggled.connect(func(on: bool): vsync_enabled = on; _save_settings(); _apply_settings())
	r_vsync.add_child(chk_vsync)

	var r_shad := _make_setting_row(p_vid, "Shadows", "Soft sunlight shadows across the arena")
	chk_shadows = CheckBox.new()
	chk_shadows.button_pressed = shadows_enabled
	chk_shadows.toggled.connect(func(on: bool): shadows_enabled = on; _save_settings(); _apply_settings())
	r_shad.add_child(chk_shadows)

	# TAB 1: AUDIO
	var p_aud := tab_pages[1]
	var r_vol := _make_setting_row(p_aud, "Master Volume", "Controls all weapon, shield, and movement sound effects")
	slider_vol = HSlider.new()
	slider_vol.min_value = 0.0
	slider_vol.max_value = 1.0
	slider_vol.step = 0.05
	slider_vol.value = master_volume
	slider_vol.custom_minimum_size = Vector2(180, 24)
	r_vol.add_child(slider_vol)
	lbl_vol_val = Label.new()
	lbl_vol_val.text = "%d%%" % int(master_volume * 100.0)
	lbl_vol_val.custom_minimum_size = Vector2(44, 0)
	r_vol.add_child(lbl_vol_val)
	slider_vol.value_changed.connect(func(v: float): master_volume = v; lbl_vol_val.text = "%d%%" % int(v * 100.0); _save_settings(); _apply_settings())

	# TAB 2: CONTROLS
	var p_ctrl := tab_pages[2]
	var r_sens := _make_setting_row(p_ctrl, "Mouse Sensitivity", "Aim speed on a 1.0 to 10.0 scale")
	slider_sens = HSlider.new()
	slider_sens.min_value = 1.0
	slider_sens.max_value = 10.0
	slider_sens.step = 0.25
	slider_sens.value = sensitivity_ui
	slider_sens.custom_minimum_size = Vector2(180, 24)
	r_sens.add_child(slider_sens)
	lbl_sens_val = Label.new()
	lbl_sens_val.text = "%.1f" % sensitivity_ui
	lbl_sens_val.custom_minimum_size = Vector2(40, 0)
	r_sens.add_child(lbl_sens_val)
	slider_sens.value_changed.connect(func(v: float): sensitivity_ui = v; lbl_sens_val.text = "%.1f" % v; _save_settings(); _apply_settings())

	keybind_buttons.clear()
	for entry in REBINDABLE_ACTIONS:
		var act: String = entry[0]
		var label_text: String = entry[1]
		var r_bind := _make_setting_row(p_ctrl, label_text, "Click to rebind (Esc to cancel)")
		var kb_btn := _make_btn(_format_action_key(act))
		kb_btn.custom_minimum_size = Vector2(160, 34)
		kb_btn.pressed.connect(func():
			waiting_rebind_action = act
			_sync_settings_ui()
			kb_btn.text = "Press any key..."
		)
		r_bind.add_child(kb_btn)
		keybind_buttons[act] = kb_btn

	# TAB 3: GENERAL
	var p_gen := tab_pages[3]
	var r_name := _make_setting_row(p_gen, "Player Name", "Displayed in lobbies, killfeed, and Tab scoreboard")
	player_name_input = LineEdit.new()
	player_name_input.text = player_display_name
	player_name_input.max_length = 16
	player_name_input.custom_minimum_size = Vector2(200, 32)
	player_name_input.text_changed.connect(func(txt: String):
		var c := txt.strip_edges()
		player_display_name = c if not c.is_empty() else "Player"
		_save_settings()
	)
	r_name.add_child(player_name_input)

	var r_fps_chk := _make_setting_row(p_gen, "Show FPS Counter", "Toggle anytime in-game by pressing F1")
	chk_fps = CheckBox.new()
	chk_fps.button_pressed = show_fps
	chk_fps.toggled.connect(func(on: bool): show_fps = on; _save_settings(); _apply_settings())
	r_fps_chk.add_child(chk_fps)

	var footer := HBoxContainer.new()
	outer.add_child(footer)
	var btn_reset := _make_btn("RESET DEFAULTS")
	btn_reset.custom_minimum_size = Vector2(160, 38)
	btn_reset.pressed.connect(_reset_default_settings)
	footer.add_child(btn_reset)

	var f_spacer := Control.new()
	f_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(f_spacer)

	var btn_done := _make_btn("DONE", true)
	btn_done.custom_minimum_size = Vector2(140, 38)
	btn_done.pressed.connect(_close_settings)
	footer.add_child(btn_done)

# --- Match Launch & Network Callbacks ---

func _start_bot_practice() -> void:
	NetworkManager.disconnect_network()
	is_lobby_online = false
	if menu_camera:
		menu_camera.current = false
	hud.clear_killfeed()
	var duel_cfg = GameModeConfigScript.duel_1v1()
	duel_cfg.bot_fill_count = 1
	match_manager.start_offline_match(arena, duel_cfg, player_display_name, 1, _sens_to_radians(), player_fov)
	_attach_local_player_hud()

func _on_local_custom_pressed() -> void:
	NetworkManager.disconnect_network()
	is_lobby_online = false
	current_room_code = ""
	if lobby_config.bot_fill_count <= 0:
		lobby_config.bot_fill_count = 3
	_show_custom_lobby()

func _on_quick_match_pressed() -> void:
	current_room_code = ""
	status_label.text = ""
	queue_elapsed = 0.0
	is_searching_quick_match = true
	queue_title_label.text = "QUICK MATCH (1v1)"
	queue_timer_label.text = "0:00"
	queue_hint_label.text = "Searching for an opponent..."
	_show_left_view(queue_view)
	NetworkManager.connect_to_server(NetworkManager.server_url, func():
		NetworkManager.request_quick_match(player_display_name)
	)

func _on_create_room_pressed() -> void:
	current_room_code = ""
	status_label.text = ""
	is_searching_quick_match = false
	queue_title_label.text = "CREATING ROOM..."
	queue_timer_label.text = "..."
	queue_hint_label.text = "Connecting to server..."
	_show_left_view(queue_view)
	NetworkManager.connect_to_server(NetworkManager.server_url, func():
		NetworkManager.request_create_room(player_display_name, lobby_config.to_dict())
	)

func _on_join_room_pressed() -> void:
	var code := room_code_input.text.strip_edges().to_upper()
	if code.length() != 4:
		status_label.text = "Enter a 4-letter room code."
		return
	is_searching_quick_match = false
	status_label.text = ""
	queue_title_label.text = "JOINING ROOM %s" % code
	queue_timer_label.text = code
	queue_hint_label.text = "Connecting to lobby..."
	_show_left_view(queue_view)
	NetworkManager.connect_to_server(NetworkManager.server_url, func():
		NetworkManager.request_join_room(code, player_display_name)
	)

func _on_room_updated(room_data: Dictionary) -> void:
	is_searching_quick_match = false
	is_lobby_online = true
	current_room_code = str(room_data.get("code", ""))
	lobby_config = GameModeConfigScript.from_dict(room_data.get("mode_config", {}))
	if arena and arena.current_map_id != lobby_config.map_id:
		arena.load_map(lobby_config.map_id)
	lobby_copy_btn.text = "COPY INVITE CODE"
	if not match_active:
		menu_layer.visible = true
		_show_custom_lobby()

func _on_room_match_started(room_data: Dictionary) -> void:
	is_searching_quick_match = false
	is_lobby_online = true
	current_room_code = str(room_data.get("code", ""))
	if menu_camera:
		menu_camera.current = false
	hud.clear_killfeed()
	match_manager.start_online_room_match(arena, room_data, _sens_to_radians(), player_fov)
	_attach_local_player_hud()

func _on_room_peer_left(_peer_id: int, room_data: Dictionary) -> void:
	if not match_active and is_lobby_online:
		_on_room_updated(room_data)
	elif match_active and (room_data.get("members", []).size() + match_manager.config.bot_fill_count) < 2:
		_leave_match_to_menu()
		status_label.text = "Other players left the match."

func _attach_local_player_hud() -> void:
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

func _leave_match_to_menu() -> void:
	match_manager.stop_match()
	NetworkManager.disconnect_network()
	match_active = false
	is_lobby_online = false
	current_room_code = ""
	if menu_camera:
		menu_camera.current = true
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer.visible = true
	status_label.text = ""
	_show_left_view(main_view)
	DiscordRPC.set_in_menu()

func _on_network_status(msg: String) -> void:
	if not NetworkManager.is_online_match:
		return
	if status_label:
		status_label.text = msg
	if queue_hint_label and queue_view.visible:
		queue_hint_label.text = msg

func _on_connection_failed(reason: String) -> void:
	is_searching_quick_match = false
	if status_label:
		status_label.text = reason
	_show_left_view(main_view)

func _on_match_finished(summary: Dictionary) -> void:
	match_active = false
	if menu_camera:
		menu_camera.current = true
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer.visible = true
	if is_lobby_online and NetworkManager.is_online_match:
		if NetworkManager.is_room_host():
			NetworkManager.request_return_to_lobby()
		_show_custom_lobby()
	else:
		_show_left_view(main_view)
		DiscordRPC.set_in_menu()
	if status_label:
		status_label.text = "%s - %s" % [str(summary.get("headline", "MATCH OVER")), str(summary.get("detail", ""))]
