extends CanvasLayer
class_name GameHUD

# Clean, boxless floating FPS HUD (Multi-Mode Ready):
# - Dynamically scaled Shield & Health bars (hides shield bar in 0-shield modes like Instagib)
# - Adaptive top header: 2-Team score bar OR FFA Rank/Leader pill
# - 4-line auto-fading top-right Killfeed
# - Hold-Tab Scoreboard overlay
# - Overtime & King of the Hill objective progress bar
# - Custom 4-bar crosshair + hitmarker + circular sniper scope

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
			draw_line(Vector2(c.x - radius, c.y), Vector2(c.x + radius, c.y), Color(0.1, 0.9, 1.0, 0.65), 1.2)
			draw_line(Vector2(c.x, c.y - radius), Vector2(c.x, c.y + radius), Color(0.1, 0.9, 1.0, 0.65), 1.2)
			draw_circle(c, 2.2, Color(1.0, 0.25, 0.25, 0.95))
		else:
			var gap := clampf(spread, 4.0, 30.0)
			var line_len := 7.0
			var col := Color(0.95, 1.0, 0.98, 0.92)
			var outline := Color(0.0, 0.0, 0.0, 0.55)
			draw_line(Vector2(c.x - gap - line_len, c.y), Vector2(c.x - gap, c.y), outline, 3.4)
			draw_line(Vector2(c.x + gap, c.y), Vector2(c.x + gap + line_len, c.y), outline, 3.4)
			draw_line(Vector2(c.x, c.y - gap - line_len), Vector2(c.x, c.y - gap), outline, 3.4)
			draw_line(Vector2(c.x, c.y + gap), Vector2(c.x, c.y + gap + line_len), outline, 3.4)

			draw_line(Vector2(c.x - gap - line_len, c.y), Vector2(c.x - gap, c.y), col, 1.8)
			draw_line(Vector2(c.x + gap, c.y), Vector2(c.x + gap + line_len, c.y), col, 1.8)
			draw_line(Vector2(c.x, c.y - gap - line_len), Vector2(c.x, c.y - gap), col, 1.8)
			draw_line(Vector2(c.x, c.y + gap), Vector2(c.x, c.y + gap + line_len), col, 1.8)
			draw_circle(c, 1.4, col)

		if hit_timer > 0.0:
			var alpha := clampf(hit_timer / 0.14, 0.0, 1.0)
			var hc := Color(hit_color.r, hit_color.g, hit_color.b, alpha)
			draw_line(c + Vector2(-12, -12), c + Vector2(-5, -5), hc, 2.2)
			draw_line(c + Vector2(12, -12), c + Vector2(5, -5), hc, 2.2)
			draw_line(c + Vector2(-12, 12), c + Vector2(-5, 5), hc, 2.2)
			draw_line(c + Vector2(12, 12), c + Vector2(5, 5), hc, 2.2)

class VitalsCanvas extends Control:
	var shield_frac: float = 1.0
	var health_frac: float = 1.0
	var has_shield: bool = true

	func _draw() -> void:
		var sx := 12.0
		var bar_x := 30.0
		var bar_w := 210.0

		if has_shield:
			var sy := 12.0
			var shield_pts := PackedVector2Array([
				Vector2(sx, sy - 8.0),
				Vector2(sx + 7.5, sy - 5.0),
				Vector2(sx + 6.5, sy + 2.5),
				Vector2(sx, sy + 8.5),
				Vector2(sx - 6.5, sy + 2.5),
				Vector2(sx - 7.5, sy - 5.0)
			])
			draw_colored_polygon(shield_pts, Color(0.22, 0.78, 1.0, 0.95))
			draw_rect(Rect2(bar_x, sy - 4.0, bar_w, 8.0), Color(0.0, 0.0, 0.0, 0.42))
			draw_rect(Rect2(bar_x, sy - 4.0, bar_w * clampf(shield_frac, 0.0, 1.0), 8.0), Color(0.22, 0.78, 1.0, 0.95))

		var hy := 36.0 if has_shield else 24.0
		var hp_col := Color(0.96, 0.97, 0.99, 0.95) if health_frac > 0.4 else Color(0.95, 0.28, 0.30, 0.95)
		draw_rect(Rect2(sx - 2.2, hy - 6.5, 4.4, 13.0), hp_col)
		draw_rect(Rect2(sx - 6.5, hy - 2.2, 13.0, 4.4), hp_col)

		var hp_w := bar_w * (0.72 if has_shield else 0.95)
		draw_rect(Rect2(bar_x, hy - 3.0, hp_w, 6.0), Color(0.0, 0.0, 0.0, 0.42))
		draw_rect(Rect2(bar_x, hy - 3.0, hp_w * clampf(health_frac, 0.0, 1.0), 6.0), hp_col)

const COL_TEAM_A := Color(0.20, 0.66, 0.92)
const COL_TEAM_B := Color(0.92, 0.54, 0.14)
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
var ot_container: VBoxContainer
var ot_label: Label
var ot_bar: ProgressBar

# Killfeed
var killfeed_box: VBoxContainer
var killfeed_entries: Array[Dictionary] = [] # { "label": Label, "ttl": float }

# Tab Scoreboard
var scoreboard_panel: PanelContainer
var scoreboard_title: Label
var scoreboard_rows_box: VBoxContainer
var cached_scoreboard: Array = []
var cached_mode_name: String = "1v1 Duel"
var cached_team_mode: String = "2_team"

var fps_label: Label
var show_fps_counter: bool = false
var fps_update_accum: float = 0.0

func _ready() -> void:
	_build_hud()
	visible = false

func _style_shadow_label(lbl: Label, font_size: int, col: Color) -> void:
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)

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

	# Floating top-left FPS Counter (F1 toggles)
	fps_label = Label.new()
	fps_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fps_label.offset_left = 18
	fps_label.offset_top = 14
	fps_label.text = "FPS 0"
	_style_shadow_label(fps_label, 13, Color(0.45, 0.96, 0.62))
	fps_label.visible = show_fps_counter
	add_child(fps_label)

	# Floating top-center Score & Timer
	var top_anchor := CenterContainer.new()
	top_anchor.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_anchor.offset_top = 16
	top_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_anchor)

	var top_vbox := VBoxContainer.new()
	top_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	top_vbox.add_theme_constant_override("separation", 4)
	top_anchor.add_child(top_vbox)

	team_score_row = HBoxContainer.new()
	team_score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	team_score_row.add_theme_constant_override("separation", 22)
	top_vbox.add_child(team_score_row)

	score_p0_lbl = Label.new()
	score_p0_lbl.text = "0"
	_style_shadow_label(score_p0_lbl, 28, COL_TEAM_A)
	team_score_row.add_child(score_p0_lbl)

	timer_label = Label.new()
	timer_label.text = "1:00"
	timer_label.custom_minimum_size = Vector2(76, 0)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(timer_label, 22, Color(0.96, 0.97, 0.99))
	team_score_row.add_child(timer_label)

	score_p1_lbl = Label.new()
	score_p1_lbl.text = "0"
	_style_shadow_label(score_p1_lbl, 28, COL_TEAM_B)
	team_score_row.add_child(score_p1_lbl)

	ffa_pill_label = Label.new()
	ffa_pill_label.text = ""
	ffa_pill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ffa_pill_label.visible = false
	_style_shadow_label(ffa_pill_label, 18, Color(0.96, 0.97, 0.99))
	top_vbox.add_child(ffa_pill_label)

	mode_sub_label = Label.new()
	mode_sub_label.text = ""
	mode_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(mode_sub_label, 11, Color(0.70, 0.78, 0.88))
	top_vbox.add_child(mode_sub_label)

	# Overtime / KOTH capture bar
	ot_container = VBoxContainer.new()
	ot_container.visible = false
	top_vbox.add_child(ot_container)
	ot_label = Label.new()
	ot_label.text = "OVERTIME"
	ot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(ot_label, 12, Color(0.96, 0.62, 0.04))
	ot_container.add_child(ot_label)
	ot_bar = ProgressBar.new()
	ot_bar.max_value = 100.0
	ot_bar.show_percentage = false
	ot_bar.custom_minimum_size = Vector2(210, 6)
	ot_container.add_child(ot_bar)

	# Top-right 4-line Killfeed
	killfeed_box = VBoxContainer.new()
	killfeed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	killfeed_box.offset_right = -24
	killfeed_box.offset_left = -420
	killfeed_box.offset_top = 18
	killfeed_box.offset_bottom = 140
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

	# Floating bottom-left Shield & Health vector HUD
	vitals = VitalsCanvas.new()
	vitals.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vitals.offset_left = 28
	vitals.offset_bottom = -28
	vitals.offset_top = -82
	vitals.offset_right = 290
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vitals)

	# Floating bottom-right Weapon & Ammo
	var wep_box := VBoxContainer.new()
	wep_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wep_box.offset_right = -32
	wep_box.offset_bottom = -26
	wep_box.offset_left = -280
	wep_box.offset_top = -94
	wep_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wep_box)

	ammo_label = Label.new()
	ammo_label.text = "30 / 30"
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_shadow_label(ammo_label, 34, Color.WHITE)
	wep_box.add_child(ammo_label)

	weapon_label = Label.new()
	weapon_label.text = "ASSAULT RIFLE"
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_shadow_label(weapon_label, 12, Color(0.75, 0.82, 0.90))
	wep_box.add_child(weapon_label)

	_build_scoreboard_overlay()

func _build_scoreboard_overlay() -> void:
	scoreboard_panel = PanelContainer.new()
	scoreboard_panel.set_anchors_preset(Control.PRESET_CENTER)
	scoreboard_panel.offset_left = -320
	scoreboard_panel.offset_right = 320
	scoreboard_panel.offset_top = -210
	scoreboard_panel.offset_bottom = 210
	scoreboard_panel.visible = false
	scoreboard_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.07, 0.11, 0.88)
	s.border_color = Color(0.22, 0.28, 0.38, 0.9)
	s.set_border_width_all(1)
	s.set_corner_radius_all(10)
	s.content_margin_left = 20
	s.content_margin_right = 20
	s.content_margin_top = 16
	s.content_margin_bottom = 16
	scoreboard_panel.add_theme_stylebox_override("panel", s)
	add_child(scoreboard_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	scoreboard_panel.add_child(vbox)

	scoreboard_title = Label.new()
	scoreboard_title.text = "SCOREBOARD"
	scoreboard_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(scoreboard_title, 18, Color(0.95, 0.97, 1.0))
	vbox.add_child(scoreboard_title)

	# Column header
	var hdr := _make_sb_row("PLAYER", "TEAM", "SCORE", "K", "D", "WEAPON", Color(0.60, 0.68, 0.78), false)
	vbox.add_child(hdr)

	scoreboard_rows_box = VBoxContainer.new()
	scoreboard_rows_box.add_theme_constant_override("separation", 4)
	vbox.add_child(scoreboard_rows_box)

func _make_sb_row(col_name: String, col_team: String, col_score: String, col_k: String, col_d: String, col_wep: String, text_col: Color, highlight: bool) -> Control:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.26, 0.38, 0.65) if highlight else Color(0.09, 0.12, 0.18, 0.55)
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
		[col_team, 64, HORIZONTAL_ALIGNMENT_CENTER],
		[col_score, 62, HORIZONTAL_ALIGNMENT_CENTER],
		[col_k, 42, HORIZONTAL_ALIGNMENT_CENTER],
		[col_d, 42, HORIZONTAL_ALIGNMENT_CENTER],
		[col_wep, 140, HORIZONTAL_ALIGNMENT_RIGHT]
	]
	for sp in specs:
		var lbl := Label.new()
		lbl.text = str(sp[0])
		lbl.custom_minimum_size = Vector2(int(sp[1]), 0)
		lbl.horizontal_alignment = sp[2]
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", text_col)
		h.add_child(lbl)
	return panel

func set_fps_visible(enabled: bool) -> void:
	show_fps_counter = enabled
	if fps_label:
		fps_label.visible = enabled

func clear_killfeed() -> void:
	for entry in killfeed_entries:
		if is_instance_valid(entry["label"]):
			entry["label"].queue_free()
	killfeed_entries.clear()

func _process(delta: float) -> void:
	if show_fps_counter and fps_label:
		fps_update_accum += delta
		if fps_update_accum >= 0.25:
			fps_update_accum = 0.0
			var fps := Engine.get_frames_per_second()
			var ms := 1000.0 / float(max(1, fps))
			fps_label.text = "%d FPS  (%.1f ms)" % [fps, ms]

	if damage_flash_alpha > 0.0:
		damage_flash_alpha = maxf(0.0, damage_flash_alpha - delta * 2.5)
		damage_flash.color = Color(damage_flash_color.r, damage_flash_color.g, damage_flash_color.b, damage_flash_alpha)

	# Hold Tab to show scoreboard when HUD is active
	if visible and scoreboard_panel:
		scoreboard_panel.visible = Input.is_key_pressed(KEY_TAB)

	# Fade out killfeed entries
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
	vitals.has_shield = max_shield > 0.0
	vitals.shield_frac = (shield / max_shield) if max_shield > 0.0 else 0.0
	vitals.health_frac = (health / max_health) if max_health > 0.0 else 0.0
	vitals.queue_redraw()
	weapon_label.text = weapon_name.to_upper()
	ammo_label.text = "RELOAD" if reloading else "%d / %d" % [ammo, max_ammo]
	reticle.spread = crosshair_spread
	reticle.is_scoped = is_scoped_ads
	reticle.queue_redraw()

func update_match_state(state: Dictionary) -> void:
	var phase := str(state.get("phase", "ACTIVE"))
	var team_mode := str(state.get("team_mode", "2_team"))
	var mode_name := str(state.get("mode_name", "1v1 Duel"))
	var score_a := int(state.get("score_a", 0))
	var score_b := int(state.get("score_b", 0))
	var score_limit := int(state.get("score_limit", 7))
	var timer_left := float(state.get("timer_left", 0.0))
	var banner := str(state.get("banner", ""))

	cached_mode_name = mode_name
	cached_team_mode = team_mode

	var time_str := ""
	if phase == "OVERTIME":
		time_str = "OT"
	elif phase == "PRE_ROUND":
		time_str = "%.1f" % timer_left
	else:
		var secs := int(ceil(timer_left))
		time_str = "%d:%02d" % [secs / 60, secs % 60]

	if team_mode == "ffa":
		team_score_row.visible = false
		ffa_pill_label.visible = true
		var rank := int(state.get("local_rank", 1))
		var my_sc := int(state.get("local_score", 0))
		var ldr_name := str(state.get("leader_name", ""))
		var ldr_sc := int(state.get("leader_score", 0))
		ffa_pill_label.text = "#%d YOU (%d)   |   %s   |   LEADER: %s (%d/%d)" % [rank, my_sc, time_str, ldr_name.to_upper(), ldr_sc, score_limit]
		mode_sub_label.text = "%s  -  HOLD TAB FOR SCOREBOARD" % mode_name.to_upper()
	else:
		team_score_row.visible = true
		ffa_pill_label.visible = false
		score_p0_lbl.text = str(score_a)
		score_p1_lbl.text = str(score_b)
		timer_label.text = time_str
		var tcol := Color(0.96, 0.62, 0.04) if (phase == "OVERTIME" or phase == "PRE_ROUND") else Color.WHITE
		timer_label.add_theme_color_override("font_color", tcol)
		mode_sub_label.text = "%s  (FIRST TO %d)  -  HOLD TAB FOR SCOREBOARD" % [mode_name.to_upper(), score_limit]

	banner_label.text = banner

func update_scoreboard(rows: Array) -> void:
	cached_scoreboard = rows
	if scoreboard_title:
		scoreboard_title.text = "%s  -  SCOREBOARD" % cached_mode_name.to_upper()
	if scoreboard_rows_box == null:
		return
	for c in scoreboard_rows_box.get_children():
		c.queue_free()
	for r in rows:
		var team_str := "FFA" if cached_team_mode == "ffa" else ("BLUE" if int(r["team"]) == 0 else "ORANGE")
		var col := Color.WHITE if bool(r["is_local"]) else (Color(0.85, 0.90, 0.96) if cached_team_mode == "ffa" else (COL_TEAM_A if int(r["team"]) == 0 else COL_TEAM_B))
		var row_ui := _make_sb_row(
			str(r["name"]),
			team_str,
			str(r["score"]),
			str(r["kills"]),
			str(r["deaths"]),
			str(r["weapon"]),
			col,
			bool(r["is_local"])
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
