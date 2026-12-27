extends Node3D

# Root scene controller for Project 1v1.
# - One clean main menu entry: Play (Quick Match), Custom Game, Join Room, Settings, Quit
# - Unified Custom Game Lobby: starts local immediately with 1-click Host Online / Copy Invite
# - Preset-driven Live Rule Summary + adaptive 2-Team / FFA actionable roster + inline segmented rule tabs
# - Consistent 204px control grid, real color hierarchy, custom thin dark scrollbars & crisp toggles

const OrbitalDepotScene := preload("res://scenes/orbital_depot.tscn")
const OrbitalDepotScript := preload("res://scripts/arena/orbital_depot.gd")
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
const BOT_DIFF_NAMES: Array[String] = ["EASY", "MED", "SWEAT"]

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
	["reload", "Reload"],
	["interact", "Interact / Drive / Zipline"]
]

# Real color hierarchy:
# - Cyan: primary actions & active selections
# - Green: live / online status
# - Red: destructive actions (Quit, Kick, Leave, Reset Defaults)
# - Muted gray: local / offline / disabled states
const COL_PANEL := Color(0.06, 0.08, 0.12, 0.92)
const COL_PANEL_SOLID := Color(0.07, 0.09, 0.14, 0.97)
const COL_ROW_BG := Color(0.10, 0.13, 0.19, 0.72)
const COL_CARD_BG := Color(0.09, 0.12, 0.17, 0.88)
const COL_BORDER := Color(0.20, 0.26, 0.36, 0.88)
const COL_BTN := Color(0.12, 0.16, 0.23, 0.96)
const COL_BTN_HOVER := Color(0.18, 0.24, 0.34, 1.0)
const COL_ACCENT := Color(0.18, 0.68, 0.92, 0.96)
const COL_ACCENT_HOVER := Color(0.28, 0.78, 0.99, 1.0)
const COL_LIVE := Color(0.16, 0.76, 0.44, 0.96)
const COL_DANGER := Color(0.76, 0.22, 0.24, 0.94)
const COL_DANGER_HOVER := Color(0.90, 0.28, 0.30, 1.0)
const COL_WARN := Color(0.95, 0.68, 0.18)
const COL_MUTED_CHIP := Color(0.18, 0.22, 0.29, 0.94)
const COL_TEXT_MUTED := Color(0.60, 0.67, 0.76)
const COL_TEAM_A := Color(0.20, 0.66, 0.92)
const COL_TEAM_B := Color(0.92, 0.54, 0.14)

const CONTROL_COL_W: int = 204
const ROW_MIN_H: int = 46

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

var tab_buttons: Array[Button] = []
var tab_pages: Array[VBoxContainer] = []
var active_tab_index: int = 0

var status_label: Label
var queue_title_label: Label
var queue_timer_label: Label
var queue_hint_label: Label
var join_room_btn: Button
var room_code_input: LineEdit
var queue_elapsed: float = 0.0
var is_searching_quick_match: bool = false

# Unified Custom Game Lobby state & widgets
var lobby_config = null
var base_preset_id: String = "duel_1v1"
var local_player_team: int = 0
var is_lobby_online: bool = false
var current_room_code: String = ""
var lobby_syncing_ui: bool = false
var active_rule_tab: int = 0

var lobby_status_chip: Label
var lobby_code_badge: Label
var lobby_host_invite_btn: Button
var lobby_player_count_lbl: Label
var lobby_roster_container: Control
var lobby_add_bot_btn: Button
var lobby_backfill_lbl: Label
var lobby_backfill_minus: Button
var lobby_backfill_plus: Button
var lobby_summary_lbl: Label
var lobby_warning_lbl: Label
var lobby_leave_btn: Button
var lobby_start_btn: Button
var lobby_preset_buttons: Dictionary = {}
var rule_tab_buttons: Array[Button] = []
var rule_tab_pages: Array[VBoxContainer] = []
var rule_title_labels: Dictionary = {} # key -> { "label": Label, "base": String }

# Rule tab controls
var cs_map_opt: OptionButton
var cs_team_mode: OptionButton
var cs_flow_type: OptionButton
var cs_score_slider: HSlider
var cs_score_val: Label
var cs_time_slider: HSlider
var cs_time_val: Label
var cs_maxp_slider: HSlider
var cs_maxp_val: Label
var cs_maxp_row: Control

var cs_shield_slider: HSlider
var cs_shield_val: Label
var cs_health_slider: HSlider
var cs_health_val: Label
var cs_regen_slider: HSlider
var cs_regen_val: Label
var cs_dmg_slider: HSlider
var cs_dmg_val: Label
var cs_hs_slider: HSlider
var cs_hs_val: Label
var cs_ff_btn: Button

var cs_wep_mode: OptionButton
var cs_locked_wep: OptionButton
var cs_inf_ammo_btn: Button

var cs_speed_slider: HSlider
var cs_speed_val: Label
var cs_jump_slider: HSlider
var cs_jump_val: Label
var cs_grav_slider: HSlider
var cs_grav_val: Label
var cs_slide_btn: Button
var cs_preset_io_lbl: Label

# Settings controls
var opt_display_mode: OptionButton
var opt_resolution: OptionButton
var opt_sharpness: OptionButton
var opt_aa: OptionButton
var opt_fps_cap: OptionButton
var btn_vsync: Button
var btn_shadows: Button
var btn_fps: Button
var slider_fov: HSlider
var lbl_fov_val: Label
var slider_vol: HSlider
var lbl_vol_val: Label
var slider_sens: HSlider
var lbl_sens_val: Label
var player_name_input: LineEdit
var server_url_input: LineEdit

# Keybind rebinding state
var keybind_buttons: Dictionary = {}
var default_keybinds: Dictionary = {}
var waiting_rebind_action: String = ""

var match_active: bool = false

# Saved user settings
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
	_ensure_default_bot_roster(1)
	_capture_default_keybinds()
	_load_settings()

	arena = OrbitalDepotScene.instantiate()
	add_child(arena)
	arena.set_menu_mode(true)

	menu_camera = Camera3D.new()
	menu_camera.fov = 58.0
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
	menu_cam_angle += delta * 0.10
	var focus: Dictionary = arena.get_menu_camera_focus() if (arena and arena.has_method("get_menu_camera_focus")) else {"center": Vector3(0, 4, 0), "radius": 44.0, "height": 22.0}
	var center: Vector3 = focus["center"]
	var radius: float = float(focus["radius"])
	var height: float = float(focus["height"])
	var cam_pos := Vector3(center.x + cos(menu_cam_angle) * radius, height + sin(menu_cam_angle * 0.7) * 1.4, center.z + sin(menu_cam_angle) * radius)
	menu_camera.global_position = cam_pos
	menu_camera.look_at(center, Vector3.UP)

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
	if btn_vsync: _set_toggle_visual(btn_vsync, vsync_enabled)
	if btn_shadows: _set_toggle_visual(btn_shadows, shadows_enabled)
	if btn_fps: _set_toggle_visual(btn_fps, show_fps)
	if slider_fov: slider_fov.value = player_fov
	if lbl_fov_val: lbl_fov_val.text = "%d" % int(player_fov)
	if slider_vol: slider_vol.value = master_volume
	if lbl_vol_val: lbl_vol_val.text = "%d%%" % int(master_volume * 100.0)
	if slider_sens: slider_sens.value = sensitivity_ui
	if lbl_sens_val: lbl_sens_val.text = "%.1f" % sensitivity_ui
	if player_name_input: player_name_input.text = player_display_name
	if server_url_input: server_url_input.text = NetworkManager.server_url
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
	if btn_fps:
		_set_toggle_visual(btn_fps, show_fps)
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

func _show_custom_lobby() -> void:
	waiting_rebind_action = ""
	left_panel.visible = false
	settings_panel.visible = false
	custom_lobby_panel.visible = true
	_select_rule_tab(active_rule_tab)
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
		_style_tab_btn(tab_buttons[i], i == idx)
	# Match modal height tightly to tab content so short tabs never feel empty
	var tab_heights := [520, 260, 520, 376]
	var h: float = float(tab_heights[clampi(idx, 0, tab_heights.size() - 1)])
	settings_panel.offset_top = -h * 0.5
	settings_panel.offset_bottom = h * 0.5

func _select_rule_tab(idx: int) -> void:
	active_rule_tab = idx
	for i in range(rule_tab_pages.size()):
		rule_tab_pages[i].visible = (i == idx)
	for i in range(rule_tab_buttons.size()):
		_style_tab_btn(rule_tab_buttons[i], i == idx)

func _resume_match() -> void:
	_apply_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_layer.visible = false

# --- Theme & Deslopified Control Primitives ---

func _build_ui_theme() -> Theme:
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Inter", "Arial"])
	t.default_font = font
	t.default_font_size = 14

	# Thin dark scrollbar (kills default Godot gray scrollbar)
	var sb_track := StyleBoxFlat.new()
	sb_track.bg_color = Color(0.05, 0.07, 0.10, 0.55)
	sb_track.set_corner_radius_all(3)
	sb_track.content_margin_left = 3
	sb_track.content_margin_right = 3

	var sb_grab := StyleBoxFlat.new()
	sb_grab.bg_color = Color(0.24, 0.30, 0.40, 0.85)
	sb_grab.set_corner_radius_all(3)

	var sb_grab_hov := StyleBoxFlat.new()
	sb_grab_hov.bg_color = Color(0.32, 0.42, 0.56, 0.95)
	sb_grab_hov.set_corner_radius_all(3)

	t.set_stylebox("scroll", "VScrollBar", sb_track)
	t.set_stylebox("grabber", "VScrollBar", sb_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_hov)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_hov)

	# Styled LineEdit & OptionButton
	var input_bg := StyleBoxFlat.new()
	input_bg.bg_color = Color(0.08, 0.11, 0.16, 0.96)
	input_bg.border_color = COL_BORDER
	input_bg.set_border_width_all(1)
	input_bg.set_corner_radius_all(5)
	input_bg.content_margin_left = 10
	input_bg.content_margin_right = 10
	input_bg.content_margin_top = 6
	input_bg.content_margin_bottom = 6

	var input_focus := input_bg.duplicate()
	input_focus.border_color = COL_ACCENT

	t.set_stylebox("normal", "LineEdit", input_bg)
	t.set_stylebox("focus", "LineEdit", input_focus)
	t.set_stylebox("normal", "OptionButton", input_bg)
	t.set_stylebox("hover", "OptionButton", input_focus)
	t.set_stylebox("pressed", "OptionButton", input_focus)
	t.set_stylebox("focus", "OptionButton", input_focus)

	# Styled HSlider
	var sl_bg := StyleBoxFlat.new()
	sl_bg.bg_color = Color(0.14, 0.18, 0.26, 0.95)
	sl_bg.set_corner_radius_all(3)
	sl_bg.content_margin_top = 3
	sl_bg.content_margin_bottom = 3

	var sl_fill := StyleBoxFlat.new()
	sl_fill.bg_color = COL_ACCENT
	sl_fill.set_corner_radius_all(3)
	sl_fill.content_margin_top = 3
	sl_fill.content_margin_bottom = 3

	t.set_stylebox("slider", "HSlider", sl_bg)
	t.set_stylebox("grabber_area", "HSlider", sl_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)

	# Styled PopupMenu (for OptionButton dropdowns)
	var pop_bg := StyleBoxFlat.new()
	pop_bg.bg_color = COL_PANEL_SOLID
	pop_bg.border_color = COL_BORDER
	pop_bg.set_border_width_all(1)
	pop_bg.set_corner_radius_all(6)
	pop_bg.content_margin_top = 4
	pop_bg.content_margin_bottom = 4
	t.set_stylebox("panel", "PopupMenu", pop_bg)

	return t

func _make_btn(text: String, style_kind: String = "default") -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(0, 40)
	_style_btn(b, style_kind)
	return b

func _style_btn(b: Button, style_kind: String) -> void:
	var base_c := COL_BTN
	var hover_c := COL_BTN_HOVER
	var fg_c := Color(0.93, 0.96, 0.99)
	var border_c := Color(0.22, 0.28, 0.38, 0.45)

	match style_kind:
		"primary":
			base_c = COL_ACCENT
			hover_c = COL_ACCENT_HOVER
			fg_c = Color(0.04, 0.07, 0.11)
			border_c = COL_ACCENT_HOVER
		"danger":
			base_c = Color(0.24, 0.10, 0.12, 0.92)
			hover_c = COL_DANGER
			fg_c = Color(0.98, 0.72, 0.74)
			border_c = Color(0.62, 0.22, 0.24, 0.80)
		"danger_solid":
			base_c = COL_DANGER
			hover_c = COL_DANGER_HOVER
			fg_c = Color.WHITE
			border_c = COL_DANGER_HOVER
		"live":
			base_c = COL_LIVE
			hover_c = COL_LIVE.lightened(0.1)
			fg_c = Color(0.04, 0.08, 0.06)
			border_c = COL_LIVE

	var s_norm := StyleBoxFlat.new()
	s_norm.bg_color = base_c
	s_norm.border_color = border_c
	s_norm.set_border_width_all(1)
	s_norm.set_corner_radius_all(6)
	s_norm.content_margin_left = 12
	s_norm.content_margin_right = 12

	var s_hov := s_norm.duplicate()
	s_hov.bg_color = hover_c

	var s_dis := s_norm.duplicate()
	s_dis.bg_color = Color(0.10, 0.13, 0.18, 0.50)
	s_dis.border_color = Color(0.18, 0.22, 0.30, 0.35)

	b.add_theme_stylebox_override("normal", s_norm)
	b.add_theme_stylebox_override("hover", s_hov)
	b.add_theme_stylebox_override("pressed", s_hov)
	b.add_theme_stylebox_override("disabled", s_dis)
	b.add_theme_color_override("font_color", fg_c)
	b.add_theme_color_override("font_hover_color", Color.WHITE if style_kind == "danger" else fg_c)
	b.add_theme_color_override("font_disabled_color", Color(0.42, 0.48, 0.56))

func _style_tab_btn(b: Button, active: bool) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.13, 0.18, 0.26, 0.96) if active else Color(0.0, 0.0, 0.0, 0.0)
	if active:
		s.border_width_bottom = 2
		s.border_color = COL_ACCENT
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", s)
	b.add_theme_stylebox_override("pressed", s)
	b.add_theme_color_override("font_color", Color.WHITE if active else COL_TEXT_MUTED)
	b.add_theme_color_override("font_hover_color", Color.WHITE)

func _make_toggle_btn(initial: bool) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = initial
	b.custom_minimum_size = Vector2(64, 28)
	_set_toggle_visual(b, initial)
	return b

func _set_toggle_visual(b: Button, on: bool) -> void:
	b.set_pressed_no_signal(on)
	b.text = "ON" if on else "OFF"
	var s := StyleBoxFlat.new()
	s.bg_color = COL_ACCENT if on else Color(0.08, 0.11, 0.16, 0.95)
	s.border_color = COL_ACCENT_HOVER if on else Color(0.32, 0.40, 0.52, 0.95)
	s.set_border_width_all(1)
	s.set_corner_radius_all(5)
	var s_hov := s.duplicate()
	s_hov.bg_color = COL_ACCENT_HOVER if on else Color(0.13, 0.17, 0.24, 0.98)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", s_hov)
	b.add_theme_stylebox_override("pressed", s)
	b.add_theme_color_override("font_color", Color(0.04, 0.07, 0.11) if on else COL_TEXT_MUTED)
	b.add_theme_color_override("font_hover_color", Color(0.04, 0.07, 0.11) if on else Color.WHITE)

func _make_scroll_with_padding() -> Array:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_bottom", 18)
	scroll.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	pad.add_child(vbox)
	return [scroll, vbox]

func _make_grid_row(parent: VBoxContainer, title_text: String, subtitle_text: String = "", rule_key: String = "") -> HBoxContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, ROW_MIN_H)
	var s := StyleBoxFlat.new()
	s.bg_color = COL_ROW_BG
	s.set_corner_radius_all(6)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 7
	s.content_margin_bottom = 7
	card.add_theme_stylebox_override("panel", s)
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 1)
	row.add_child(left)

	var t := Label.new()
	t.text = title_text
	t.add_theme_font_size_override("font_size", 14)
	t.add_theme_color_override("font_color", Color.WHITE)
	left.add_child(t)

	if not rule_key.is_empty():
		rule_title_labels[rule_key] = {"label": t, "base": title_text}

	if not subtitle_text.is_empty():
		var sub := Label.new()
		sub.text = subtitle_text
		sub.add_theme_font_size_override("font_size", 11)
		sub.add_theme_color_override("font_color", COL_TEXT_MUTED)
		left.add_child(sub)

	var right_slot := HBoxContainer.new()
	right_slot.custom_minimum_size = Vector2(CONTROL_COL_W, 0)
	right_slot.alignment = BoxContainer.ALIGNMENT_END
	right_slot.add_theme_constant_override("separation", 8)
	row.add_child(right_slot)
	return right_slot

func _add_grid_slider(slot: HBoxContainer, min_v: float, max_v: float, step_v: float, init_v: float) -> Array:
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = init_v
	sl.custom_minimum_size = Vector2(CONTROL_COL_W - 56, 24)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.add_child(sl)

	var vl := Label.new()
	vl.custom_minimum_size = Vector2(48, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.add_theme_font_size_override("font_size", 13)
	vl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.96))
	slot.add_child(vl)
	return [sl, vl]

func _make_chip_label(text: String, bg: Color, fg: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", fg)
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(4)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	lbl.add_theme_stylebox_override("normal", s)
	return lbl

# --- Main Menu UI ---

func _build_menu_ui() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 10
	add_child(menu_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = _build_ui_theme()
	menu_layer.add_child(root)

	var scrim := ColorRect.new()
	scrim.color = Color(0.03, 0.05, 0.09, 0.28)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(scrim)

	var left_anchor := CenterContainer.new()
	left_anchor.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_anchor.offset_left = 64
	left_anchor.offset_right = 448
	root.add_child(left_anchor)

	left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(384, 0)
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
	sub.text = "ARENA FPS"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", COL_ACCENT)
	main_view.add_child(sub)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 10)
	main_view.add_child(sp)

	var btn_play := _make_btn("PLAY", "primary")
	btn_play.custom_minimum_size = Vector2(0, 44)
	btn_play.pressed.connect(_on_quick_match_pressed)
	main_view.add_child(btn_play)

	var btn_custom := _make_btn("CUSTOM GAME")
	btn_custom.custom_minimum_size = Vector2(0, 44)
	btn_custom.pressed.connect(_on_custom_game_pressed)
	main_view.add_child(btn_custom)

	var room_row := HBoxContainer.new()
	room_row.add_theme_constant_override("separation", 8)
	main_view.add_child(room_row)

	room_code_input = LineEdit.new()
	room_code_input.placeholder_text = "Invite code"
	room_code_input.max_length = 4
	room_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_row.add_child(room_code_input)

	join_room_btn = _make_btn("JOIN")
	join_room_btn.custom_minimum_size = Vector2(96, 38)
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

	var btn_settings := _make_btn("SETTINGS")
	btn_settings.pressed.connect(_open_settings)
	main_view.add_child(btn_settings)

	var btn_quit := _make_btn("QUIT", "danger")
	btn_quit.pressed.connect(func(): get_tree().quit())
	main_view.add_child(btn_quit)

	status_label = Label.new()
	status_label.text = ""
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", COL_WARN)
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
	sp.custom_minimum_size = Vector2(0, 10)
	pause_view.add_child(sp)

	var btn_res := _make_btn("RESUME", "primary")
	btn_res.pressed.connect(_resume_match)
	pause_view.add_child(btn_res)

	var btn_set := _make_btn("SETTINGS")
	btn_set.pressed.connect(_open_settings)
	pause_view.add_child(btn_set)

	var btn_leave := _make_btn("LEAVE MATCH", "danger")
	btn_leave.pressed.connect(_leave_match_to_menu)
	pause_view.add_child(btn_leave)

	var btn_quit := _make_btn("QUIT TO DESKTOP", "danger")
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

	var btn_cancel := _make_btn("CANCEL", "danger")
	btn_cancel.pressed.connect(func():
		is_searching_quick_match = false
		NetworkManager.disconnect_network()
		current_room_code = ""
		status_label.text = ""
		DiscordRPC.set_in_menu()
		_show_left_view(main_view)
	)
	queue_view.add_child(btn_cancel)

# --- Unified Custom Game Lobby ---

func _build_custom_lobby_panel(root: Control) -> void:
	custom_lobby_panel = PanelContainer.new()
	custom_lobby_panel.set_anchors_preset(Control.PRESET_CENTER)
	custom_lobby_panel.offset_left = -490
	custom_lobby_panel.offset_right = 490
	custom_lobby_panel.offset_top = -315
	custom_lobby_panel.offset_bottom = 315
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

	# Top Bar: Title + Status Chip (LOCAL gray / LIVE green) + Invite Code + Host/Copy button
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(hdr)

	var title := Label.new()
	title.text = "CUSTOM GAME"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color.WHITE)
	hdr.add_child(title)

	lobby_status_chip = _make_chip_label("LOCAL", COL_MUTED_CHIP, COL_TEXT_MUTED)
	hdr.add_child(lobby_status_chip)

	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hdr_sp)

	lobby_code_badge = Label.new()
	lobby_code_badge.text = ""
	lobby_code_badge.add_theme_font_size_override("font_size", 18)
	lobby_code_badge.add_theme_color_override("font_color", Color.WHITE)
	lobby_code_badge.visible = false
	hdr.add_child(lobby_code_badge)

	lobby_host_invite_btn = _make_btn("HOST ONLINE", "primary")
	lobby_host_invite_btn.custom_minimum_size = Vector2(148, 34)
	lobby_host_invite_btn.pressed.connect(_on_host_or_copy_pressed)
	hdr.add_child(lobby_host_invite_btn)

	# Body: Left Actionable Roster (340px) | Right Presets + Summary + Inline Segmented Rule Tabs
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)

	# --- LEFT COLUMN: ACTIONABLE ROSTER ---
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(348, 0)
	left_col.add_theme_constant_override("separation", 8)
	body.add_child(left_col)

	var roster_hdr := HBoxContainer.new()
	left_col.add_child(roster_hdr)
	var roster_title := Label.new()
	roster_title.text = "PLAYERS"
	roster_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_title.add_theme_font_size_override("font_size", 12)
	roster_title.add_theme_color_override("font_color", COL_TEXT_MUTED)
	roster_hdr.add_child(roster_title)

	lobby_player_count_lbl = Label.new()
	lobby_player_count_lbl.text = "2 / 2"
	lobby_player_count_lbl.add_theme_font_size_override("font_size", 12)
	lobby_player_count_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	roster_hdr.add_child(lobby_player_count_lbl)

	var roster_scroll_pair := _make_scroll_with_padding()
	var roster_scroll: ScrollContainer = roster_scroll_pair[0]
	lobby_roster_container = roster_scroll_pair[1]
	left_col.add_child(roster_scroll)

	# Roster Action Footer: + Add Bot & Backfill stepper
	var bot_bar := HBoxContainer.new()
	bot_bar.add_theme_constant_override("separation", 8)
	left_col.add_child(bot_bar)

	lobby_add_bot_btn = _make_btn("+ ADD BOT")
	lobby_add_bot_btn.custom_minimum_size = Vector2(0, 34)
	lobby_add_bot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_add_bot_btn.pressed.connect(_on_add_bot_pressed)
	bot_bar.add_child(lobby_add_bot_btn)

	var bf_box := HBoxContainer.new()
	bf_box.add_theme_constant_override("separation", 4)
	bf_box.alignment = BoxContainer.ALIGNMENT_CENTER
	bot_bar.add_child(bf_box)

	var bf_txt := Label.new()
	bf_txt.text = "BOTS"
	bf_txt.add_theme_font_size_override("font_size", 11)
	bf_txt.add_theme_color_override("font_color", COL_TEXT_MUTED)
	bf_box.add_child(bf_txt)

	lobby_backfill_minus = _make_btn("-")
	lobby_backfill_minus.custom_minimum_size = Vector2(30, 34)
	lobby_backfill_minus.pressed.connect(func(): _adjust_bot_count(-1))
	bf_box.add_child(lobby_backfill_minus)

	lobby_backfill_lbl = Label.new()
	lobby_backfill_lbl.text = "1"
	lobby_backfill_lbl.custom_minimum_size = Vector2(24, 0)
	lobby_backfill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_backfill_lbl.add_theme_font_size_override("font_size", 13)
	bf_box.add_child(lobby_backfill_lbl)

	lobby_backfill_plus = _make_btn("+")
	lobby_backfill_plus.custom_minimum_size = Vector2(30, 34)
	lobby_backfill_plus.pressed.connect(func(): _adjust_bot_count(1))
	bf_box.add_child(lobby_backfill_plus)

	# --- RIGHT COLUMN: PRESETS + RULE SUMMARY + INLINE SEGMENTED TABS ---
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 10)
	body.add_child(right_col)

	var preset_grid := GridContainer.new()
	preset_grid.columns = 3
	preset_grid.add_theme_constant_override("h_separation", 8)
	preset_grid.add_theme_constant_override("v_separation", 6)
	right_col.add_child(preset_grid)

	lobby_preset_buttons.clear()
	for pid in GameModeConfigScript.get_all_preset_ids():
		var pb := _make_btn(GameModeConfigScript.get_preset_label(pid))
		pb.custom_minimum_size = Vector2(0, 34)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(_on_lobby_preset_selected.bind(pid))
		preset_grid.add_child(pb)
		lobby_preset_buttons[pid] = pb

	# Live Rule Summary Card
	var sum_card := PanelContainer.new()
	var sum_s := StyleBoxFlat.new()
	sum_s.bg_color = COL_CARD_BG
	sum_s.border_color = COL_BORDER
	sum_s.set_border_width_all(1)
	sum_s.set_corner_radius_all(6)
	sum_s.content_margin_left = 12
	sum_s.content_margin_right = 12
	sum_s.content_margin_top = 8
	sum_s.content_margin_bottom = 8
	sum_card.add_theme_stylebox_override("panel", sum_s)
	right_col.add_child(sum_card)

	var sum_v := VBoxContainer.new()
	sum_v.add_theme_constant_override("separation", 3)
	sum_card.add_child(sum_v)

	lobby_summary_lbl = Label.new()
	lobby_summary_lbl.text = ""
	lobby_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lobby_summary_lbl.add_theme_font_size_override("font_size", 12)
	lobby_summary_lbl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.97))
	sum_v.add_child(lobby_summary_lbl)

	lobby_warning_lbl = Label.new()
	lobby_warning_lbl.text = ""
	lobby_warning_lbl.visible = false
	lobby_warning_lbl.add_theme_font_size_override("font_size", 11)
	lobby_warning_lbl.add_theme_color_override("font_color", COL_WARN)
	sum_v.add_child(lobby_warning_lbl)

	# Segmented Rule Tab Bar + Reset to Preset
	var rtab_bar := HBoxContainer.new()
	rtab_bar.add_theme_constant_override("separation", 4)
	right_col.add_child(rtab_bar)

	rule_tab_buttons.clear()
	rule_tab_pages.clear()
	var rtab_names := ["MATCH", "COMBAT", "WEAPONS", "PHYSICS"]
	for i in range(rtab_names.size()):
		var tb := Button.new()
		tb.text = rtab_names[i]
		tb.pressed.connect(_select_rule_tab.bind(i))
		rtab_bar.add_child(tb)
		rule_tab_buttons.append(tb)

	var rtab_sp := Control.new()
	rtab_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtab_bar.add_child(rtab_sp)

	var btn_reset_preset := _make_btn("RESET TO PRESET")
	btn_reset_preset.custom_minimum_size = Vector2(138, 30)
	btn_reset_preset.add_theme_font_size_override("font_size", 11)
	btn_reset_preset.pressed.connect(_on_reset_to_preset_pressed)
	rtab_bar.add_child(btn_reset_preset)

	# Scrollable Rule Pages Holder (with bottom clip padding!)
	var rule_scroll_pair := _make_scroll_with_padding()
	var rule_scroll: ScrollContainer = rule_scroll_pair[0]
	var rule_holder: VBoxContainer = rule_scroll_pair[1]
	right_col.add_child(rule_scroll)

	for _i in range(rtab_names.size()):
		var page := VBoxContainer.new()
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 6)
		rule_holder.add_child(page)
		rule_tab_pages.append(page)

	_build_rule_tabs_content()

	# Footer: Leave/Back | Save/Load Preset | Start Match
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	outer.add_child(footer)

	lobby_leave_btn = _make_btn("BACK")
	lobby_leave_btn.custom_minimum_size = Vector2(130, 40)
	lobby_leave_btn.pressed.connect(_on_leave_lobby_pressed)
	footer.add_child(lobby_leave_btn)

	var btn_save_p := _make_btn("SAVE PRESET")
	btn_save_p.custom_minimum_size = Vector2(116, 40)
	btn_save_p.pressed.connect(func():
		GameModeConfigScript.save_custom_preset("My Custom Mode", lobby_config)
		cs_preset_io_lbl.text = "Saved preset."
	)
	footer.add_child(btn_save_p)

	var btn_load_p := _make_btn("LOAD PRESET")
	btn_load_p.custom_minimum_size = Vector2(116, 40)
	btn_load_p.pressed.connect(func():
		var saved: Dictionary = GameModeConfigScript.load_all_custom_presets()
		if saved.has("My Custom Mode"):
			lobby_config = GameModeConfigScript.from_dict(saved["My Custom Mode"])
			arena.load_map(lobby_config.map_id)
			_push_lobby_config()
			cs_preset_io_lbl.text = "Loaded preset."
		else:
			cs_preset_io_lbl.text = "No saved preset."
	)
	footer.add_child(btn_load_p)

	cs_preset_io_lbl = Label.new()
	cs_preset_io_lbl.text = ""
	cs_preset_io_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cs_preset_io_lbl.add_theme_font_size_override("font_size", 12)
	cs_preset_io_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	footer.add_child(cs_preset_io_lbl)

	lobby_start_btn = _make_btn("START MATCH", "primary")
	lobby_start_btn.custom_minimum_size = Vector2(188, 40)
	lobby_start_btn.pressed.connect(_on_lobby_start_pressed)
	footer.add_child(lobby_start_btn)

func _build_rule_tabs_content() -> void:
	# --- TAB 0: MATCH ---
	var p_match := rule_tab_pages[0]

	var s_map := _make_grid_row(p_match, "Map Slice", "Orbital Depot region sealed by laser gates", "map_id")
	cs_map_opt = OptionButton.new()
	for sid in OrbitalDepotScript.SLICE_IDS:
		cs_map_opt.add_item(OrbitalDepotScript.get_slice_label(sid))
	cs_map_opt.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	cs_map_opt.item_selected.connect(func(idx: int):
		if lobby_syncing_ui: return
		lobby_config.map_id = OrbitalDepotScript.SLICE_IDS[idx]
		var total_p := _get_lobby_player_count()
		arena.load_map(lobby_config.map_id, total_p)
		_push_lobby_config()
	)
	s_map.add_child(cs_map_opt)

	var s_tm := _make_grid_row(p_match, "Team Mode", "Two teams or Free-For-All", "team_mode")
	cs_team_mode = OptionButton.new()
	cs_team_mode.add_item("2 Teams")
	cs_team_mode.add_item("Free-For-All")
	cs_team_mode.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	cs_team_mode.item_selected.connect(func(i: int):
		if lobby_syncing_ui: return
		lobby_config.team_mode = "ffa" if i == 1 else "2_team"
		_push_lobby_config()
	)
	s_tm.add_child(cs_team_mode)

	var s_fl := _make_grid_row(p_match, "Match Flow", "Round elimination or Respawn", "flow_type")
	cs_flow_type = OptionButton.new()
	cs_flow_type.add_item("Round-Based")
	cs_flow_type.add_item("Respawn")
	cs_flow_type.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	cs_flow_type.item_selected.connect(func(i: int):
		if lobby_syncing_ui: return
		lobby_config.flow_type = "respawn" if i == 1 else "round"
		_push_lobby_config()
	)
	s_fl.add_child(cs_flow_type)

	var s_sc := _make_grid_row(p_match, "Score Limit", "Rounds, kills, or hill seconds to win", "score_limit")
	var sc_pair := _add_grid_slider(s_sc, 3, 150, 1, 7)
	cs_score_slider = sc_pair[0]; cs_score_val = sc_pair[1]
	cs_score_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.score_limit = int(v)
		_push_lobby_config()
	)

	var s_tl := _make_grid_row(p_match, "Time Limit", "Round timer or total match duration", "time_limit_s")
	var tl_pair := _add_grid_slider(s_tl, 30, 900, 15, 60)
	cs_time_slider = tl_pair[0]; cs_time_val = tl_pair[1]
	cs_time_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.time_limit_s = v
		_push_lobby_config()
	)

	var s_mp := _make_grid_row(p_match, "Max Players", "Lobby capacity (2 to 12)", "max_players")
	cs_maxp_row = s_mp.get_parent().get_parent()
	var mp_pair := _add_grid_slider(s_mp, 2, 12, 1, 8)
	cs_maxp_slider = mp_pair[0]; cs_maxp_val = mp_pair[1]
	cs_maxp_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.max_players = int(v)
		_push_lobby_config()
	)

	# --- TAB 1: COMBAT ---
	var p_combat := rule_tab_pages[1]

	var s_sh := _make_grid_row(p_combat, "Max Shield", "Set to 0 for Instagib", "max_shield")
	var sh_pair := _add_grid_slider(s_sh, 0, 200, 25, 100)
	cs_shield_slider = sh_pair[0]; cs_shield_val = sh_pair[1]
	cs_shield_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.max_shield = v
		_push_lobby_config()
	)

	var s_hp := _make_grid_row(p_combat, "Max Health", "Base health beneath shields", "max_health")
	var hp_pair := _add_grid_slider(s_hp, 25, 200, 25, 50)
	cs_health_slider = hp_pair[0]; cs_health_val = hp_pair[1]
	cs_health_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.max_health = v
		_push_lobby_config()
	)

	var s_rg := _make_grid_row(p_combat, "Shield Regen Delay", "Seconds out of combat before recharge", "shield_regen_delay")
	var rg_pair := _add_grid_slider(s_rg, 1.0, 8.0, 0.5, 4.0)
	cs_regen_slider = rg_pair[0]; cs_regen_val = rg_pair[1]
	cs_regen_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.shield_regen_delay = v
		_push_lobby_config()
	)

	var s_dm := _make_grid_row(p_combat, "Damage Multiplier", "Global weapon damage scale", "damage_mult")
	var dm_pair := _add_grid_slider(s_dm, 0.5, 3.0, 0.1, 1.0)
	cs_dmg_slider = dm_pair[0]; cs_dmg_val = dm_pair[1]
	cs_dmg_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.damage_mult = v
		_push_lobby_config()
	)

	var s_hs := _make_grid_row(p_combat, "Headshot Multiplier", "Extra headshot lethality scale", "headshot_mult")
	var hs_pair := _add_grid_slider(s_hs, 1.0, 2.5, 0.1, 1.0)
	cs_hs_slider = hs_pair[0]; cs_hs_val = hs_pair[1]
	cs_hs_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.headshot_mult = v
		_push_lobby_config()
	)

	var s_ff := _make_grid_row(p_combat, "Friendly Fire", "Allow damaging teammates", "friendly_fire")
	cs_ff_btn = _make_toggle_btn(false)
	cs_ff_btn.toggled.connect(func(on: bool):
		if lobby_syncing_ui: return
		lobby_config.friendly_fire = on
		_push_lobby_config()
	)
	s_ff.add_child(cs_ff_btn)

	# --- TAB 2: WEAPONS ---
	var p_wep := rule_tab_pages[2]

	var s_wm := _make_grid_row(p_wep, "Weapon Rules", "Rotation, random, ladder, or locked", "weapon_mode")
	cs_wep_mode = OptionButton.new()
	for lbl in ["Shared Rotation", "Random Respawn", "Gun Game Ladder", "Locked Weapon"]:
		cs_wep_mode.add_item(lbl)
	cs_wep_mode.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	cs_wep_mode.item_selected.connect(func(i: int):
		if lobby_syncing_ui: return
		var modes := ["shared_rotation", "random_respawn", "gun_game_ladder", "locked"]
		lobby_config.weapon_mode = modes[i]
		_push_lobby_config()
	)
	s_wm.add_child(cs_wep_mode)

	var s_lw := _make_grid_row(p_wep, "Locked Weapon", "Active when Weapon Rules is Locked", "locked_weapon_id")
	cs_locked_wep = OptionButton.new()
	for wid in WeaponCatalog.ROTATION_ORDER:
		cs_locked_wep.add_item(str(WeaponCatalog.get_weapon(wid)["short_name"]))
	cs_locked_wep.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	cs_locked_wep.item_selected.connect(func(i: int):
		if lobby_syncing_ui: return
		lobby_config.locked_weapon_id = WeaponCatalog.ROTATION_ORDER[i]
		_push_lobby_config()
	)
	s_lw.add_child(cs_locked_wep)

	var s_ia := _make_grid_row(p_wep, "Infinite Ammo", "No reloading required", "infinite_ammo")
	cs_inf_ammo_btn = _make_toggle_btn(false)
	cs_inf_ammo_btn.toggled.connect(func(on: bool):
		if lobby_syncing_ui: return
		lobby_config.infinite_ammo = on
		_push_lobby_config()
	)
	s_ia.add_child(cs_inf_ammo_btn)

	# --- TAB 3: PHYSICS ---
	var p_phys := rule_tab_pages[3]

	var s_spd := _make_grid_row(p_phys, "Move Speed", "Scales walk, sprint, and slide speed", "move_speed_mult")
	var spd_pair := _add_grid_slider(s_spd, 0.7, 1.6, 0.05, 1.0)
	cs_speed_slider = spd_pair[0]; cs_speed_val = spd_pair[1]
	cs_speed_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.move_speed_mult = v
		_push_lobby_config()
	)

	var s_jmp := _make_grid_row(p_phys, "Jump Height", "Scales vertical jump impulse", "jump_mult")
	var jmp_pair := _add_grid_slider(s_jmp, 0.6, 1.8, 0.05, 1.0)
	cs_jump_slider = jmp_pair[0]; cs_jump_val = jmp_pair[1]
	cs_jump_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.jump_mult = v
		_push_lobby_config()
	)

	var s_grv := _make_grid_row(p_phys, "Gravity", "Lower for low-gravity arena play", "gravity_mult")
	var grv_pair := _add_grid_slider(s_grv, 0.4, 1.6, 0.05, 1.0)
	cs_grav_slider = grv_pair[0]; cs_grav_val = grv_pair[1]
	cs_grav_slider.value_changed.connect(func(v: float):
		if lobby_syncing_ui: return
		lobby_config.gravity_mult = v
		_push_lobby_config()
	)

	var s_sl := _make_grid_row(p_phys, "Sprint Slide", "Enable momentum crouch-sliding", "slide_enabled")
	cs_slide_btn = _make_toggle_btn(true)
	cs_slide_btn.toggled.connect(func(on: bool):
		if lobby_syncing_ui: return
		lobby_config.slide_enabled = on
		_push_lobby_config()
	)
	s_sl.add_child(cs_slide_btn)

# --- Lobby Roster & Preset Logic ---

func _ensure_default_bot_roster(target_count: int) -> void:
	var roster: Array = lobby_config.bot_roster
	while roster.size() > target_count:
		roster.pop_back()
	while roster.size() < target_count:
		var idx := roster.size()
		var team := _pick_next_bot_team(roster)
		roster.append({"name": "Bot %d" % (idx + 1), "team": team, "difficulty": 1})
	lobby_config.bot_roster = roster
	lobby_config.bot_fill_count = roster.size()

func _pick_next_bot_team(roster: Array) -> int:
	var count_a := 0
	var count_b := 0
	if is_lobby_online:
		for m in NetworkManager.current_room.get("members", []):
			if int(m.get("team", 0)) == 0: count_a += 1
			else: count_b += 1
	else:
		if local_player_team == 0: count_a += 1
		else: count_b += 1
	for b in roster:
		if int(b.get("team", 1)) == 0: count_a += 1
		else: count_b += 1
	return 0 if count_a < count_b else 1

func _on_add_bot_pressed() -> void:
	_adjust_bot_count(1)

func _adjust_bot_count(delta_n: int) -> void:
	if is_lobby_online and not NetworkManager.is_room_host():
		return
	var humans: int = NetworkManager.current_room.get("members", []).size() if is_lobby_online else 1
	var max_bots := maxi(0, lobby_config.max_players - humans)
	var cur: int = lobby_config.bot_roster.size()
	var next_n := clampi(cur + delta_n, 0, max_bots)
	if next_n == cur:
		return
	_ensure_default_bot_roster(next_n)
	_push_lobby_config()

func _on_bot_toggle_team(bot_idx: int) -> void:
	if is_lobby_online and not NetworkManager.is_room_host():
		return
	if bot_idx >= 0 and bot_idx < lobby_config.bot_roster.size():
		lobby_config.bot_roster[bot_idx]["team"] = 1 - int(lobby_config.bot_roster[bot_idx]["team"])
		_push_lobby_config()

func _on_bot_cycle_diff(bot_idx: int) -> void:
	if is_lobby_online and not NetworkManager.is_room_host():
		return
	if bot_idx >= 0 and bot_idx < lobby_config.bot_roster.size():
		lobby_config.bot_roster[bot_idx]["difficulty"] = (int(lobby_config.bot_roster[bot_idx]["difficulty"]) + 1) % 3
		_push_lobby_config()

func _on_bot_remove(bot_idx: int) -> void:
	if is_lobby_online and not NetworkManager.is_room_host():
		return
	if bot_idx >= 0 and bot_idx < lobby_config.bot_roster.size():
		lobby_config.bot_roster.remove_at(bot_idx)
		for i in range(lobby_config.bot_roster.size()):
			lobby_config.bot_roster[i]["name"] = "Bot %d" % (i + 1)
		lobby_config.bot_fill_count = lobby_config.bot_roster.size()
		_push_lobby_config()

func _on_lobby_preset_selected(preset_id: String) -> void:
	if is_lobby_online and not NetworkManager.is_room_host():
		return
	base_preset_id = preset_id
	var prev_bots: Array = lobby_config.bot_roster.duplicate(true)
	lobby_config = GameModeConfigScript.get_preset(preset_id)
	var humans: int = NetworkManager.current_room.get("members", []).size() if is_lobby_online else 1
	var default_bots := 1 if preset_id == "duel_1v1" else 5
	var desired := prev_bots.size() if not is_lobby_online and prev_bots.size() > 0 else (0 if is_lobby_online else default_bots)
	if preset_id == "duel_1v1" and not is_lobby_online:
		desired = 1
	elif preset_id != "duel_1v1" and not is_lobby_online and desired < 3:
		desired = 5
	desired = clampi(desired, 0, maxi(0, lobby_config.max_players - humans))
	lobby_config.bot_roster = prev_bots
	_ensure_default_bot_roster(desired)
	arena.load_map(lobby_config.map_id, humans + desired)
	_push_lobby_config()

func _get_lobby_player_count() -> int:
	var humans: int = NetworkManager.current_room.get("members", []).size() if is_lobby_online else 1
	return humans + lobby_config.bot_roster.size()

func _on_reset_to_preset_pressed() -> void:
	if is_lobby_online and not NetworkManager.is_room_host():
		return
	var saved_bots: Array = lobby_config.bot_roster.duplicate(true)
	lobby_config = GameModeConfigScript.get_preset(base_preset_id)
	var humans: int = NetworkManager.current_room.get("members", []).size() if is_lobby_online else 1
	lobby_config.bot_roster = saved_bots
	_ensure_default_bot_roster(clampi(saved_bots.size(), 0, maxi(0, lobby_config.max_players - humans)))
	arena.load_map(lobby_config.map_id, _get_lobby_player_count())
	_push_lobby_config()

func _on_host_or_copy_pressed() -> void:
	if is_lobby_online:
		if not current_room_code.is_empty():
			DisplayServer.clipboard_set(current_room_code)
			lobby_host_invite_btn.text = "COPIED"
	else:
		_on_create_room_pressed()

func _push_lobby_config() -> void:
	if is_lobby_online and NetworkManager.is_room_host():
		NetworkManager.request_update_room_config(lobby_config.to_dict())
	_refresh_lobby_ui()

func _update_modified_markers() -> void:
	var def_cfg = GameModeConfigScript.get_preset(base_preset_id)
	var checks := {
		"map_id": lobby_config.map_id != def_cfg.map_id,
		"team_mode": lobby_config.team_mode != def_cfg.team_mode,
		"flow_type": lobby_config.flow_type != def_cfg.flow_type,
		"score_limit": lobby_config.score_limit != def_cfg.score_limit,
		"time_limit_s": absf(lobby_config.time_limit_s - def_cfg.time_limit_s) > 0.1,
		"max_players": lobby_config.max_players != def_cfg.max_players,
		"max_shield": absf(lobby_config.max_shield - def_cfg.max_shield) > 0.1,
		"max_health": absf(lobby_config.max_health - def_cfg.max_health) > 0.1,
		"shield_regen_delay": absf(lobby_config.shield_regen_delay - def_cfg.shield_regen_delay) > 0.05,
		"damage_mult": absf(lobby_config.damage_mult - def_cfg.damage_mult) > 0.01,
		"headshot_mult": absf(lobby_config.headshot_mult - def_cfg.headshot_mult) > 0.01,
		"friendly_fire": lobby_config.friendly_fire != def_cfg.friendly_fire,
		"weapon_mode": lobby_config.weapon_mode != def_cfg.weapon_mode,
		"locked_weapon_id": lobby_config.locked_weapon_id != def_cfg.locked_weapon_id,
		"infinite_ammo": lobby_config.infinite_ammo != def_cfg.infinite_ammo,
		"move_speed_mult": absf(lobby_config.move_speed_mult - def_cfg.move_speed_mult) > 0.01,
		"jump_mult": absf(lobby_config.jump_mult - def_cfg.jump_mult) > 0.01,
		"gravity_mult": absf(lobby_config.gravity_mult - def_cfg.gravity_mult) > 0.01,
		"slide_enabled": lobby_config.slide_enabled != def_cfg.slide_enabled
	}
	for k in rule_title_labels.keys():
		var info: Dictionary = rule_title_labels[k]
		var lbl: Label = info["label"]
		var base_txt: String = info["base"]
		var dirty: bool = bool(checks.get(k, false))
		lbl.text = ("• " + base_txt) if dirty else base_txt
		lbl.add_theme_color_override("font_color", COL_ACCENT if dirty else Color.WHITE)

func _refresh_lobby_ui() -> void:
	lobby_syncing_ui = true
	var can_edit := (not is_lobby_online) or NetworkManager.is_room_host()

	# Top bar status chip & invite control
	if is_lobby_online:
		lobby_status_chip.text = "LIVE"
		var ls: StyleBoxFlat = lobby_status_chip.get_theme_stylebox("normal").duplicate()
		ls.bg_color = COL_LIVE
		lobby_status_chip.add_theme_stylebox_override("normal", ls)
		lobby_status_chip.add_theme_color_override("font_color", Color(0.04, 0.08, 0.05))
		lobby_code_badge.text = "CODE  %s" % current_room_code
		lobby_code_badge.visible = not current_room_code.is_empty()
		lobby_host_invite_btn.text = "COPY INVITE"
		lobby_leave_btn.text = "LEAVE ROOM"
		_style_btn(lobby_leave_btn, "danger")
	else:
		lobby_status_chip.text = "LOCAL"
		var ls: StyleBoxFlat = lobby_status_chip.get_theme_stylebox("normal").duplicate()
		ls.bg_color = COL_MUTED_CHIP
		lobby_status_chip.add_theme_stylebox_override("normal", ls)
		lobby_status_chip.add_theme_color_override("font_color", COL_TEXT_MUTED)
		lobby_code_badge.visible = false
		lobby_host_invite_btn.text = "HOST ONLINE"
		lobby_leave_btn.text = "BACK"
		_style_btn(lobby_leave_btn, "default")

	# Preset highlight
	for pid in lobby_preset_buttons.keys():
		var pb: Button = lobby_preset_buttons[pid]
		_style_btn(pb, "primary" if pid == base_preset_id else "default")
		pb.disabled = not can_edit

	# Sync rule controls
	var slice_idx := OrbitalDepotScript.SLICE_IDS.find(lobby_config.map_id)
	cs_map_opt.selected = slice_idx if slice_idx >= 0 else 0
	cs_map_opt.disabled = not can_edit
	cs_team_mode.selected = 1 if lobby_config.team_mode == "ffa" else 0
	cs_team_mode.disabled = not can_edit
	cs_flow_type.selected = 1 if lobby_config.flow_type == "respawn" else 0
	cs_flow_type.disabled = not can_edit
	cs_score_slider.value = lobby_config.score_limit
	cs_score_slider.editable = can_edit
	cs_score_val.text = str(lobby_config.score_limit)
	cs_time_slider.value = lobby_config.time_limit_s
	cs_time_slider.editable = can_edit
	var t_sec := int(lobby_config.time_limit_s)
	cs_time_val.text = "%d:%02d" % [t_sec / 60, t_sec % 60]
	cs_maxp_row.visible = is_lobby_online
	cs_maxp_slider.value = lobby_config.max_players
	cs_maxp_slider.editable = can_edit
	cs_maxp_val.text = str(lobby_config.max_players)

	cs_shield_slider.value = lobby_config.max_shield
	cs_shield_slider.editable = can_edit
	cs_shield_val.text = str(int(lobby_config.max_shield))
	cs_health_slider.value = lobby_config.max_health
	cs_health_slider.editable = can_edit
	cs_health_val.text = str(int(lobby_config.max_health))
	cs_regen_slider.value = lobby_config.shield_regen_delay
	cs_regen_slider.editable = can_edit
	cs_regen_val.text = "%.1fs" % lobby_config.shield_regen_delay
	cs_dmg_slider.value = lobby_config.damage_mult
	cs_dmg_slider.editable = can_edit
	cs_dmg_val.text = "%.1fx" % lobby_config.damage_mult
	cs_hs_slider.value = lobby_config.headshot_mult
	cs_hs_slider.editable = can_edit
	cs_hs_val.text = "%.1fx" % lobby_config.headshot_mult
	_set_toggle_visual(cs_ff_btn, lobby_config.friendly_fire)
	cs_ff_btn.disabled = not can_edit

	var wm_list := ["shared_rotation", "random_respawn", "gun_game_ladder", "locked"]
	cs_wep_mode.selected = maxi(0, wm_list.find(lobby_config.weapon_mode))
	cs_wep_mode.disabled = not can_edit
	cs_locked_wep.selected = maxi(0, WeaponCatalog.ROTATION_ORDER.find(lobby_config.locked_weapon_id))
	cs_locked_wep.disabled = not can_edit
	_set_toggle_visual(cs_inf_ammo_btn, lobby_config.infinite_ammo)
	cs_inf_ammo_btn.disabled = not can_edit

	cs_speed_slider.value = lobby_config.move_speed_mult
	cs_speed_slider.editable = can_edit
	cs_speed_val.text = "%.2fx" % lobby_config.move_speed_mult
	cs_jump_slider.value = lobby_config.jump_mult
	cs_jump_slider.editable = can_edit
	cs_jump_val.text = "%.2fx" % lobby_config.jump_mult
	cs_grav_slider.value = lobby_config.gravity_mult
	cs_grav_slider.editable = can_edit
	cs_grav_val.text = "%.2fx" % lobby_config.gravity_mult
	_set_toggle_visual(cs_slide_btn, lobby_config.slide_enabled)
	cs_slide_btn.disabled = not can_edit

	_update_modified_markers()

	# Rebuild actionable roster
	var total_players := _rebuild_roster_ui(can_edit)

	# Live Rule Summary Card & mismatch warning
	var resolved_slice: String = OrbitalDepotScript.resolve_slice_id(lobby_config.map_id, total_players)
	if arena and arena.active_slice_id != resolved_slice:
		arena.load_map(lobby_config.map_id, total_players)
	var map_lbl: String = OrbitalDepotScript.get_slice_label(resolved_slice).to_upper()
	var win_unit := "ROUNDS" if lobby_config.flow_type == "round" else ("SEC HILL" if lobby_config.koth_enabled else "KILLS")
	var flow_str := "ROUND" if lobby_config.flow_type == "round" else "RESPAWN %.1fs" % lobby_config.respawn_delay_s
	lobby_summary_lbl.text = "%s  ·  %s  ·  FIRST TO %d %s  ·  %s  ·  %d SHD / %d HP" % [
		GameModeConfigScript.get_preset_label(base_preset_id).to_upper(),
		map_lbl,
		lobby_config.score_limit,
		win_unit,
		flow_str,
		int(lobby_config.max_shield),
		int(lobby_config.max_health)
	]

	var warn := ""
	if total_players < 2:
		warn = "Add at least 1 bot or wait for a friend to start."
	elif base_preset_id == "duel_1v1" and total_players > 2:
		warn = "1v1 Duel is designed for 2 players (%d currently in lobby)." % total_players
	elif lobby_config.team_mode == "2_team":
		var counts := _count_teams()
		if counts[0] == 0 or counts[1] == 0:
			warn = "Both Blue and Orange teams need at least 1 player."
	lobby_warning_lbl.text = warn
	lobby_warning_lbl.visible = not warn.is_empty()

	lobby_start_btn.disabled = (not can_edit) or total_players < 2
	lobby_start_btn.text = "START MATCH" if can_edit else "WAITING FOR HOST"
	lobby_add_bot_btn.disabled = (not can_edit) or total_players >= lobby_config.max_players
	lobby_backfill_minus.disabled = (not can_edit) or lobby_config.bot_roster.size() <= 0
	lobby_backfill_plus.disabled = (not can_edit) or total_players >= lobby_config.max_players
	lobby_backfill_lbl.text = str(lobby_config.bot_roster.size())

	if is_lobby_online:
		DiscordRPC.set_private_lobby(current_room_code, lobby_config.preset_name, total_players, lobby_config.max_players)

	lobby_syncing_ui = false

func _count_teams() -> Array[int]:
	var ca := 0
	var cb := 0
	if is_lobby_online:
		for m in NetworkManager.current_room.get("members", []):
			if int(m.get("team", 0)) == 0: ca += 1
			else: cb += 1
	else:
		if local_player_team == 0: ca += 1
		else: cb += 1
	for b in lobby_config.bot_roster:
		if int(b.get("team", 1)) == 0: ca += 1
		else: cb += 1
	return [ca, cb]

func _rebuild_roster_ui(can_edit: bool) -> int:
	for c in lobby_roster_container.get_children():
		c.queue_free()

	var humans: Array = []
	if is_lobby_online:
		var host_id: int = int(NetworkManager.current_room.get("host_peer_id", -1))
		for m in NetworkManager.current_room.get("members", []):
			humans.append({
				"name": str(m.get("name", "Player")),
				"team": int(m.get("team", 0)),
				"is_host": int(m.get("peer_id", -1)) == host_id,
				"is_local": int(m.get("peer_id", -1)) == NetworkManager.local_peer_id
			})
	else:
		humans.append({
			"name": player_display_name,
			"team": local_player_team,
			"is_host": true,
			"is_local": true
		})

	var bots: Array = lobby_config.bot_roster
	var total := humans.size() + bots.size()
	lobby_player_count_lbl.text = "%d / %d" % [total, lobby_config.max_players]

	if lobby_config.team_mode == "2_team":
		var blue_col := VBoxContainer.new()
		blue_col.add_theme_constant_override("separation", 5)
		var blue_hdr := Label.new()
		blue_hdr.text = "BLUE TEAM"
		blue_hdr.add_theme_font_size_override("font_size", 11)
		blue_hdr.add_theme_color_override("font_color", COL_TEAM_A)
		blue_col.add_child(blue_hdr)

		var orange_col := VBoxContainer.new()
		orange_col.add_theme_constant_override("separation", 5)
		var orange_hdr := Label.new()
		orange_hdr.text = "ORANGE TEAM"
		orange_hdr.add_theme_font_size_override("font_size", 11)
		orange_hdr.add_theme_color_override("font_color", COL_TEAM_B)
		orange_col.add_child(orange_hdr)

		lobby_roster_container.add_child(blue_col)
		var div := Control.new()
		div.custom_minimum_size = Vector2(0, 6)
		lobby_roster_container.add_child(div)
		lobby_roster_container.add_child(orange_col)

		for h in humans:
			var target := blue_col if int(h["team"]) == 0 else orange_col
			target.add_child(_make_human_row(h, true))
		for i in range(bots.size()):
			var b: Dictionary = bots[i]
			var target := blue_col if int(b.get("team", 1)) == 0 else orange_col
			target.add_child(_make_bot_row(i, b, true, can_edit))
	else:
		for h in humans:
			lobby_roster_container.add_child(_make_human_row(h, false))
		for i in range(bots.size()):
			lobby_roster_container.add_child(_make_bot_row(i, bots[i], false, can_edit))

	return total

func _make_human_row(h: Dictionary, show_team_pill: bool) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.17, 0.25, 0.85) if bool(h["is_local"]) else COL_ROW_BG
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(row)

	if bool(h["is_host"]):
		row.add_child(_make_chip_label("HOST", Color(0.14, 0.34, 0.46), COL_ACCENT_HOVER))

	var n_lbl := Label.new()
	n_lbl.text = str(h["name"])
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_lbl.add_theme_font_size_override("font_size", 13)
	n_lbl.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(n_lbl)

	if show_team_pill:
		var t_idx: int = int(h["team"])
		var t_btn := Button.new()
		t_btn.text = "BLUE" if t_idx == 0 else "ORANGE"
		t_btn.custom_minimum_size = Vector2(64, 24)
		t_btn.add_theme_font_size_override("font_size", 11)
		_style_team_pill(t_btn, t_idx)
		t_btn.disabled = not bool(h["is_local"])
		t_btn.pressed.connect(_on_swap_team_pressed)
		row.add_child(t_btn)

	return card

func _make_bot_row(bot_idx: int, b: Dictionary, show_team_pill: bool, can_edit: bool) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_ROW_BG
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(row)

	var n_lbl := Label.new()
	n_lbl.text = str(b.get("name", "Bot"))
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_lbl.add_theme_font_size_override("font_size", 13)
	n_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	row.add_child(n_lbl)

	if show_team_pill:
		var t_idx: int = int(b.get("team", 1))
		var t_btn := Button.new()
		t_btn.text = "BLUE" if t_idx == 0 else "ORANGE"
		t_btn.custom_minimum_size = Vector2(60, 24)
		t_btn.add_theme_font_size_override("font_size", 10)
		_style_team_pill(t_btn, t_idx)
		t_btn.disabled = not can_edit
		t_btn.pressed.connect(_on_bot_toggle_team.bind(bot_idx))
		row.add_child(t_btn)

	var diff: int = clampi(int(b.get("difficulty", 1)), 0, 2)
	var d_btn := Button.new()
	d_btn.text = BOT_DIFF_NAMES[diff]
	d_btn.custom_minimum_size = Vector2(52, 24)
	d_btn.add_theme_font_size_override("font_size", 10)
	_style_btn(d_btn, "default")
	d_btn.disabled = not can_edit
	d_btn.pressed.connect(_on_bot_cycle_diff.bind(bot_idx))
	row.add_child(d_btn)

	if can_edit:
		var x_btn := Button.new()
		x_btn.text = "X"
		x_btn.custom_minimum_size = Vector2(26, 24)
		x_btn.add_theme_font_size_override("font_size", 10)
		_style_btn(x_btn, "danger")
		x_btn.pressed.connect(_on_bot_remove.bind(bot_idx))
		row.add_child(x_btn)

	return card

func _style_team_pill(btn: Button, team_idx: int) -> void:
	var col := COL_TEAM_A if team_idx == 0 else COL_TEAM_B
	var s := StyleBoxFlat.new()
	s.bg_color = Color(col.r, col.g, col.b, 0.22)
	s.border_color = col
	s.set_border_width_all(1)
	s.set_corner_radius_all(4)
	var sh := s.duplicate()
	sh.bg_color = Color(col.r, col.g, col.b, 0.38)
	btn.add_theme_stylebox_override("normal", s)
	btn.add_theme_stylebox_override("hover", sh)
	btn.add_theme_stylebox_override("pressed", sh)
	btn.add_theme_stylebox_override("disabled", s)
	btn.add_theme_color_override("font_color", col.lightened(0.2))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", col)

func _on_swap_team_pressed() -> void:
	if is_lobby_online:
		for m in NetworkManager.current_room.get("members", []):
			if int(m["peer_id"]) == NetworkManager.local_peer_id:
				NetworkManager.request_set_team(1 - int(m["team"]))
				return
	else:
		local_player_team = 1 - local_player_team
		_refresh_lobby_ui()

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
		arena.set_menu_mode(false)
		hud.clear_killfeed()
		match_manager.start_offline_match(arena, lobby_config, player_display_name, 1, _sens_to_radians(), player_fov, local_player_team)
		_attach_local_player_hud()

# --- Settings Overlay (Same Control Grid & Tight Tab Heights) ---

func _build_settings_overlay(root: Control) -> void:
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	settings_panel.offset_left = -390
	settings_panel.offset_right = 390
	settings_panel.offset_top = -260
	settings_panel.offset_bottom = 260
	settings_panel.visible = false
	var s := StyleBoxFlat.new()
	s.bg_color = COL_PANEL_SOLID
	s.border_color = COL_BORDER
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	settings_panel.add_theme_stylebox_override("panel", s)
	root.add_child(settings_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 20)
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

	var scroll_pair := _make_scroll_with_padding()
	var scroll: ScrollContainer = scroll_pair[0]
	var pages_holder: VBoxContainer = scroll_pair[1]
	outer.add_child(scroll)

	for i in range(tab_names.size()):
		var tb := Button.new()
		tb.text = tab_names[i]
		tb.pressed.connect(_select_settings_tab.bind(i))
		tab_bar.add_child(tb)
		tab_buttons.append(tb)

		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 6)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pages_holder.add_child(page)
		tab_pages.append(page)

	# TAB 0: VIDEO
	var p_vid := tab_pages[0]

	var r_dm := _make_grid_row(p_vid, "Display Mode", "Borderless Fullscreen recommended")
	opt_display_mode = OptionButton.new()
	for label in ["Windowed", "Borderless Fullscreen", "Exclusive Fullscreen"]:
		opt_display_mode.add_item(label)
	opt_display_mode.selected = display_mode
	opt_display_mode.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	opt_display_mode.item_selected.connect(func(i: int): display_mode = i; _save_settings(); _apply_settings())
	r_dm.add_child(opt_display_mode)

	var r_res := _make_grid_row(p_vid, "Window Resolution", "Applies in Windowed mode")
	opt_resolution = OptionButton.new()
	for label in ["1280 x 720", "1600 x 900", "1920 x 1080", "2560 x 1440"]:
		opt_resolution.add_item(label)
	opt_resolution.selected = resolution_index
	opt_resolution.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	opt_resolution.item_selected.connect(func(i: int): resolution_index = i; _save_settings(); _apply_settings())
	r_res.add_child(opt_resolution)

	var r_scale := _make_grid_row(p_vid, "3D Render Scale", "100% renders at native sharpness")
	opt_sharpness = OptionButton.new()
	for label in ["75% Performance", "100% Native", "125% Crisp"]:
		opt_sharpness.add_item(label)
	opt_sharpness.selected = render_scale_index
	opt_sharpness.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	opt_sharpness.item_selected.connect(func(i: int): render_scale_index = i; _save_settings(); _apply_settings())
	r_scale.add_child(opt_sharpness)

	var r_aa := _make_grid_row(p_vid, "Anti-Aliasing", "Off gives highest FPS and clarity")
	opt_aa = OptionButton.new()
	for label in ["Off", "2x MSAA", "4x MSAA"]:
		opt_aa.add_item(label)
	opt_aa.selected = aa_mode
	opt_aa.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	opt_aa.item_selected.connect(func(i: int): aa_mode = i; _save_settings(); _apply_settings())
	r_aa.add_child(opt_aa)

	var r_fps := _make_grid_row(p_vid, "Max FPS Limit", "Cap frame rate or leave Unlimited")
	opt_fps_cap = OptionButton.new()
	for label in ["Unlimited", "240 FPS", "144 FPS", "120 FPS", "60 FPS"]:
		opt_fps_cap.add_item(label)
	opt_fps_cap.selected = fps_cap_index
	opt_fps_cap.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	opt_fps_cap.item_selected.connect(func(i: int): fps_cap_index = i; _save_settings(); _apply_settings())
	r_fps.add_child(opt_fps_cap)

	var r_fov := _make_grid_row(p_vid, "Field of View", "Horizontal camera angle")
	var fov_pair := _add_grid_slider(r_fov, 75.0, 110.0, 1.0, player_fov)
	slider_fov = fov_pair[0]; lbl_fov_val = fov_pair[1]
	lbl_fov_val.text = "%d" % int(player_fov)
	slider_fov.value_changed.connect(func(v: float): player_fov = v; lbl_fov_val.text = "%d" % int(v); _save_settings(); _apply_settings())

	var r_vsync := _make_grid_row(p_vid, "VSync", "Disable for lowest mouse latency")
	btn_vsync = _make_toggle_btn(vsync_enabled)
	btn_vsync.toggled.connect(func(on: bool): vsync_enabled = on; _set_toggle_visual(btn_vsync, on); _save_settings(); _apply_settings())
	r_vsync.add_child(btn_vsync)

	var r_shad := _make_grid_row(p_vid, "Shadows", "Soft sunlight shadows")
	btn_shadows = _make_toggle_btn(shadows_enabled)
	btn_shadows.toggled.connect(func(on: bool): shadows_enabled = on; _set_toggle_visual(btn_shadows, on); _save_settings(); _apply_settings())
	r_shad.add_child(btn_shadows)

	# TAB 1: AUDIO
	var p_aud := tab_pages[1]
	var r_vol := _make_grid_row(p_aud, "Master Volume", "Weapons, shields, and movement audio")
	var vol_pair := _add_grid_slider(r_vol, 0.0, 1.0, 0.05, master_volume)
	slider_vol = vol_pair[0]; lbl_vol_val = vol_pair[1]
	lbl_vol_val.text = "%d%%" % int(master_volume * 100.0)
	slider_vol.value_changed.connect(func(v: float): master_volume = v; lbl_vol_val.text = "%d%%" % int(v * 100.0); _save_settings(); _apply_settings())

	# TAB 2: CONTROLS
	var p_ctrl := tab_pages[2]
	var r_sens := _make_grid_row(p_ctrl, "Mouse Sensitivity", "Aim speed on a 1.0 to 10.0 scale")
	var sens_pair := _add_grid_slider(r_sens, 1.0, 10.0, 0.25, sensitivity_ui)
	slider_sens = sens_pair[0]; lbl_sens_val = sens_pair[1]
	lbl_sens_val.text = "%.1f" % sensitivity_ui
	slider_sens.value_changed.connect(func(v: float): sensitivity_ui = v; lbl_sens_val.text = "%.1f" % v; _save_settings(); _apply_settings())

	keybind_buttons.clear()
	for entry in REBINDABLE_ACTIONS:
		var act: String = entry[0]
		var label_text: String = entry[1]
		var r_bind := _make_grid_row(p_ctrl, label_text, "Click to rebind, Esc to cancel")
		var kb_btn := _make_btn(_format_action_key(act))
		kb_btn.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
		kb_btn.pressed.connect(func():
			waiting_rebind_action = act
			_sync_settings_ui()
			kb_btn.text = "Press any key..."
		)
		r_bind.add_child(kb_btn)
		keybind_buttons[act] = kb_btn

	# TAB 3: GENERAL
	var p_gen := tab_pages[3]
	var r_name := _make_grid_row(p_gen, "Player Name", "Shown in lobbies, killfeed, and scoreboard")
	player_name_input = LineEdit.new()
	player_name_input.text = player_display_name
	player_name_input.max_length = 16
	player_name_input.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	player_name_input.text_changed.connect(func(txt: String):
		var c := txt.strip_edges()
		player_display_name = c if not c.is_empty() else "Player"
		_save_settings()
	)
	r_name.add_child(player_name_input)

	var r_srv := _make_grid_row(p_gen, "Server Address", "Dedicated WebSocket server URL")
	server_url_input = LineEdit.new()
	server_url_input.text = NetworkManager.server_url
	server_url_input.custom_minimum_size = Vector2(CONTROL_COL_W, 32)
	server_url_input.text_submitted.connect(func(txt: String): NetworkManager.save_server_config(txt))
	server_url_input.focus_exited.connect(func(): NetworkManager.save_server_config(server_url_input.text))
	r_srv.add_child(server_url_input)

	var r_fps_chk := _make_grid_row(p_gen, "Show FPS Counter", "Toggle anytime in-game with F1")
	btn_fps = _make_toggle_btn(show_fps)
	btn_fps.toggled.connect(func(on: bool): show_fps = on; _set_toggle_visual(btn_fps, on); _save_settings(); _apply_settings())
	r_fps_chk.add_child(btn_fps)

	var r_cred := _make_grid_row(p_gen, "Credits & License", "Project 1v1 (MIT) · 3D Assets by Kenney (CC0 1.0)")
	var cred_lbl := Label.new()
	cred_lbl.text = "kenney.nl"
	cred_lbl.add_theme_font_size_override("font_size", 12)
	cred_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	r_cred.add_child(cred_lbl)

	var footer := HBoxContainer.new()
	outer.add_child(footer)
	var btn_reset := _make_btn("RESET DEFAULTS", "danger")
	btn_reset.custom_minimum_size = Vector2(156, 38)
	btn_reset.pressed.connect(_reset_default_settings)
	footer.add_child(btn_reset)

	var f_spacer := Control.new()
	f_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(f_spacer)

	var btn_done := _make_btn("DONE", "primary")
	btn_done.custom_minimum_size = Vector2(132, 38)
	btn_done.pressed.connect(_close_settings)
	footer.add_child(btn_done)

# --- Match Launch & Network Callbacks ---

func _on_custom_game_pressed() -> void:
	NetworkManager.disconnect_network()
	is_lobby_online = false
	current_room_code = ""
	if lobby_config.bot_roster.is_empty():
		_ensure_default_bot_roster(1 if base_preset_id == "duel_1v1" else 5)
	_show_custom_lobby()

func _on_quick_match_pressed() -> void:
	current_room_code = ""
	status_label.text = ""
	queue_elapsed = 0.0
	is_searching_quick_match = true
	queue_title_label.text = "QUICK MATCH"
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
	queue_title_label.text = "HOSTING ROOM"
	queue_timer_label.text = "..."
	queue_hint_label.text = "Connecting to server..."
	_show_left_view(queue_view)
	NetworkManager.connect_to_server(NetworkManager.server_url, func():
		NetworkManager.request_create_room(player_display_name, lobby_config.to_dict())
	)

func _on_join_room_pressed() -> void:
	var code := room_code_input.text.strip_edges().to_upper()
	if code.length() != 4:
		status_label.text = "Enter a 4-letter invite code."
		return
	is_searching_quick_match = false
	status_label.text = ""
	queue_title_label.text = "JOINING %s" % code
	queue_timer_label.text = code
	queue_hint_label.text = "Connecting to room..."
	_show_left_view(queue_view)
	NetworkManager.connect_to_server(NetworkManager.server_url, func():
		NetworkManager.request_join_room(code, player_display_name)
	)

func _on_room_updated(room_data: Dictionary) -> void:
	is_searching_quick_match = false
	is_lobby_online = true
	current_room_code = str(room_data.get("code", ""))
	lobby_config = GameModeConfigScript.from_dict(room_data.get("mode_config", {}))
	if lobby_config.preset_id in GameModeConfigScript.get_all_preset_ids():
		base_preset_id = lobby_config.preset_id
	if arena and arena.current_map_id != lobby_config.map_id:
		arena.load_map(lobby_config.map_id)
	if not match_active:
		menu_layer.visible = true
		_show_custom_lobby()

func _on_room_match_started(room_data: Dictionary) -> void:
	is_searching_quick_match = false
	is_lobby_online = true
	current_room_code = str(room_data.get("code", ""))
	if menu_camera:
		menu_camera.current = false
	arena.set_menu_mode(false)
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
		local_p.interact_prompt_changed.connect(hud.set_interact_prompt)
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
	if arena:
		arena.set_menu_mode(true)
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
	if arena:
		arena.set_menu_mode(true)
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
		_show_custom_lobby()
		DiscordRPC.set_in_menu()
	if status_label:
		status_label.text = "%s - %s" % [str(summary.get("headline", "MATCH OVER")), str(summary.get("detail", ""))]
