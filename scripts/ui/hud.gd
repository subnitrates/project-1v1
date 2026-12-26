extends CanvasLayer
class_name GameHUD

# Polished Tactical FPS HUD:
# - Custom-drawn 4-bar dynamic crosshair + diagonal hitmarker + circular sniper scope
# - Damage vignette (crimson) & Shield-break flash (electric cyan)
# - Glassmorphic Halo-style Shield/Health bars, Round Scoreboard, Kill Feed, Overtime Bar

class ReticleCanvas extends Control:
	var spread: float = 10.0
	var is_scoped: bool = false
	var hit_timer: float = 0.0
	var hit_color: Color = Color.WHITE

	func _process(delta: float) -> void:
		if hit_timer > 0.0:
			hit_timer = maxf(0.0, hit_timer - delta)
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		if is_scoped:
			var radius := minf(size.x, size.y) * 0.40
			# Outer black mask using thick ring + outer rectangles
			draw_rect(Rect2(0, 0, size.x, c.y - radius), Color(0, 0, 0, 0.96))
			draw_rect(Rect2(0, c.y + radius, size.x, size.y - (c.y + radius)), Color(0, 0, 0, 0.96))
			draw_rect(Rect2(0, c.y - radius, c.x - radius, radius * 2.0), Color(0, 0, 0, 0.96))
			draw_rect(Rect2(c.x + radius, c.y - radius, size.x - (c.x + radius), radius * 2.0), Color(0, 0, 0, 0.96))
			draw_arc(c, radius, 0.0, TAU, 96, Color(0.08, 0.10, 0.14, 1.0), 10.0, true)
			# Fine sniper reticle & mil-dots
			draw_line(Vector2(c.x - radius, c.y), Vector2(c.x + radius, c.y), Color(0.1, 0.9, 1.0, 0.65), 1.2)
			draw_line(Vector2(c.x, c.y - radius), Vector2(c.x, c.y + radius), Color(0.1, 0.9, 1.0, 0.65), 1.2)
			for i in range(-3, 4):
				if i == 0:
					continue
				draw_line(Vector2(c.x + i * 28.0, c.y - 5.0), Vector2(c.x + i * 28.0, c.y + 5.0), Color(0.1, 0.9, 1.0, 0.7), 1.2)
				draw_line(Vector2(c.x - 5.0, c.y + i * 28.0), Vector2(c.x + 5.0, c.y + i * 28.0), Color(0.1, 0.9, 1.0, 0.7), 1.2)
			draw_circle(c, 2.5, Color(1.0, 0.25, 0.25, 0.95))
		else:
			var gap := clampf(spread, 4.0, 36.0)
			var line_len := 8.0
			var col := Color(0.92, 1.0, 0.96, 0.92)
			var outline := Color(0.0, 0.0, 0.0, 0.55)
			# Subtle dark outline + crisp white/mint 4-bar crosshair
			draw_line(Vector2(c.x - gap - line_len, c.y), Vector2(c.x - gap, c.y), outline, 4.0)
			draw_line(Vector2(c.x + gap, c.y), Vector2(c.x + gap + line_len, c.y), outline, 4.0)
			draw_line(Vector2(c.x, c.y - gap - line_len), Vector2(c.x, c.y - gap), outline, 4.0)
			draw_line(Vector2(c.x, c.y + gap), Vector2(c.x, c.y + gap + line_len), outline, 4.0)

			draw_line(Vector2(c.x - gap - line_len, c.y), Vector2(c.x - gap, c.y), col, 2.0)
			draw_line(Vector2(c.x + gap, c.y), Vector2(c.x + gap + line_len, c.y), col, 2.0)
			draw_line(Vector2(c.x, c.y - gap - line_len), Vector2(c.x, c.y - gap), col, 2.0)
			draw_line(Vector2(c.x, c.y + gap), Vector2(c.x, c.y + gap + line_len), col, 2.0)
			draw_circle(c, 1.8, col)

		if hit_timer > 0.0:
			var alpha := clampf(hit_timer / 0.16, 0.0, 1.0)
			var hc := Color(hit_color.r, hit_color.g, hit_color.b, alpha)
			var d1 := 6.0
			var d2 := 14.0
			draw_line(c + Vector2(-d2, -d2), c + Vector2(-d1, -d1), hc, 2.4)
			draw_line(c + Vector2(d2, -d2), c + Vector2(d1, -d1), hc, 2.4)
			draw_line(c + Vector2(-d2, d2), c + Vector2(-d1, d1), hc, 2.4)
			draw_line(c + Vector2(d2, d2), c + Vector2(d1, d1), hc, 2.4)

var reticle: ReticleCanvas
var damage_flash: ColorRect
var damage_flash_alpha: float = 0.0
var damage_flash_color: Color = Color(0.95, 0.15, 0.15)

var score_p0_lbl: Label
var score_p1_lbl: Label
var timer_label: Label
var banner_label: Label
var hit_callout_label: Label
var hit_callout_timer: float = 0.0

var shield_bar: ProgressBar
var health_bar: ProgressBar
var shield_text: Label
var weapon_label: Label
var ammo_label: Label
var ot_container: VBoxContainer
var ot_bar: ProgressBar
var feed_container: VBoxContainer
var fps_card: PanelContainer
var fps_label: Label
var show_fps_counter: bool = false
var fps_update_accum: float = 0.0

func _ready() -> void:
	_build_hud()
	visible = false

func _make_card_style(bg: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s

func _build_hud() -> void:
	# Damage / Shield-break screen flash
	damage_flash = ColorRect.new()
	damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_flash.color = Color(0.95, 0.15, 0.15, 0.0)
	add_child(damage_flash)

	# Fullscreen reticle / sniper scope canvas
	reticle = ReticleCanvas.new()
	reticle.set_anchors_preset(Control.PRESET_FULL_RECT)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(reticle)

	# Top tactical scoreboard card
	var top_anchor := CenterContainer.new()
	top_anchor.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_anchor.offset_top = 14
	top_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_anchor)

	var top_vbox := VBoxContainer.new()
	top_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	top_anchor.add_child(top_vbox)

	var score_card := PanelContainer.new()
	score_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.08, 0.12, 0.82), Color(0.20, 0.27, 0.38, 0.9), 10))
	top_vbox.add_child(score_card)

	var score_row := HBoxContainer.new()
	score_row.add_theme_constant_override("separation", 20)
	score_card.add_child(score_row)

	score_p0_lbl = Label.new()
	score_p0_lbl.text = "YOU  0"
	score_p0_lbl.add_theme_font_size_override("font_size", 22)
	score_p0_lbl.add_theme_color_override("font_color", Color(0.22, 0.78, 1.0))
	score_row.add_child(score_p0_lbl)

	timer_label = Label.new()
	timer_label.text = "60.0"
	timer_label.custom_minimum_size = Vector2(96, 0)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.add_theme_font_size_override("font_size", 24)
	timer_label.add_theme_color_override("font_color", Color.WHITE)
	score_row.add_child(timer_label)

	score_p1_lbl = Label.new()
	score_p1_lbl.text = "0  OPP"
	score_p1_lbl.add_theme_font_size_override("font_size", 22)
	score_p1_lbl.add_theme_color_override("font_color", Color(0.96, 0.35, 0.35))
	score_row.add_child(score_p1_lbl)

	# Overtime bar under scoreboard
	ot_container = VBoxContainer.new()
	ot_container.visible = false
	top_vbox.add_child(ot_container)
	var ot_lbl := Label.new()
	ot_lbl.text = "OVERTIME CAPTURE"
	ot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ot_lbl.add_theme_font_size_override("font_size", 13)
	ot_lbl.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
	ot_container.add_child(ot_lbl)
	ot_bar = ProgressBar.new()
	ot_bar.max_value = 100.0
	ot_bar.custom_minimum_size = Vector2(260, 12)
	ot_container.add_child(ot_bar)

	# Center round banner
	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_CENTER)
	banner_label.offset_left = -360
	banner_label.offset_right = 360
	banner_label.offset_top = -150
	banner_label.offset_bottom = -95
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.add_theme_font_size_override("font_size", 32)
	banner_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68))
	add_child(banner_label)

	# Brief hit callout under crosshair (e.g. SHIELD CRACKED / HEADSHOT)
	hit_callout_label = Label.new()
	hit_callout_label.set_anchors_preset(Control.PRESET_CENTER)
	hit_callout_label.offset_left = -140
	hit_callout_label.offset_right = 140
	hit_callout_label.offset_top = 28
	hit_callout_label.offset_bottom = 56
	hit_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hit_callout_label.add_theme_font_size_override("font_size", 14)
	hit_callout_label.visible = false
	add_child(hit_callout_label)

	# Top-left FPS / Frame-Time Overlay (toggled with F1)
	fps_card = PanelContainer.new()
	fps_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fps_card.offset_left = 18
	fps_card.offset_top = 14
	fps_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.07, 0.11, 0.78), Color(0.22, 0.78, 1.0, 0.5), 6))
	fps_card.visible = show_fps_counter
	add_child(fps_card)

	fps_label = Label.new()
	fps_label.text = "FPS: 0  |  0.0 ms"
	fps_label.add_theme_font_size_override("font_size", 13)
	fps_label.add_theme_color_override("font_color", Color(0.45, 0.96, 0.62))
	fps_card.add_child(fps_label)

	# Top-right Kill / Event Feed
	feed_container = VBoxContainer.new()
	feed_container.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	feed_container.offset_right = -20
	feed_container.offset_top = 18
	feed_container.offset_left = -360
	feed_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(feed_container)

	# Bottom-left Halo-style Shield + Health card
	var vitals_card := PanelContainer.new()
	vitals_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vitals_card.offset_left = 24
	vitals_card.offset_bottom = -24
	vitals_card.offset_top = -114
	vitals_card.offset_right = 324
	vitals_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.08, 0.12, 0.80), Color(0.18, 0.26, 0.38, 0.9), 10))
	add_child(vitals_card)

	var vitals_box := VBoxContainer.new()
	vitals_box.add_theme_constant_override("separation", 6)
	vitals_card.add_child(vitals_box)

	shield_text = Label.new()
	shield_text.text = "SHIELD 100   |   HP 50"
	shield_text.add_theme_font_size_override("font_size", 13)
	shield_text.add_theme_color_override("font_color", Color(0.82, 0.92, 1.0))
	vitals_box.add_child(shield_text)

	shield_bar = ProgressBar.new()
	shield_bar.max_value = 100.0
	shield_bar.value = 100.0
	shield_bar.show_percentage = false
	shield_bar.custom_minimum_size = Vector2(260, 18)
	var s_style := StyleBoxFlat.new()
	s_style.bg_color = Color(0.22, 0.78, 1.0)
	s_style.set_corner_radius_all(4)
	shield_bar.add_theme_stylebox_override("fill", s_style)
	vitals_box.add_child(shield_bar)

	health_bar = ProgressBar.new()
	health_bar.max_value = 50.0
	health_bar.value = 50.0
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(260, 11)
	var h_style := StyleBoxFlat.new()
	h_style.bg_color = Color(0.95, 0.28, 0.30)
	h_style.set_corner_radius_all(4)
	health_bar.add_theme_stylebox_override("fill", h_style)
	vitals_box.add_child(health_bar)

	# Bottom-right Weapon & Ammo card
	var wep_card := PanelContainer.new()
	wep_card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wep_card.offset_right = -24
	wep_card.offset_bottom = -24
	wep_card.offset_left = -310
	wep_card.offset_top = -114
	wep_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.08, 0.12, 0.80), Color(0.18, 0.26, 0.38, 0.9), 10))
	add_child(wep_card)

	var wep_box := VBoxContainer.new()
	wep_card.add_child(wep_box)

	weapon_label = Label.new()
	weapon_label.text = "AR-15V Assault Rifle"
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.add_theme_font_size_override("font_size", 14)
	weapon_label.add_theme_color_override("font_color", Color(0.65, 0.78, 0.92))
	wep_box.add_child(weapon_label)

	ammo_label = Label.new()
	ammo_label.text = "30 / 30"
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_font_size_override("font_size", 32)
	ammo_label.add_theme_color_override("font_color", Color.WHITE)
	wep_box.add_child(ammo_label)

func set_fps_visible(enabled: bool) -> void:
	show_fps_counter = enabled
	if fps_card:
		fps_card.visible = enabled

func _process(delta: float) -> void:
	if show_fps_counter and fps_label:
		fps_update_accum += delta
		if fps_update_accum >= 0.2:
			fps_update_accum = 0.0
			var fps := Engine.get_frames_per_second()
			var ms := (1000.0 / float(max(1, fps)))
			fps_label.text = "FPS: %d  |  %.1f ms" % [fps, ms]
			if fps >= 100:
				fps_label.add_theme_color_override("font_color", Color(0.35, 0.96, 0.58))
			elif fps >= 60:
				fps_label.add_theme_color_override("font_color", Color(0.96, 0.82, 0.25))
			else:
				fps_label.add_theme_color_override("font_color", Color(0.98, 0.35, 0.35))

	if damage_flash_alpha > 0.0:
		damage_flash_alpha = maxf(0.0, damage_flash_alpha - delta * 2.2)
		damage_flash.color = Color(damage_flash_color.r, damage_flash_color.g, damage_flash_color.b, damage_flash_alpha)

	if hit_callout_timer > 0.0:
		hit_callout_timer -= delta
		if hit_callout_timer <= 0.0:
			hit_callout_label.visible = false

func update_player_stats(shield: float, health: float, ammo: int, max_ammo: int, reloading: bool, weapon_name: String, is_scoped_ads: bool, crosshair_spread: float) -> void:
	shield_bar.value = shield
	health_bar.value = health
	shield_text.text = "SHIELD %d   |   HP %d" % [int(ceil(shield)), int(ceil(health))]
	weapon_label.text = weapon_name
	ammo_label.text = "RELOADING..." if reloading else "%d / %d" % [ammo, max_ammo]
	reticle.spread = crosshair_spread
	reticle.is_scoped = is_scoped_ads
	reticle.queue_redraw()

func update_round_state(phase: String, _round_num: int, score_p0: int, score_p1: int, timer_left: float, _weapon_name: String, banner: String) -> void:
	score_p0_lbl.text = "YOU  %d" % score_p0
	score_p1_lbl.text = "%d  OPP" % score_p1
	if phase == "OVERTIME":
		timer_label.text = "OT"
		timer_label.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
	elif phase == "PRE_ROUND":
		timer_label.text = "%.1f" % timer_left
		timer_label.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
	else:
		timer_label.text = "%.1f" % timer_left
		timer_label.add_theme_color_override("font_color", Color.WHITE)
	banner_label.text = banner

func update_overtime_progress(active: bool, p0_frac: float, _p1_frac: float) -> void:
	ot_container.visible = active
	ot_bar.value = p0_frac * 100.0

func flash_hitmarker(was_headshot: bool, shield_broken: bool, damage: float) -> void:
	reticle.hit_timer = 0.16
	if was_headshot:
		reticle.hit_color = Color(1.0, 0.25, 0.25)
		hit_callout_label.text = "HEADSHOT  -%d" % int(damage)
		hit_callout_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		hit_callout_label.visible = true
		hit_callout_timer = 0.45
	elif shield_broken:
		reticle.hit_color = Color(0.22, 0.85, 1.0)
		hit_callout_label.text = "SHIELD BROKEN!"
		hit_callout_label.add_theme_color_override("font_color", Color(0.22, 0.85, 1.0))
		hit_callout_label.visible = true
		hit_callout_timer = 0.55
	else:
		reticle.hit_color = Color.WHITE
	reticle.queue_redraw()

func flash_damage_taken(_amount: float, shield_broken: bool) -> void:
	if shield_broken:
		damage_flash_color = Color(0.22, 0.78, 1.0)
		damage_flash_alpha = 0.36
	else:
		damage_flash_color = Color(0.95, 0.16, 0.18)
		damage_flash_alpha = 0.24

func push_event_log(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.98, 0.92))
	feed_container.add_child(lbl)
	if feed_container.get_child_count() > 5:
		feed_container.get_child(0).queue_free()
	get_tree().create_timer(5.5).timeout.connect(func():
		if is_instance_valid(lbl):
			lbl.queue_free()
	)
