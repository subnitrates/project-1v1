extends Node
class_name MatchManager

# First to 7 rounds (Bo13), 3s pre-round freeze, 60s round timer,
# Center Overtime Capture Zone when timer hits 0, shared weapon rotation every round.
# Supports both Offline Solo vs Bot and Seamless Online 1v1 via NetworkManager.

signal round_state_changed(phase: String, round_num: int, score_p0: int, score_p1: int, timer_left: float, weapon_name: String, banner_text: String)
signal overtime_progress_changed(active: bool, p0_progress: float, p1_progress: float)
signal match_finished(winner_slot: int, score_p0: int, score_p1: int)
signal event_logged(text: String)

const PlayerControllerScript := preload("res://scripts/player/player_controller.gd")

const ROUNDS_TO_WIN: int = 7
const FREEZE_DURATION: float = 3.0
const ROUND_DURATION: float = 60.0
const ROUND_END_DELAY: float = 2.4
const OT_CAPTURE_TIME: float = 5.0

enum Phase { IDLE, PRE_ROUND, ACTIVE, OVERTIME, ROUND_END, MATCH_END }

var phase: Phase = Phase.IDLE
var round_number: int = 0
var scores: Array[int] = [0, 0]
var phase_timer: float = 0.0
var last_countdown_sec: int = 4
var ot_progress: Array[float] = [0.0, 0.0]
var current_weapon_id: String = "assault_rifle"
var current_banner: String = ""
var local_slot: int = 0

var arena: Node3D
var players: Array = []

func _ready() -> void:
	NetworkManager.remote_state_received.connect(_on_remote_state)
	NetworkManager.remote_shot_received.connect(_on_remote_shot)
	NetworkManager.remote_hit_received.connect(_on_remote_hit)
	NetworkManager.remote_eliminated_received.connect(_on_remote_eliminated)

func start_solo_bot_match(p_arena: Node3D, bot_difficulty: int = 1, sensitivity: float = 0.0022, fov: float = 85.0) -> void:
	arena = p_arena
	local_slot = 0
	_clear_players()

	var p0 = PlayerControllerScript.new()
	p0.mouse_sensitivity = sensitivity
	p0.base_fov = fov
	p0.setup_player(0, true, false, bot_difficulty, false)
	arena.add_child(p0)

	var bot = PlayerControllerScript.new()
	bot.setup_player(1, false, true, bot_difficulty, false)
	bot.bot_target = p0
	arena.add_child(bot)

	players = [p0, bot]
	for p in players:
		p.died.connect(_on_player_died)

	scores = [0, 0]
	round_number = 0
	_start_next_round()

func start_online_match(p_arena: Node3D, p_local_slot: int, sensitivity: float = 0.0022, fov: float = 85.0) -> void:
	arena = p_arena
	local_slot = p_local_slot
	_clear_players()

	var p0 = PlayerControllerScript.new()
	var p1 = PlayerControllerScript.new()

	if local_slot == 0:
		p0.mouse_sensitivity = sensitivity
		p0.base_fov = fov
		p0.setup_player(0, true, false, 1, false)
		p1.setup_player(1, false, false, 1, true)
	else:
		p0.setup_player(0, false, false, 1, true)
		p1.mouse_sensitivity = sensitivity
		p1.base_fov = fov
		p1.setup_player(1, true, false, 1, false)

	arena.add_child(p0)
	arena.add_child(p1)
	players = [p0, p1]
	for p in players:
		p.died.connect(_on_player_died)

	scores = [0, 0]
	round_number = 0
	_start_next_round()

func get_local_player():
	for p in players:
		if p.is_local:
			return p
	return null

func get_remote_player():
	for p in players:
		if p.is_remote_networked:
			return p
	return null

func stop_match() -> void:
	phase = Phase.IDLE
	if arena:
		arena.set_overtime_active(false)
	_clear_players()

func _clear_players() -> void:
	for p in players:
		if is_instance_valid(p):
			p.queue_free()
	players.clear()

func _start_next_round() -> void:
	current_weapon_id = WeaponCatalog.get_weapon_for_round(round_number)
	round_number += 1
	ot_progress = [0.0, 0.0]
	last_countdown_sec = 4
	if arena:
		arena.set_overtime_active(false)

	for p in players:
		p.reset_for_round(arena.get_spawn_transform(p.slot), current_weapon_id)
		p.frozen = true

	phase = Phase.PRE_ROUND
	phase_timer = FREEZE_DURATION
	var w_def := WeaponCatalog.get_weapon(current_weapon_id)
	var w_name := str(w_def["short_name"])
	current_banner = "ROUND %d  |  %s" % [round_number, w_name.to_upper()]
	DiscordRPC.set_match_state(NetworkManager.is_online_match, round_number, scores[local_slot], scores[1 - local_slot], current_weapon_id, w_name)
	_emit_state()

func _process(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.MATCH_END:
		return

	match phase:
		Phase.PRE_ROUND:
			phase_timer -= delta
			var sec_left := int(ceil(phase_timer))
			if sec_left < last_countdown_sec and sec_left > 0:
				last_countdown_sec = sec_left
				SfxManager.play("countdown", -8.0)
			if phase_timer <= 0.0:
				phase = Phase.ACTIVE
				phase_timer = ROUND_DURATION
				current_banner = ""
				SfxManager.play("round_go", -7.0)
				for p in players:
					p.frozen = false
			_emit_state()

		Phase.ACTIVE:
			phase_timer -= delta
			if phase_timer <= 0.0:
				phase = Phase.OVERTIME
				phase_timer = 0.0
				current_banner = "OVERTIME: CAPTURE CENTER BRIDGE!"
				SfxManager.play("round_go", -5.0, 0.8)
				if arena:
					arena.set_overtime_active(true)
			_emit_state()

		Phase.OVERTIME:
			_process_overtime(delta)
			_emit_state()

		Phase.ROUND_END:
			phase_timer -= delta
			if phase_timer <= 0.0:
				if scores[0] >= ROUNDS_TO_WIN or scores[1] >= ROUNDS_TO_WIN:
					phase = Phase.MATCH_END
					var winner := 0 if scores[0] >= ROUNDS_TO_WIN else 1
					current_banner = "VICTORY" if winner == local_slot else "DEFEAT"
					match_finished.emit(winner, scores[local_slot], scores[1 - local_slot])
					_emit_state()
				else:
					_start_next_round()

func _process_overtime(delta: float) -> void:
	if not arena or players.size() < 2:
		return
	var p0_in: bool = players[0].alive and arena.is_in_overtime_zone(players[0].global_position)
	var p1_in: bool = players[1].alive and arena.is_in_overtime_zone(players[1].global_position)

	if p0_in and not p1_in:
		ot_progress[0] = minf(OT_CAPTURE_TIME, ot_progress[0] + delta)
		if ot_progress[0] >= OT_CAPTURE_TIME:
			_award_round(0, "OVERTIME CAPTURED" if local_slot == 0 else "OPPONENT CAPTURED OVERTIME")
	elif p1_in and not p0_in:
		ot_progress[1] = minf(OT_CAPTURE_TIME, ot_progress[1] + delta)
		if ot_progress[1] >= OT_CAPTURE_TIME:
			_award_round(1, "OVERTIME CAPTURED" if local_slot == 1 else "OPPONENT CAPTURED OVERTIME")

	overtime_progress_changed.emit(true, ot_progress[local_slot] / OT_CAPTURE_TIME, ot_progress[1 - local_slot] / OT_CAPTURE_TIME)

func _on_player_died(victim_slot: int, killer_slot: int, was_headshot: bool) -> void:
	if phase != Phase.ACTIVE and phase != Phase.OVERTIME:
		return
	if NetworkManager.is_online_match and victim_slot == local_slot:
		NetworkManager.send_eliminated(victim_slot, killer_slot, was_headshot)
	var winner_slot := 1 if victim_slot == 0 else 0
	var reason := "HEADSHOT" if (winner_slot == local_slot and was_headshot) else ("ROUND WON" if winner_slot == local_slot else "ELIMINATED")
	_award_round(winner_slot, reason)

func _on_remote_state(pos: Vector3, rot_y: float, head_x: float, sliding: bool) -> void:
	var rem = get_remote_player()
	if rem:
		rem.apply_remote_state(pos, rot_y, head_x, sliding)

func _on_remote_shot(from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	var rem = get_remote_player()
	if rem:
		rem.play_remote_shot(from_pos, to_pos, weapon_id)

func _on_remote_hit(damage: float, was_headshot: bool) -> void:
	var loc = get_local_player()
	if loc and loc.alive:
		loc.apply_damage(damage, 1 - local_slot, was_headshot)

func _on_remote_eliminated(victim_slot: int, _killer_slot: int, was_headshot: bool) -> void:
	if phase != Phase.ACTIVE and phase != Phase.OVERTIME:
		return
	var winner_slot := 1 if victim_slot == 0 else 0
	var reason := "HEADSHOT" if (winner_slot == local_slot and was_headshot) else ("ROUND WON" if winner_slot == local_slot else "ELIMINATED")
	_award_round(winner_slot, reason)

func _award_round(winner_slot: int, reason: String) -> void:
	scores[winner_slot] += 1
	phase = Phase.ROUND_END
	phase_timer = ROUND_END_DELAY
	current_banner = reason
	if winner_slot == local_slot:
		SfxManager.play("round_win", -6.0)
	else:
		SfxManager.play("round_loss", -6.0)
	if arena:
		arena.set_overtime_active(false)
	overtime_progress_changed.emit(false, 0.0, 0.0)
	var w_short := str(WeaponCatalog.get_weapon(current_weapon_id)["short_name"])
	DiscordRPC.set_match_state(NetworkManager.is_online_match, round_number, scores[local_slot], scores[1 - local_slot], current_weapon_id, w_short)
	_emit_state()

func _emit_state() -> void:
	var w_def := WeaponCatalog.get_weapon(current_weapon_id)
	var w_name := str(w_def["name"])
	var phase_name: String = str(Phase.keys()[phase])
	var my_score := scores[local_slot]
	var opp_score := scores[1 - local_slot]
	round_state_changed.emit(phase_name, round_number, my_score, opp_score, maxf(0.0, phase_timer), w_name, current_banner)
