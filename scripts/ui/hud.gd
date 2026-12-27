extends CanvasLayer
class_name GameHUD

# Polished Arena FPS HUD:
# - Compact dark top pill with Blue/Orange score blocks & crisp mode label (drops Tab hint after round 1)
# - Thickened bottom-left Shield & HP bars with numeric values inside subtle dark backing card
# - Large bottom-right Ammo readout with amber/red low-ammo flash & clear reload state
# - Neutral FPS readout on subtle dark chip (F1 toggles)
# - Crisp 1px dark-outlined 4-bar crosshair + hitmarker + sniper scope
# - Auto-sizing Tab Scoreboard with dimmed backdrop, Blue vs. Orange team sections, alive/dead status & ping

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
			draw_rect(Rect2(0, 0, size.x, c.y - radius), Color(0, 0, 0, 0.96))
			draw_rect(Rect2(0, c.y + radius, size.x, size.y - (c.y + radius)), Color(0, 0, 0, 0.96))
			draw_rect(Rect2(0, c.y - radius, c.x - radius, radius * 2.0), Color(0, 0, 0, 0.96))
			draw_rect(Rect2(c.x + radius, c.y - radius, size.x - (c.x + radius), radius * 2.0), Color(0, 0, 0, 0.96))
			draw_arc(c, radius, 0.0, TAU, 96, Color(0.08, 0.10, 0.14, 1.0), 8.0, true)
			draw_line(Vector2(c.x - radius, c.y), Vector2(c.x + radius, c.y), Color(0.1, 0.9, 1.0, 0.7), 1.2)
			draw_line(Vector2(c.x, c.y - radius), Vector2(c.x, c.y + radius), Color(0.1, 0.9, 1.0, 0.7), 1.2)
			draw_circle(c, 2.2, Color(1.0, 0.25, 0.25, 0.95))
		else:
			var gap := clampf(spread, 4.0, 30.0)
			var line_len := 8.0
			var thickness := 2.0
			var col := Color(0.96, 1.0, 0.98, 0.96)
			var outline := Color(0.0, 0.0, 0.0, 0.88)

			# Crisp 1px dark outline around each crosshair bar
			var rects: Array[Rect2] = [
				Rect2(c.x - gap - line_len, c.y - thickness * 0.5, line_len, thickness),
				Rect2(c.x + gap, c.y - thickness * 0.5, line_len, thickness),
				Rect2(c.x - thickness * 0.5, c.y - gap - line_len, thickness, line_len),
				Rect2(c.x - thickness * 0.5, c.y + gap, thickness, line_len)
			]
			for r in rects:
				draw_rect(r.grow(1.0), outline)
			for r in rects:
				draw_rect(r, col)

			# Center dot with 1px dark outline
			draw_rect(Rect2(c.x - 2.0, c.y - 2.0, 4.0, 4.0), outline)
			draw_rect(Rect2(c.x - 1.0, c.y - 1.0, 2.0, 2.0), col)

		if hit_timer > 0.0:
			var alpha := clampf(hit_timer / 0.14, 0.0, 1.0)
			var hc := Color(hit_color.r, hit_color.g, hit_color.b, alpha)
			draw_line(c + Vector2(-12, -12), c + Vector2(-5, -5), hc, 2.4)
			draw_line(c + Vector2(12, -12), c + Vector2(5, -5), hc, 2.4)
			draw_line(c + Vector2(-12, 12), c + Vector2(-5, 5), hc, 2.4)
			draw_line(c + Vector2(12, 12), c + Vector2(5, 5), hc, 2.4)

class VitalsCanvas extends Control:
	var shield_val: float = 100.0
	var max_shield: float = 100.0
	var health_val: float = 50.0
	var max_health: float = 50.0

	func _draw() -> void:
		var has_shield := max_shield > 0.0
		var card_h := 70.0 if has_shield else 42.0
		var card_y := 70.0 - card_h

		# Subtle dark backing frame
		draw_rect(Rect2(0.0, card_y, 304.0, card_h), Color(0.05, 0.07, 0.11, 0.78))
		draw_rect(Rect2(0.0, card_y, 304.0, card_h), Color(0.22, 0.28, 0.38, 0.72), false, 1.0)

		var icon_x := 20.0
		var bar_x := 38.0
		var bar_w := 206.0
		var font := ThemeDB.fallback_font

		if has_shield:
			var sy := card_y + 21.0
			var shield_frac := clampf(shield_val / max_shield, 0.0, 1.0)
			var shield_pts := PackedVector2Array([
				Vector2(icon_x, sy - 8.5),
				Vector2(icon_x + 8.0, sy - 5.2),
				Vector2(icon_x + 7.0, sy + 2.8),
				Vector2(icon_x, sy + 9.0),
				Vector2(icon_x - 7.0, sy + 2.8),
				Vector2(icon_x - 8.0, sy - 5.2)
			])
			var sh_col := Color(0.22, 0.78, 1.0, 0.96) if shield_frac > 0.01 else Color(0.32, 0.42, 0.52, 0.65)
			draw_colored_polygon(shield_pts, sh_col)

			draw_rect(Rect2(bar_x, sy - 6.0, bar_w, 12.0), Color(0.02, 0.04, 0.07, 0.75))
			draw_rect(Rect2(bar_x, sy - 6.0, bar_w * shield_frac, 12.0), Color(0.22, 0.78, 1.0, 0.95))
			draw_rect(Rect2(bar_x, sy - 6.0, bar_w, 12.0), Color(0.18, 0.26, 0.36, 0.8), false, 1.0)
			if font:
				draw_string(font, Vector2(bar_x + bar_w + 10.0, sy + 5.0), str(int(ceil(shield_val))), HORIZONTAL_ALIGNMENT_LEFT, 44.0, 15, Color(0.60, 0.88, 1.0))

		var hy := card_y + (49.0 if has_shield else 21.0)
		var health_frac := clampf(health_val / maxf(1.0, max_health), 0.0, 1.0)
		var hp_col := Color(0.95, 0.97, 0.99, 0.96) if health_frac > 0.4 else Color(0.95, 0.28, 0.30, 0.98)
		draw_rect(Rect2(icon_x - 2.4, hy - 7.0, 4.8, 14.0), hp_col)
		draw_rect(Rect2(icon_x - 7.0, hy - 2.4, 14.0, 4.8), hp_col)

		draw_rect(Rect2(bar_x, hy - 5.0, bar_w, 10.0), Color(0.02, 0.04, 0.07, 0.75))
		draw_rect(Rect2(bar_x, hy - 5.0, bar_w * health_frac, 10.0), hp_col)
		draw_rect(Rect2(bar_x, hy - 5.0, bar_w, 10.0), Color(0.18, 0.26, 0.36, 0.8), false, 1.0)
		if font:
			draw_string(font, Vector2(bar_x + bar_w + 10.0, hy + 5.0), str(int(ceil(health_val))), HORIZONTAL_ALIGNMENT_LEFT, 44.0, 15, hp_col)

const COL_TEAM_A := Color(0.20, 0.66, 0.92)
const COL_TEAM_B := Color(0.92, 0.54, 0.14)
const COL_LOW_AMMO := Color(0.96, 0.26, 0.28)
const COL_WARN_AMMO := Color(0.96, 0.72, 0.20)
const MAX_KILLFEED_LINES: int = 4

var reticle: ReticleCanvas
var vitals: VitalsCanvas
var damage_flash: ColorRect
var damage_flash_alpha: float = 0.0
var damage_flash_color: Color = Color(0.95, 0.15, 0.15)

var team_score_row: HBoxContainer
var score_p0_lbl: Label
var score_p1_lbl: Label
var timer_label: Label
var ffa_pill_label: Label
var mode_sub_label: Label
var banner_label: Label
var weapon_label: Label
var ammo_label: Label
var reload_badge: Label
var interact_chip: PanelContainer
var interact_label: Label
var ot_container: VBoxContainer
var ot_label: Label
var ot_bar: ProgressBar

var low_ammo_pulse: float = 0.0
var is_low_ammo: bool = false
var is_reloading_ui: bool = false
var match_elapsed_ui: float = 0.0

# Killfeed
var killfeed_box: VBoxContainer
var killfeed_entries: Array[Dictionary] = []

# Tab Scoreboard
var scoreboard_overlay: Control
var scoreboard_title: Label
var scoreboard_scores_lbl: Label
var scoreboard_rows_box: VBoxContainer
var cached_mode_name: String = "1v1 Duel"
var cached_team_mode: String = "2_team"
var cached_score_limit: int = 7
var cached_score_a: int = 0
var cached_score_b: int = 0

var fps_chip: PanelContainer
var fps_label: Label
var show_fps_counter: bool = false
var fps_update_accum: float = 0.0

func _ready() -> void:
	_build_hud()
	visible = false

func _style_shadow_label(lbl: Label, font_size: int, col: Color) -> void:
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)

func _make_score_block(col: Color) -> Array:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(46, 36)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(col.r, col.g, col.b, 0.24)
	s.border_color = col
	s.border_width_bottom = 3
	s.set_corner_radius_all(5)
	s.content_margin_left = 10
	s.content_margin_right = 10
	panel.add_theme_stylebox_override("panel", s)

	var lbl := Label.new()
	lbl.text = "0"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_shadow_label(lbl, 24, Color.WHITE)
	panel.add_child(lbl)
	return [panel, lbl]

func _build_hud() -> void:
	damage_flash = ColorRect.new()
	damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_flash.color = Color(0.95, 0.15, 0.15, 0.0)
	add_child(damage_flash)

	reticle = ReticleCanvas.new()
	reticle.set_anchors_preset(Control.PRESET_FULL_RECT)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(reticle)

	# Neutral FPS counter on subtle dark chip (top-left, F1 toggles)
	fps_chip = PanelContainer.new()
	fps_chip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fps_chip.offset_left = 16
	fps_chip.offset_top = 14
	fps_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fps_s := StyleBoxFlat.new()
	fps_s.bg_color = Color(0.05, 0.07, 0.11, 0.78)
	fps_s.border_color = Color(0.22, 0.28, 0.38, 0.65)
	fps_s.set_border_width_all(1)
	fps_s.set_corner_radius_all(5)
	fps_s.content_margin_left = 10
	fps_s.content_margin_right = 10
	fps_s.content_margin_top = 4
	fps_s.content_margin_bottom = 4
	fps_chip.add_theme_stylebox_override("panel", fps_s)
	fps_chip.visible = show_fps_counter
	add_child(fps_chip)

	fps_label = Label.new()
	fps_label.text = "0 FPS"
	fps_label.add_theme_font_size_override("font_size", 12)
	fps_label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95))
	fps_chip.add_child(fps_label)

	# Top-center compact dark pill with Blue/Orange score blocks & readable mode subtitle
	var top_anchor := CenterContainer.new()
	top_anchor.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_anchor.offset_top = 14
	top_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_anchor)

	var top_vbox := VBoxContainer.new()
	top_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	top_vbox.add_theme_constant_override("separation", 5)
	top_anchor.add_child(top_vbox)

	var top_pill := PanelContainer.new()
	var pill_s := StyleBoxFlat.new()
	pill_s.bg_color = Color(0.05, 0.07, 0.11, 0.84)
	pill_s.border_color = Color(0.22, 0.28, 0.38, 0.78)
	pill_s.set_border_width_all(1)
	pill_s.set_corner_radius_all(8)
	pill_s.content_margin_left = 10
	pill_s.content_margin_right = 10
	pill_s.content_margin_top = 6
	pill_s.content_margin_bottom = 6
	top_pill.add_theme_stylebox_override("panel", pill_s)
	top_vbox.add_child(top_pill)

	var pill_inner := VBoxContainer.new()
	pill_inner.alignment = BoxContainer.ALIGNMENT_CENTER
	top_pill.add_child(pill_inner)

	team_score_row = HBoxContainer.new()
	team_score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	team_score_row.add_theme_constant_override("separation", 14)
	pill_inner.add_child(team_score_row)

	var b0 := _make_score_block(COL_TEAM_A)
	score_p0_lbl = b0[1]
	team_score_row.add_child(b0[0])

	timer_label = Label.new()
	timer_label.text = "1:00"
	timer_label.custom_minimum_size = Vector2(72, 0)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(timer_label, 22, Color(0.96, 0.97, 0.99))
	team_score_row.add_child(timer_label)

	var b1 := _make_score_block(COL_TEAM_B)
	score_p1_lbl = b1[1]
	team_score_row.add_child(b1[0])

	ffa_pill_label = Label.new()
	ffa_pill_label.text = ""
	ffa_pill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ffa_pill_label.visible = false
	_style_shadow_label(ffa_pill_label, 16, Color(0.96, 0.97, 0.99))
	pill_inner.add_child(ffa_pill_label)

	mode_sub_label = Label.new()
	mode_sub_label.text = ""
	mode_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(mode_sub_label, 13, Color(0.90, 0.94, 0.98))
	top_vbox.add_child(mode_sub_label)

	# Overtime / KOTH capture bar
	ot_container = VBoxContainer.new()
	ot_container.visible = false
	top_vbox.add_child(ot_container)
	ot_label = Label.new()
	ot_label.text = "OVERTIME"
	ot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(ot_label, 13, Color(0.96, 0.62, 0.04))
	ot_container.add_child(ot_label)
	ot_bar = ProgressBar.new()
	ot_bar.max_value = 100.0
	ot_bar.show_percentage = false
	ot_bar.custom_minimum_size = Vector2(210, 8)
	ot_container.add_child(ot_bar)

	# Top-right 4-line Killfeed
	killfeed_box = VBoxContainer.new()
	killfeed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	killfeed_box.offset_right = -20
	killfeed_box.offset_left = -420
	killfeed_box.offset_top = 18
	killfeed_box.offset_bottom = 148
	killfeed_box.add_theme_constant_override("separation", 4)
	killfeed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(killfeed_box)

	# Center round/respawn banner
	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_CENTER)
	banner_label.offset_left = -360
	banner_label.offset_right = 360
	banner_label.offset_top = -150
	banner_label.offset_bottom = -95
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(banner_label, 28, Color(0.98, 0.96, 0.88))
	add_child(banner_label)

	# Interact prompt chip beneath crosshair ([E] Drive Cart / Ride Zipline)
	var ip_center := CenterContainer.new()
	ip_center.set_anchors_preset(Control.PRESET_CENTER)
	ip_center.offset_left = -180
	ip_center.offset_right = 180
	ip_center.offset_top = 48
	ip_center.offset_bottom = 86
	ip_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ip_center)

	interact_chip = PanelContainer.new()
	interact_chip.visible = false
	var ips := StyleBoxFlat.new()
	ips.bg_color = Color(0.05, 0.07, 0.11, 0.84)
	ips.border_color = COL_TEAM_A
	ips.set_border_width_all(1)
	ips.set_corner_radius_all(5)
	ips.content_margin_left = 12
	ips.content_margin_right = 12
	ips.content_margin_top = 5
	ips.content_margin_bottom = 5
	interact_chip.add_theme_stylebox_override("panel", ips)
	ip_center.add_child(interact_chip)

	interact_label = Label.new()
	interact_label.text = ""
	interact_label.add_theme_font_size_override("font_size", 13)
	interact_label.add_theme_color_override("font_color", Color.WHITE)
	interact_chip.add_child(interact_label)

	# Bottom-left Vitals card (thick bars + numeric readouts)
	vitals = VitalsCanvas.new()
	vitals.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vitals.offset_left = 24
	vitals.offset_bottom = -24
	vitals.offset_top = -94
	vitals.offset_right = 330
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vitals)

	# Bottom-right Weapon & Ammo card (matching dark backing frame)
	var wep_card := PanelContainer.new()
	wep_card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wep_card.offset_right = -24
	wep_card.offset_bottom = -24
	wep_card.offset_left = -256
	wep_card.offset_top = -104
	wep_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ws := StyleBoxFlat.new()
	ws.bg_color = Color(0.05, 0.07, 0.11, 0.78)
	ws.border_color = Color(0.22, 0.28, 0.38, 0.72)
	ws.set_border_width_all(1)
	ws.set_corner_radius_all(6)
	ws.content_margin_left = 14
	ws.content_margin_right = 14
	ws.content_margin_top = 8
	ws.content_margin_bottom = 8
	wep_card.add_theme_stylebox_override("panel", ws)
	add_child(wep_card)

	var wep_box := VBoxContainer.new()
	wep_box.alignment = BoxContainer.ALIGNMENT_CENTER
	wep_box.add_theme_constant_override("separation", 2)
	wep_card.add_child(wep_box)

	var ammo_row := HBoxContainer.new()
	ammo_row.alignment = BoxContainer.ALIGNMENT_END
	ammo_row.add_theme_constant_override("separation", 8)
	wep_box.add_child(ammo_row)

	reload_badge = Label.new()
	reload_badge.text = "RELOADING"
	reload_badge.visible = false
	_style_shadow_label(reload_badge, 12, COL_WARN_AMMO)
	ammo_row.add_child(reload_badge)

	ammo_label = Label.new()
	ammo_label.text = "30 / 30"
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_shadow_label(ammo_label, 38, Color.WHITE)
	ammo_row.add_child(ammo_label)

	weapon_label = Label.new()
	weapon_label.text = "ASSAULT RIFLE"
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_shadow_label(weapon_label, 12, Color(0.75, 0.82, 0.90))
	wep_box.add_child(weapon_label)

	_build_scoreboard_overlay()

func _build_scoreboard_overlay() -> void:
	scoreboard_overlay = Control.new()
	scoreboard_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	scoreboard_overlay.visible = false
	scoreboard_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scoreboard_overlay)

	# Darker backdrop scrim so arena ramp never bleeds through
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.04, 0.07, 0.54)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scoreboard_overlay.add_child(scrim)

	# Auto-sizing centered container (fits exact player count, zero empty bottom box!)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scoreboard_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(680, 0)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.07, 0.11, 0.95)
	s.border_color = Color(0.24, 0.30, 0.42, 0.92)
	s.set_border_width_all(1)
	s.set_corner_radius_all(10)
	s.content_margin_left = 20
	s.content_margin_right = 20
	s.content_margin_top = 16
	s.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", s)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)

	scoreboard_title = Label.new()
	scoreboard_title.text = "1V1 DUEL  ·  FIRST TO 7"
	scoreboard_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_shadow_label(scoreboard_title, 18, Color(0.95, 0.97, 1.0))
	hdr.add_child(scoreboard_title)

	scoreboard_scores_lbl = Label.new()
	scoreboard_scores_lbl.text = ""
	_style_shadow_label(scoreboard_scores_lbl, 16, COL_TEAM_A)
	hdr.add_child(scoreboard_scores_lbl)

	var col_hdr := _make_sb_row("PLAYER", "STATUS", "SCORE", "K", "D", "WEAPON", "PING", Color(0.56, 0.64, 0.74), false, true)
	vbox.add_child(col_hdr)

	scoreboard_rows_box = VBoxContainer.new()
	scoreboard_rows_box.add_theme_constant_override("separation", 5)
	vbox.add_child(scoreboard_rows_box)

func _make_sb_row(col_name: String, col_status: String, col_score: String, col_k: String, col_d: String, col_wep: String, col_ping: String, text_col: Color, highlight: bool, is_header: bool = false, alive_state: bool = true) -> Control:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	if is_header:
		sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	elif highlight:
		sb.bg_color = Color(0.14, 0.25, 0.36, 0.82)
		sb.border_color = COL_TEAM_A
		sb.border_width_left = 3
	else:
		sb.bg_color = Color(0.09, 0.12, 0.18, 0.72) if alive_state else Color(0.07, 0.09, 0.13, 0.50)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	panel.add_child(h)

	var specs := [
		[col_name, 180, HORIZONTAL_ALIGNMENT_LEFT],
		[col_status, 62, HORIZONTAL_ALIGNMENT_CENTER],
		[col_score, 54, HORIZONTAL_ALIGNMENT_CENTER],
		[col_k, 38, HORIZONTAL_ALIGNMENT_CENTER],
		[col_d, 38, HORIZONTAL_ALIGNMENT_CENTER],
		[col_wep, 140, HORIZONTAL_ALIGNMENT_RIGHT],
		[col_ping, 54, HORIZONTAL_ALIGNMENT_RIGHT]
	]
	for i in range(specs.size()):
		var sp: Array = specs[i]
		var lbl := Label.new()
		lbl.text = str(sp[0])
		lbl.custom_minimum_size = Vector2(int(sp[1]), 0)
		lbl.horizontal_alignment = sp[2]
		lbl.add_theme_font_size_override("font_size", 11 if is_header else 13)
		var c := text_col
		if not is_header and i == 1:
			c = Color(0.28, 0.88, 0.54) if alive_state else Color(0.75, 0.32, 0.34)
		elif not is_header and i == 6:
			c = Color(0.60, 0.68, 0.76)
		elif not alive_state and not is_header:
			c = Color(text_col.r, text_col.g, text_col.b, 0.55)
		lbl.add_theme_color_override("font_color", c)
		h.add_child(lbl)
	return panel

func set_fps_visible(enabled: bool) -> void:
	show_fps_counter = enabled
	if fps_chip:
		fps_chip.visible = enabled

func set_interact_prompt(txt: String) -> void:
	if interact_chip and interact_label:
		interact_label.text = txt
		interact_chip.visible = not txt.is_empty()

func clear_killfeed() -> void:
	match_elapsed_ui = 0.0
	for entry in killfeed_entries:
		if is_instance_valid(entry["label"]):
			entry["label"].queue_free()
	killfeed_entries.clear()

func _process(delta: float) -> void:
	if visible:
		match_elapsed_ui += delta

	if show_fps_counter and fps_label:
		fps_update_accum += delta
		if fps_update_accum >= 0.25:
			fps_update_accum = 0.0
			var fps := Engine.get_frames_per_second()
			var ms := 1000.0 / float(max(1, fps))
			fps_label.text = "%d FPS  ·  %.1f ms" % [fps, ms]

	if damage_flash_alpha > 0.0:
		damage_flash_alpha = maxf(0.0, damage_flash_alpha - delta * 2.5)
		damage_flash.color = Color(damage_flash_color.r, damage_flash_color.g, damage_flash_color.b, damage_flash_alpha)

	if is_low_ammo and not is_reloading_ui and ammo_label:
		low_ammo_pulse += delta * 7.5
		var t := 0.5 + 0.5 * sin(low_ammo_pulse)
		ammo_label.add_theme_color_override("font_color", COL_LOW_AMMO.lerp(Color(1.0, 0.72, 0.72), t))

	if visible and scoreboard_overlay:
		scoreboard_overlay.visible = Input.is_key_pressed(KEY_TAB)

	var i := killfeed_entries.size() - 1
	while i >= 0:
		killfeed_entries[i]["ttl"] -= delta
		var ttl: float = killfeed_entries[i]["ttl"]
		var lbl: Label = killfeed_entries[i]["label"]
		if ttl <= 0.0:
			if is_instance_valid(lbl):
				lbl.queue_free()
			killfeed_entries.remove_at(i)
		elif ttl < 1.0 and is_instance_valid(lbl):
			lbl.modulate.a = clampf(ttl, 0.0, 1.0)
		i -= 1

func update_player_stats(shield: float, max_shield: float, health: float, max_health: float, ammo: int, max_ammo: int, reloading: bool, weapon_name: String, is_scoped_ads: bool, crosshair_spread: float) -> void:
	vitals.shield_val = shield
	vitals.max_shield = max_shield
	vitals.health_val = health
	vitals.max_health = max_health
	vitals.queue_redraw()

	weapon_label.text = weapon_name.to_upper()
	is_reloading_ui = reloading
	reload_badge.visible = reloading

	var frac := float(ammo) / float(maxi(1, max_ammo))
	if reloading:
		is_low_ammo = false
		ammo_label.text = "-- / %d" % max_ammo
		ammo_label.add_theme_color_override("font_color", COL_WARN_AMMO)
	else:
		ammo_label.text = "%d / %d" % [ammo, max_ammo]
		if ammo == 0 or frac <= 0.20:
			is_low_ammo = true
			ammo_label.add_theme_color_override("font_color", COL_LOW_AMMO)
		elif frac <= 0.35:
			is_low_ammo = false
			ammo_label.add_theme_color_override("font_color", COL_WARN_AMMO)
		else:
			is_low_ammo = false
			ammo_label.add_theme_color_override("font_color", Color.WHITE)

	reticle.spread = crosshair_spread
	reticle.is_scoped = is_scoped_ads
	reticle.queue_redraw()

func update_match_state(state: Dictionary) -> void:
	var phase := str(state.get("phase", "ACTIVE"))
	var team_mode := str(state.get("team_mode", "2_team"))
	var mode_name := str(state.get("mode_name", "1v1 Duel"))
	var round_num := int(state.get("round_num", 1))
	var score_a := int(state.get("score_a", 0))
	var score_b := int(state.get("score_b", 0))
	var score_limit := int(state.get("score_limit", 7))
	var timer_left := float(state.get("timer_left", 0.0))
	var banner := str(state.get("banner", ""))

	cached_mode_name = mode_name
	cached_team_mode = team_mode
	cached_score_limit = score_limit
	cached_score_a = score_a
	cached_score_b = score_b

	var time_str := ""
	if phase == "OVERTIME":
		time_str = "OT"
	elif phase == "PRE_ROUND":
		time_str = "%.1f" % timer_left
	else:
		var secs := int(ceil(timer_left))
		time_str = "%d:%02d" % [secs / 60, secs % 60]

	var show_tab_hint := (round_num <= 1 and match_elapsed_ui < 10.0)
	var tab_suffix := "  ·  TAB SCOREBOARD" if show_tab_hint else ""

	if team_mode == "ffa":
		team_score_row.visible = false
		ffa_pill_label.visible = true
		var rank := int(state.get("local_rank", 1))
		var my_sc := int(state.get("local_score", 0))
		var ldr_name := str(state.get("leader_name", ""))
		var ldr_sc := int(state.get("leader_score", 0))
		ffa_pill_label.text = "#%d YOU (%d)   ·   %s   ·   LEADER: %s (%d/%d)" % [rank, my_sc, time_str, ldr_name.to_upper(), ldr_sc, score_limit]
		mode_sub_label.text = "%s%s" % [mode_name.to_upper(), tab_suffix]
	else:
		team_score_row.visible = true
		ffa_pill_label.visible = false
		score_p0_lbl.text = str(score_a)
		score_p1_lbl.text = str(score_b)
		timer_label.text = time_str
		var tcol := Color(0.96, 0.62, 0.04) if (phase == "OVERTIME" or phase == "PRE_ROUND") else Color.WHITE
		timer_label.add_theme_color_override("font_color", tcol)
		mode_sub_label.text = "%s  ·  FIRST TO %d%s" % [mode_name.to_upper(), score_limit, tab_suffix]

	banner_label.text = banner

func update_scoreboard(rows: Array) -> void:
	if scoreboard_title:
		scoreboard_title.text = "%s  ·  FIRST TO %d" % [cached_mode_name.to_upper(), cached_score_limit]
	if scoreboard_scores_lbl:
		if cached_team_mode == "2_team":
			scoreboard_scores_lbl.text = "BLUE %d  -  %d ORANGE" % [cached_score_a, cached_score_b]
			scoreboard_scores_lbl.visible = true
		else:
			scoreboard_scores_lbl.visible = false
	if scoreboard_rows_box == null:
		return
	for c in scoreboard_rows_box.get_children():
		c.queue_free()

	if cached_team_mode == "2_team":
		var blue_rows: Array = []
		var orange_rows: Array = []
		for r in rows:
			if int(r["team"]) == 0:
				blue_rows.append(r)
			else:
				orange_rows.append(r)

		_add_sb_team_section("BLUE TEAM", COL_TEAM_A, blue_rows)
		var sep := Control.new()
		sep.custom_minimum_size = Vector2(0, 4)
		scoreboard_rows_box.add_child(sep)
		_add_sb_team_section("ORANGE TEAM", COL_TEAM_B, orange_rows)
	else:
		for r in rows:
			_add_sb_player_row(r, Color.WHITE if bool(r["is_local"]) else Color(0.86, 0.90, 0.96))

func _add_sb_team_section(title_txt: String, team_col: Color, team_rows: Array) -> void:
	var hdr := Label.new()
	hdr.text = title_txt
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", team_col)
	scoreboard_rows_box.add_child(hdr)
	for r in team_rows:
		_add_sb_player_row(r, Color.WHITE if bool(r["is_local"]) else team_col.lightened(0.25))

func _add_sb_player_row(r: Dictionary, text_col: Color) -> void:
	var is_alive := bool(r.get("alive", true))
	var is_bot := bool(r.get("is_bot", false))
	var status_txt := "ALIVE" if is_alive else "DEAD"
	var ping_txt := "BOT" if is_bot else ("LOCAL" if not NetworkManager.is_online_match else "24ms")
	var row_ui := _make_sb_row(
		str(r["name"]),
		status_txt,
		str(r["score"]),
		str(r["kills"]),
		str(r["deaths"]),
		str(r["weapon"]),
		ping_txt,
		text_col,
		bool(r["is_local"]),
		false,
		is_alive
	)
	scoreboard_rows_box.add_child(row_ui)

func update_overtime_progress(active: bool, label_text: String, progress_frac: float, owner_team: int = -1) -> void:
	ot_container.visible = active
	ot_label.text = label_text if not label_text.is_empty() else "OVERTIME"
	var col := Color(0.96, 0.62, 0.04)
	if owner_team == 0:
		col = COL_TEAM_A
	elif owner_team == 1:
		col = COL_TEAM_B
	ot_label.add_theme_color_override("font_color", col)
	ot_bar.value = clampf(progress_frac, 0.0, 1.0) * 100.0

func flash_hitmarker(was_headshot: bool, shield_broken: bool, _damage: float) -> void:
	reticle.hit_timer = 0.14
	if was_headshot:
		reticle.hit_color = Color(1.0, 0.25, 0.25)
	elif shield_broken:
		reticle.hit_color = Color(0.22, 0.85, 1.0)
	else:
		reticle.hit_color = Color.WHITE
	reticle.queue_redraw()

func flash_damage_taken(_amount: float, shield_broken: bool) -> void:
	damage_flash_color = Color(0.22, 0.78, 1.0) if shield_broken else Color(0.95, 0.16, 0.18)
	damage_flash_alpha = 0.28 if shield_broken else 0.18

func push_event_log(text: String, col: Color = Color(0.92, 0.95, 0.98)) -> void:
	if killfeed_box == null:
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_shadow_label(lbl, 13, col)
	killfeed_box.add_child(lbl)
	killfeed_entries.append({"label": lbl, "ttl": 5.0})

	while killfeed_entries.size() > MAX_KILLFEED_LINES:
		var oldest: Dictionary = killfeed_entries.pop_front()
		if is_instance_valid(oldest["label"]):
			oldest["label"].queue_free()
