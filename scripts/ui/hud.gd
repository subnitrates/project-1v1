extends CanvasLayer
class_name GameHUD

# Clean, boxless floating FPS HUD:
# - Custom vector Shield & Health icons + sleek floating bars (no heavy dark containers!)
# - Floating drop-shadowed Score & Timer at top center
# - Floating Weapon & Ammo readout at bottom right
# - Custom 4-bar crosshair + hitmarker + circular sniper scope
# - Hidden-by-default FPS counter toggled via F1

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

	func _draw() -> void:
		# Shield vector emblem (top row)
		var sx := 12.0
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

		# Floating sleek shield bar (no heavy outer box)
		var bar_x := 30.0
		var bar_w := 210.0
		draw_rect(Rect2(bar_x, sy - 4.0, bar_w, 8.0), Color(0.0, 0.0, 0.0, 0.42))
		draw_rect(Rect2(bar_x, sy - 4.0, bar_w * clampf(shield_frac, 0.0, 1.0), 8.0), Color(0.22, 0.78, 1.0, 0.95))

		# Health cross vector emblem (bottom row)
		var hy := 36.0
		var hp_col := Color(0.96, 0.97, 0.99, 0.95) if health_frac > 0.4 else Color(0.95, 0.28, 0.30, 0.95)
		draw_rect(Rect2(sx - 2.2, hy - 6.5, 4.4, 13.0), hp_col)
		draw_rect(Rect2(sx - 6.5, hy - 2.2, 13.0, 4.4), hp_col)

		# Floating sleek health bar
		draw_rect(Rect2(bar_x, hy - 3.0, bar_w * 0.72, 6.0), Color(0.0, 0.0, 0.0, 0.42))
		draw_rect(Rect2(bar_x, hy - 3.0, bar_w * 0.72 * clampf(health_frac, 0.0, 1.0), 6.0), hp_col)

var reticle: ReticleCanvas
var vitals: VitalsCanvas
var damage_flash: ColorRect
var damage_flash_alpha: float = 0.0
var damage_flash_color: Color = Color(0.95, 0.15, 0.15)

var score_p0_lbl: Label
var score_p1_lbl: Label
var timer_label: Label
var banner_label: Label
var weapon_label: Label
var ammo_label: Label
var ot_container: VBoxContainer
var ot_bar: ProgressBar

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

	# Floating top-left FPS Counter (hidden by default, F1 toggles)
	fps_label = Label.new()
	fps_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fps_label.offset_left = 18
	fps_label.offset_top = 14
	fps_label.text = "FPS 0"
	_style_shadow_label(fps_label, 13, Color(0.45, 0.96, 0.62))
	fps_label.visible = show_fps_counter
	add_child(fps_label)

	# Floating top-center Score & Timer (no dark box)
	var top_anchor := CenterContainer.new()
	top_anchor.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_anchor.offset_top = 18
	top_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_anchor)

	var top_vbox := VBoxContainer.new()
	top_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	top_anchor.add_child(top_vbox)

	var score_row := HBoxContainer.new()
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.add_theme_constant_override("separation", 22)
	top_vbox.add_child(score_row)

	score_p0_lbl = Label.new()
	score_p0_lbl.text = "0"
	_style_shadow_label(score_p0_lbl, 28, Color(0.22, 0.78, 1.0))
	score_row.add_child(score_p0_lbl)

	timer_label = Label.new()
	timer_label.text = "1:00"
	timer_label.custom_minimum_size = Vector2(72, 0)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(timer_label, 22, Color(0.96, 0.97, 0.99))
	score_row.add_child(timer_label)

	score_p1_lbl = Label.new()
	score_p1_lbl.text = "0"
	_style_shadow_label(score_p1_lbl, 28, Color(0.95, 0.56, 0.16))
	score_row.add_child(score_p1_lbl)

	# Overtime capture bar
	ot_container = VBoxContainer.new()
	ot_container.visible = false
	top_vbox.add_child(ot_container)
	var ot_lbl := Label.new()
	ot_lbl.text = "OVERTIME"
	ot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_shadow_label(ot_lbl, 12, Color(0.96, 0.62, 0.04))
	ot_container.add_child(ot_lbl)
	ot_bar = ProgressBar.new()
	ot_bar.max_value = 100.0
	ot_bar.show_percentage = false
	ot_bar.custom_minimum_size = Vector2(200, 6)
	ot_container.add_child(ot_bar)

	# Center round banner
	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_CENTER)
	banner_label.offset_left = -320
	banner_label.offset_right = 320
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

	# Floating bottom-right Weapon & Ammo (no heavy box)
	var wep_box := VBoxContainer.new()
	wep_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wep_box.offset_right = -32
	wep_box.offset_bottom = -26
	wep_box.offset_left = -260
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

func set_fps_visible(enabled: bool) -> void:
	show_fps_counter = enabled
	if fps_label:
		fps_label.visible = enabled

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

func update_player_stats(shield: float, health: float, ammo: int, max_ammo: int, reloading: bool, weapon_name: String, is_scoped_ads: bool, crosshair_spread: float) -> void:
	vitals.shield_frac = shield / 100.0
	vitals.health_frac = health / 50.0
	vitals.queue_redraw()
	weapon_label.text = weapon_name.to_upper()
	ammo_label.text = "RELOAD" if reloading else "%d / %d" % [ammo, max_ammo]
	reticle.spread = crosshair_spread
	reticle.is_scoped = is_scoped_ads
	reticle.queue_redraw()

func update_round_state(phase: String, _round_num: int, score_p0: int, score_p1: int, timer_left: float, _weapon_name: String, banner: String) -> void:
	score_p0_lbl.text = str(score_p0)
	score_p1_lbl.text = str(score_p1)
	if phase == "OVERTIME":
		timer_label.text = "OT"
		timer_label.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
	elif phase == "PRE_ROUND":
		timer_label.text = "%.1f" % timer_left
		timer_label.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
	else:
		var secs := int(ceil(timer_left))
		timer_label.text = "%d:%02d" % [secs / 60, secs % 60]
		timer_label.add_theme_color_override("font_color", Color.WHITE)
	banner_label.text = banner

func update_overtime_progress(active: bool, p0_frac: float, _p1_frac: float) -> void:
	ot_container.visible = active
	ot_bar.value = p0_frac * 100.0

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

func push_event_log(_text: String) -> void:
	pass
