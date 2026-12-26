extends Node3D

# Root scene controller for Project 1v1.
# - Defaults to Borderless Fullscreen
# - Live orbiting 3D camera over the arena behind the main menu
# - Seamless Online Lobby (Quick Match, Private Room with copyable 4-letter code, Direct Connect)
# - Polished tabbed Settings overlay (Video | Audio | Controls with live Keybind Rebinding | General)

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

var arena: Node3D
var match_manager: Node
var hud: CanvasLayer
var menu_camera: Camera3D
var menu_cam_angle: float = 0.45

var menu_layer: CanvasLayer
var left_panel: PanelContainer
var settings_panel: PanelContainer

var main_view: VBoxContainer
var pause_view: VBoxContainer
var online_view: VBoxContainer
var lobby_view: VBoxContainer
var direct_view: VBoxContainer

var tab_buttons: Array[Button] = []
var tab_pages: Array[VBoxContainer] = []
var active_tab_index: int = 0

var resume_btn: Button
var status_label: Label
var online_status_label: Label
var lobby_title_label: Label
var lobby_code_label: Label
var lobby_hint_label: Label
var copy_code_btn: Button
var join_room_btn: Button
var server_url_input: LineEdit
var room_code_input: LineEdit
var queue_elapsed: float = 0.0
var is_searching_quick_match: bool = false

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

# Keybind rebinding state
var keybind_buttons: Dictionary = {} # action_name -> Button
var default_keybinds: Dictionary = {} # action_name -> Array[InputEvent]
var waiting_rebind_action: String = ""

var match_active: bool = false
var current_room_code: String = ""

# Saved user settings (defaults to Borderless Fullscreen)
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
	_capture_default_keybinds()
	_load_settings()

	arena = MirroredArenaScript.new()
	add_child(arena)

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
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.room_code_created.connect(_on_room_code_created)
	NetworkManager.match_ready.connect(_on_online_match_ready)
	NetworkManager.opponent_disconnected.connect(_on_opponent_disconnected)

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
	if is_searching_quick_match and lobby_view and lobby_view.visible:
		queue_elapsed += delta
		var secs := int(queue_elapsed)
		lobby_code_label.text = "%d:%02d" % [secs / 60, secs % 60]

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
		display_mode = clampi(int(cfg.get_value("video", "display_mode", 1)), 0, 2)
		resolution_index = clampi(int(cfg.get_value("video", "resolution_index", 2)), 0, RESOLUTIONS.size() - 1)
		render_scale_index = clampi(int(cfg.get_value("video", "render_scale_index", 1)), 0, RENDER_SCALES.size() - 1)
		aa_mode = clampi(int(cfg.get_value("video", "aa_mode", 0)), 0, 2)
		shadows_enabled = bool(cfg.get_value("video", "shadows", true))
		vsync_enabled = bool(cfg.get_value("video", "vsync", false))
		fps_cap_index = clampi(int(cfg.get_value("video", "fps_cap_index", 0)), 0, FPS_CAPS.size() - 1)
		show_fps = bool(cfg.get_value("hud", "show_fps", false))

		# Load saved custom keybinds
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

func _show_left_view(target: VBoxContainer) -> void:
	waiting_rebind_action = ""
	settings_panel.visible = false
	left_panel.visible = true
	main_view.visible = (target == main_view)
	pause_view.visible = (target == pause_view)
	online_view.visible = (target == online_view)
	lobby_view.visible = (target == lobby_view)
	direct_view.visible = (target == direct_view)

func _open_settings() -> void:
	left_panel.visible = false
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

func _build_ui_theme() -> Theme:
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Inter", "Arial"])
	t.default_font = font
	t.default_font_size = 15
	return t

func _make_btn(text: String, primary: bool = false, _align_center: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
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

	var s_dis := s_norm.duplicate()
	s_dis.bg_color = Color(0.10, 0.13, 0.18, 0.55)

	b.add_theme_stylebox_override("normal", s_norm)
	b.add_theme_stylebox_override("hover", s_hov)
	b.add_theme_stylebox_override("pressed", s_hov)
	b.add_theme_stylebox_override("disabled", s_dis)
	b.add_theme_color_override("font_color", fg_c)
	b.add_theme_color_override("font_hover_color", fg_c)
	b.add_theme_color_override("font_disabled_color", Color(0.42, 0.48, 0.56))
	return b

func _make_setting_row(parent: VBoxContainer, title_text: String, subtitle_text: String) -> HBoxContainer:
	var card := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = COL_ROW_BG
	s.set_corner_radius_all(6)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", s)
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 2)
	row.add_child(left)

	var t := Label.new()
	t.text = title_text
	t.add_theme_font_size_override("font_size", 15)
	t.add_theme_color_override("font_color", Color.WHITE)
	left.add_child(t)

	if not subtitle_text.is_empty():
		var sub := Label.new()
		sub.text = subtitle_text
		sub.add_theme_font_size_override("font_size", 12)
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
	scrim.color = Color(0.03, 0.05, 0.09, 0.32)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(scrim)

	# Left-aligned auto-sizing container (shrinks tightly to content with zero dead space!)
	var left_anchor := CenterContainer.new()
	left_anchor.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_anchor.offset_left = 64
	left_anchor.offset_right = 470
	root.add_child(left_anchor)

	left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(406, 0)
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
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	left_panel.add_child(margin)

	var left_container := VBoxContainer.new()
	margin.add_child(left_container)

	_build_main_view(left_container)
	_build_pause_view(left_container)
	_build_online_view(left_container)
	_build_lobby_view(left_container)
	_build_direct_connect_view(left_container)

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
	sub.text = "MIRRORED ARENA  |  FIRST TO 7"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", COL_ACCENT)
	main_view.add_child(sub)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 14)
	main_view.add_child(sp)

	resume_btn = _make_btn("RESUME MATCH", true)
	resume_btn.visible = false
	resume_btn.pressed.connect(_resume_match)
	main_view.add_child(resume_btn)

	var btn_online := _make_btn("PLAY ONLINE", true)
	btn_online.pressed.connect(func():
		online_status_label.text = ""
		_show_left_view(online_view)
	)
	main_view.add_child(btn_online)

	var btn_bot := _make_btn("PRACTICE VS BOT")
	btn_bot.pressed.connect(_start_bot_practice)
	main_view.add_child(btn_bot)

	var btn_settings := _make_btn("SETTINGS")
	btn_settings.pressed.connect(_open_settings)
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

func _leave_match_to_menu() -> void:
	match_manager.stop_match()
	NetworkManager.disconnect_network()
	match_active = false
	if menu_camera:
		menu_camera.current = true
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer.visible = true
	status_label.text = ""
	online_status_label.text = ""
	_show_left_view(main_view)
	DiscordRPC.set_in_menu()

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
	room_code_input.placeholder_text = "Room code (e.g. A7KM)"
	room_code_input.max_length = 4
	room_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_row.add_child(room_code_input)

	join_room_btn = _make_btn("JOIN", false, true)
	join_room_btn.custom_minimum_size = Vector2(92, 40)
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

	var btn_direct := _make_btn("DIRECT CONNECT")
	btn_direct.pressed.connect(func(): _show_left_view(direct_view))
	online_view.add_child(btn_direct)

	var btn_back := _make_btn("BACK")
	btn_back.pressed.connect(func(): _show_left_view(main_view))
	online_view.add_child(btn_back)

	online_status_label = Label.new()
	online_status_label.text = ""
	online_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	online_status_label.add_theme_font_size_override("font_size", 13)
	online_status_label.add_theme_color_override("font_color", Color(0.98, 0.55, 0.35))
	online_view.add_child(online_status_label)

func _build_lobby_view(parent: VBoxContainer) -> void:
	lobby_view = VBoxContainer.new()
	lobby_view.add_theme_constant_override("separation", 14)
	parent.add_child(lobby_view)

	lobby_title_label = Label.new()
	lobby_title_label.text = "PRIVATE LOBBY"
	lobby_title_label.add_theme_font_size_override("font_size", 22)
	lobby_view.add_child(lobby_title_label)

	lobby_code_label = Label.new()
	lobby_code_label.text = "..."
	lobby_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_code_label.add_theme_font_size_override("font_size", 38)
	lobby_code_label.add_theme_color_override("font_color", COL_ACCENT)
	lobby_view.add_child(lobby_code_label)

	copy_code_btn = _make_btn("COPY ROOM CODE", true, true)
	copy_code_btn.pressed.connect(func():
		if not current_room_code.is_empty():
			DisplayServer.clipboard_set(current_room_code)
			copy_code_btn.text = "COPIED!"
	)
	lobby_view.add_child(copy_code_btn)

	lobby_hint_label = Label.new()
	lobby_hint_label.text = "Share this code with your friend. The match starts automatically when they join."
	lobby_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	lobby_hint_label.add_theme_font_size_override("font_size", 13)
	lobby_hint_label.add_theme_color_override("font_color", COL_TEXT_MUTED)
	lobby_view.add_child(lobby_hint_label)

	var btn_cancel := _make_btn("CANCEL", false, true)
	btn_cancel.pressed.connect(func():
		is_searching_quick_match = false
		NetworkManager.disconnect_network()
		current_room_code = ""
		status_label.text = ""
		online_status_label.text = ""
		DiscordRPC.set_in_menu()
		_show_left_view(online_view)
	)
	lobby_view.add_child(btn_cancel)

func _build_direct_connect_view(parent: VBoxContainer) -> void:
	direct_view = VBoxContainer.new()
	direct_view.add_theme_constant_override("separation", 10)
	parent.add_child(direct_view)

	var title := Label.new()
	title.text = "DIRECT CONNECT"
	title.add_theme_font_size_override("font_size", 22)
	direct_view.add_child(title)

	var lbl := Label.new()
	lbl.text = "Custom Server URL"
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	direct_view.add_child(lbl)

	server_url_input = LineEdit.new()
	server_url_input.text = NetworkManager.server_url
	direct_view.add_child(server_url_input)

	var btn_save := _make_btn("SAVE SERVER", true)
	btn_save.pressed.connect(func():
		NetworkManager.save_server_config(server_url_input.text)
		_show_left_view(online_view)
	)
	direct_view.add_child(btn_save)

	var btn_back := _make_btn("BACK")
	btn_back.pressed.connect(func(): _show_left_view(online_view))
	direct_view.add_child(btn_back)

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

	# --- TAB 0: VIDEO ---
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

	# --- TAB 1: AUDIO ---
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

	# --- TAB 2: CONTROLS (Interactive Rebinding!) ---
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
		var kb_btn := _make_btn(_format_action_key(act), false, true)
		kb_btn.custom_minimum_size = Vector2(160, 34)
		kb_btn.pressed.connect(func():
			waiting_rebind_action = act
			_sync_settings_ui()
			kb_btn.text = "Press any key..."
		)
		r_bind.add_child(kb_btn)
		keybind_buttons[act] = kb_btn

	# --- TAB 3: GENERAL ---
	var p_gen := tab_pages[3]
	var r_fps_chk := _make_setting_row(p_gen, "Show FPS Counter", "Toggle anytime in-game by pressing F1")
	chk_fps = CheckBox.new()
	chk_fps.button_pressed = show_fps
	chk_fps.toggled.connect(func(on: bool): show_fps = on; _save_settings(); _apply_settings())
	r_fps_chk.add_child(chk_fps)

	# Bottom bar: Reset Defaults + Done
	var footer := HBoxContainer.new()
	outer.add_child(footer)
	var btn_reset := _make_btn("RESET DEFAULTS", false, true)
	btn_reset.custom_minimum_size = Vector2(160, 38)
	btn_reset.pressed.connect(_reset_default_settings)
	footer.add_child(btn_reset)

	var f_spacer := Control.new()
	f_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(f_spacer)

	var btn_done := _make_btn("DONE", true, true)
	btn_done.custom_minimum_size = Vector2(140, 38)
	btn_done.pressed.connect(_close_settings)
	footer.add_child(btn_done)

func _start_bot_practice() -> void:
	NetworkManager.disconnect_network()
	if menu_camera:
		menu_camera.current = false
	match_manager.start_solo_bot_match(arena, 1, _sens_to_radians(), player_fov)
	_attach_local_player_hud()

func _on_online_match_ready(_is_online: bool, local_slot: int, _opponent_peer_id: int) -> void:
	is_searching_quick_match = false
	if menu_camera:
		menu_camera.current = false
	match_manager.start_online_match(arena, local_slot, _sens_to_radians(), player_fov)
	_attach_local_player_hud()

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

func _on_quick_match_pressed() -> void:
	current_room_code = ""
	online_status_label.text = ""
	queue_elapsed = 0.0
	is_searching_quick_match = true
	lobby_title_label.text = "QUICK MATCH"
	lobby_code_label.text = "0:00"
	lobby_hint_label.text = "Searching for an opponent..."
	copy_code_btn.visible = false
	_show_left_view(lobby_view)
	NetworkManager.connect_to_server(NetworkManager.server_url, func():
		NetworkManager.request_quick_match()
	)

func _on_create_room_pressed() -> void:
	current_room_code = ""
	is_searching_quick_match = false
	online_status_label.text = ""
	lobby_title_label.text = "CREATING LOBBY..."
	lobby_code_label.text = "..."
	lobby_hint_label.text = "Connecting to server..."
	copy_code_btn.visible = false
	_show_left_view(lobby_view)
	NetworkManager.connect_to_server(NetworkManager.server_url, func():
		NetworkManager.request_create_room()
	)

func _on_join_room_pressed() -> void:
	var code := room_code_input.text.strip_edges().to_upper()
	if code.length() != 4:
		online_status_label.text = "Enter a 4-letter room code."
		return
	is_searching_quick_match = false
	online_status_label.text = ""
	lobby_title_label.text = "JOINING ROOM %s" % code
	lobby_code_label.text = code
	lobby_hint_label.text = "Connecting to your friend's lobby..."
	copy_code_btn.visible = false
	_show_left_view(lobby_view)
	NetworkManager.connect_to_server(NetworkManager.server_url, func():
		NetworkManager.request_join_room(code)
	)

func _on_room_code_created(code: String) -> void:
	current_room_code = code
	is_searching_quick_match = false
	lobby_title_label.text = "PRIVATE LOBBY"
	lobby_code_label.text = "%s %s %s %s" % [code[0], code[1], code[2], code[3]]
	lobby_hint_label.text = "Share this code with your friend. The match starts automatically when they join."
	copy_code_btn.text = "COPY ROOM CODE"
	copy_code_btn.visible = true
	DiscordRPC.set_private_lobby(code)

func _on_network_status(msg: String) -> void:
	if not NetworkManager.is_online_match:
		return
	if status_label:
		status_label.text = msg
	if online_status_label:
		online_status_label.text = msg

func _on_connection_failed(reason: String) -> void:
	if online_status_label:
		online_status_label.text = reason
	if status_label:
		status_label.text = reason
	_show_left_view(online_view)

func _on_opponent_disconnected() -> void:
	match_manager.stop_match()
	NetworkManager.disconnect_network()
	match_active = false
	if menu_camera:
		menu_camera.current = true
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer.visible = true
	_show_left_view(main_view)
	DiscordRPC.set_in_menu()
	if resume_btn:
		resume_btn.visible = false
	if status_label:
		status_label.text = "Opponent disconnected."

func _on_match_finished(winner_slot: int, my_score: int, opp_score: int) -> void:
	if menu_camera:
		menu_camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer.visible = true
	_show_left_view(main_view)
	DiscordRPC.set_in_menu()
	if resume_btn:
		resume_btn.visible = false
	if status_label:
		var verdict := "Victory" if winner_slot == match_manager.local_slot else "Defeat"
		status_label.text = "%s (%d - %d)" % [verdict, my_score, opp_score]
