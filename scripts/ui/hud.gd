extends CanvasLayer
class_name GameHUD

# Tactical FPS HUD:
# - Halo-style 100 Shield bar (cyan) + 50 Health bar (red/white)
# - Scoreboard (First to 7), Round Timer, Overtime Capture Bar
# - Weapon Name & Ammo Counter, Crosshair + Hitmarker, Sniper Scope Vignette

var score_label: Label
var timer_label: Label
var banner_label: Label
var shield_bar: ProgressBar
var health_bar: ProgressBar
var shield_text: Label
var weapon_label: Label
var ammo_label: Label
var ot_container: VBoxContainer
var ot_bar: ProgressBar
var crosshair_label: Label
var hitmarker_label: Label
var scope_overlay: ColorRect
var hitmarker_timer: float = 0.0

func _ready() -> void:
	_build_hud()
	visible = false

func _build_hud() -> void:
	# Sniper scope vignette overlay (hidden unless ADS with Sniper)
	scope_overlay = ColorRect.new()
	scope_overlay.color = Color(0.0, 0.0, 0.0, 0.65)
	scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope_overlay.visible = false
	add_child(scope_overlay)

	# Top scoreboard & round timer
	var top_box := VBoxContainer.new()
	top_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_box.offset_top = 16
	top_box.offset_left = -180
	top_box.offset_right = 180
	top_box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(top_box)

	score_label = Label.new()
	score_label.text = "YOU  0  -  0  OPPONENT  (First to 7)"
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_size_override("font_size", 20)
	top_box.add_child(score_label)

	timer_label = Label.new()
	timer_label.text = "60.0"
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.add_theme_font_size_override("font_size", 26)
	timer_label.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97))
	top_box.add_child(timer_label)

	# Overtime bar
	ot_container = VBoxContainer.new()
	ot_container.visible = false
	top_box.add_child(ot_container)
	var ot_lbl := Label.new()
	ot_lbl.text = "OVERTIME CAPTURE PROGRESS"
	ot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ot_lbl.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
	ot_container.add_child(ot_lbl)
	ot_bar = ProgressBar.new()
	ot_bar.max_value = 100.0
	ot_bar.custom_minimum_size = Vector2(260, 14)
	ot_container.add_child(ot_bar)

	# Center round banner (freeze countdown / round win)
	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_CENTER)
	banner_label.offset_left = -320
	banner_label.offset_right = 320
	banner_label.offset_top = -140
	banner_label.offset_bottom = -80
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.add_theme_font_size_override("font_size", 32)
	banner_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.7))
	add_child(banner_label)

	# Center crosshair + hitmarker
	crosshair_label = Label.new()
	crosshair_label.text = "+"
	crosshair_label.set_anchors_preset(Control.PRESET_CENTER)
	crosshair_label.offset_left = -16
	crosshair_label.offset_right = 16
	crosshair_label.offset_top = -18
	crosshair_label.offset_bottom = 18
	crosshair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair_label.add_theme_font_size_override("font_size", 24)
	crosshair_label.add_theme_color_override("font_color", Color(0.9, 1.0, 0.95, 0.9))
	add_child(crosshair_label)

	hitmarker_label = Label.new()
	hitmarker_label.text = "X"
	hitmarker_label.set_anchors_preset(Control.PRESET_CENTER)
	hitmarker_label.offset_left = -16
	hitmarker_label.offset_right = 16
	hitmarker_label.offset_top = -18
	hitmarker_label.offset_bottom = 18
	hitmarker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hitmarker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hitmarker_label.add_theme_font_size_override("font_size", 22)
	hitmarker_label.visible = false
	add_child(hitmarker_label)

	# Bottom-left Halo-style Shield + Health bars
	var vitals_box := VBoxContainer.new()
	vitals_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vitals_box.offset_left = 28
	vitals_box.offset_bottom = -28
	vitals_box.offset_top = -110
	vitals_box.offset_right = 310
	add_child(vitals_box)

	shield_text = Label.new()
	shield_text.text = "SHIELD 100 | HP 50"
	shield_text.add_theme_font_size_override("font_size", 14)
	vitals_box.add_child(shield_text)

	shield_bar = ProgressBar.new()
	shield_bar.max_value = 100.0
	shield_bar.value = 100.0
	shield_bar.show_percentage = false
	shield_bar.custom_minimum_size = Vector2(260, 18)
	var s_style := StyleBoxFlat.new()
	s_style.bg_color = Color(0.22, 0.74, 0.97)
	shield_bar.add_theme_stylebox_override("fill", s_style)
	vitals_box.add_child(shield_bar)

	health_bar = ProgressBar.new()
	health_bar.max_value = 50.0
	health_bar.value = 50.0
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(260, 12)
	var h_style := StyleBoxFlat.new()
	h_style.bg_color = Color(0.94, 0.27, 0.27)
	health_bar.add_theme_stylebox_override("fill", h_style)
	vitals_box.add_child(health_bar)

	# Bottom-right Weapon & Ammo
	var wep_box := VBoxContainer.new()
	wep_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wep_box.offset_right = -28
	wep_box.offset_bottom = -28
	wep_box.offset_left = -320
	wep_box.offset_top = -110
	add_child(wep_box)

	weapon_label = Label.new()
	weapon_label.text = "AR-15V Assault Rifle"
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.add_theme_font_size_override("font_size", 16)
	weapon_label.add_theme_color_override("font_color", Color(0.8, 0.88, 0.96))
	wep_box.add_child(weapon_label)

	ammo_label = Label.new()
	ammo_label.text = "30 / 30"
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_font_size_override("font_size", 32)
	wep_box.add_child(ammo_label)

func _process(delta: float) -> void:
	if hitmarker_timer > 0.0:
		hitmarker_timer -= delta
		if hitmarker_timer <= 0.0:
			hitmarker_label.visible = false

func update_player_stats(shield: float, health: float, ammo: int, max_ammo: int, reloading: bool, weapon_name: String, is_scoped_ads: bool) -> void:
	shield_bar.value = shield
	health_bar.value = health
	shield_text.text = "SHIELD %d  |  HP %d" % [int(ceil(shield)), int(ceil(health))]
	weapon_label.text = weapon_name
	ammo_label.text = "RELOADING..." if reloading else "%d / %d" % [ammo, max_ammo]
	scope_overlay.visible = is_scoped_ads

func update_round_state(phase: String, _round_num: int, score_p0: int, score_p1: int, timer_left: float, _weapon_name: String, banner: String) -> void:
	score_label.text = "YOU  %d  -  %d  OPPONENT  (First to 7)" % [score_p0, score_p1]
	if phase == "OVERTIME":
		timer_label.text = "OVERTIME"
		timer_label.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
	elif phase == "PRE_ROUND":
		timer_label.text = "START IN %.1f" % timer_left
		timer_label.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
	else:
		timer_label.text = "%.1f" % timer_left
		timer_label.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97))
	banner_label.text = banner

func update_overtime_progress(active: bool, p0_frac: float, _p1_frac: float) -> void:
	ot_container.visible = active
	ot_bar.value = p0_frac * 100.0

func flash_hitmarker(was_headshot: bool, shield_broken: bool) -> void:
	hitmarker_label.visible = true
	hitmarker_timer = 0.14
	if was_headshot:
		hitmarker_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25))
	elif shield_broken:
		hitmarker_label.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97))
	else:
		hitmarker_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
