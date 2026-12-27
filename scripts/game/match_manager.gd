extends Node
class_name MatchManager

# Generalized N-player & Multi-Mode Match Manager for Project 1v1.
# Drives two clean match loops from GameModeConfig:
# 1. "round": Pre-round freeze -> Active -> Overtime capture zone -> Round End -> Match End (1v1 Duel, Team Elimination)
# 2. "respawn": Active match timer + individual respawn timers + dynamic SpawnPoint scoring (TDM, FFA, Gun Game, Instagib, KOTH)

signal match_state_changed(state: Dictionary)
signal scoreboard_updated(rows: Array)
signal overtime_progress_changed(active: bool, label: String, progress_frac: float, owner_team: int)
signal match_finished(summary: Dictionary)
signal event_logged(text: String, color: Color)

const PlayerControllerScript := preload("res://scripts/player/player_controller.gd")
const GameModeConfigScript := preload("res://scripts/game/game_mode_config.gd")
const ROUND_END_DELAY: float = 2.4
const OT_CAPTURE_TIME: float = 5.0

enum Phase { IDLE, PRE_ROUND, ACTIVE, OVERTIME, ROUND_END, MATCH_END }

var config = null
var phase: Phase = Phase.IDLE
var round_number: int = 0
var phase_timer: float = 0.0
var last_countdown_sec: int = 4

var local_player_id: int = 0
var local_team: int = 0
var current_weapon_id: String = "assault_rifle"
var current_banner: String = ""

var arena: Node3D
var players_by_id: Dictionary = {} # player_id -> PlayerController
var player_stats: Dictionary = {} # player_id -> { id, name, team, kills, deaths, score, gun_tier, is_bot }
var team_scores: Dictionary = {0: 0, 1: 0}
var team_koth_accum: Dictionary = {0: 0.0, 1: 0.0}
var ot_progress: Dictionary = {0: 0.0, 1: 0.0}
var respawn_timers: Dictionary = {} # player_id -> float seconds remaining

# KOTH state
var hill_index: int = 0
var hill_rotate_timer: float = 45.0
var hill_owner_team: int = -1

func _ready() -> void:
	config = GameModeConfigScript.duel_1v1()
	NetworkManager.remote_state_received.connect(_on_remote_state)
	NetworkManager.remote_shot_received.connect(_on_remote_shot)
	NetworkManager.remote_hit_received.connect(_on_remote_hit)
	NetworkManager.remote_eliminated_received.connect(_on_remote_eliminated)
	NetworkManager.remote_respawn_received.connect(_on_remote_respawn)
	NetworkManager.room_peer_left.connect(_on_room_peer_left)
	NetworkManager.remote_toy_break_received.connect(_on_remote_toy_break)
	NetworkManager.remote_prop_state_received.connect(_on_remote_prop_state)
	NetworkManager.remote_cart_state_received.connect(_on_remote_cart_state)

func start_offline_match(p_arena: Node3D, p_config, player_name: String = "You", bot_difficulty: int = 1, sensitivity: float = 0.0022, fov: float = 85.0, local_start_team: int = 0) -> void:
	arena = p_arena
	config = p_config.duplicate_config()
	var total_est: int = 1 + (config.bot_roster.size() if not config.bot_roster.is_empty() else maxi(1, config.bot_fill_count))
	arena.load_map(config.map_id, total_est)
	if arena.has_method("reset_all_toys"):
		arena.reset_all_toys()
	_reset_match_containers()

	local_player_id = 0
	local_team = local_start_team if config.team_mode == "2_team" else 0

	var local_p = _spawn_player_node(0, 0, local_team, player_name, true, false, bot_difficulty, false, sensitivity, fov)
	players_by_id[0] = local_p

	var roster: Array = config.bot_roster
	if not roster.is_empty():
		var max_bots := clampi(roster.size(), 1, config.max_players - 1)
		for i in range(max_bots):
			var entry: Dictionary = roster[i]
			var bid := 100 + i
			var bslot := i + 1
			var bteam := int(entry.get("team", bslot % 2)) if config.team_mode == "2_team" else bslot
			var bdiff := clampi(int(entry.get("difficulty", bot_difficulty)), 0, 2)
			var bname := str(entry.get("name", "Bot %d" % (i + 1)))
			var bot = _spawn_player_node(bid, bslot, bteam, bname, false, true, bdiff, false, sensitivity, fov)
			players_by_id[bid] = bot
	else:
		var bot_count: int = config.bot_fill_count
		if bot_count <= 0:
			bot_count = 1
		bot_count = clampi(bot_count, 1, config.max_players - 1)

		for i in range(bot_count):
			var bid := 100 + i
			var bslot := i + 1
			var bteam := (bslot % 2) if config.team_mode == "2_team" else bslot
			var bname := "Bot %d" % (i + 1)
			var bot = _spawn_player_node(bid, bslot, bteam, bname, false, true, bot_difficulty, false, sensitivity, fov)
			players_by_id[bid] = bot

	_begin_match()

func start_online_room_match(p_arena: Node3D, room_data: Dictionary, sensitivity: float = 0.0022, fov: float = 85.0) -> void:
	arena = p_arena
	config = GameModeConfigScript.from_dict(room_data.get("mode_config", {}))
	var members_arr: Array = room_data.get("members", [])
	var bot_est: int = config.bot_roster.size() if not config.bot_roster.is_empty() else config.bot_fill_count
	arena.load_map(config.map_id, members_arr.size() + bot_est)
	if arena.has_method("reset_all_toys"):
		arena.reset_all_toys()
	_reset_match_containers()

	local_player_id = NetworkManager.local_peer_id
	var members: Array = room_data.get("members", [])

	for m in members:
		var pid: int = int(m.get("peer_id", 0))
		var mslot: int = int(m.get("slot", 0))
		var mteam: int = int(m.get("team", mslot % 2))
		var mname: String = str(m.get("name", "Player"))
		var is_loc := (pid == local_player_id)
		if is_loc:
			local_team = mteam
		var p = _spawn_player_node(pid, mslot, mteam, mname, is_loc, false, 1, not is_loc, sensitivity, fov)
		players_by_id[pid] = p

	# Spawn host-simulated bot backfill in online custom rooms if configured
	var roster: Array = config.bot_roster
	var desired_bots: int = roster.size() if not roster.is_empty() else config.bot_fill_count
	var bot_slots := clampi(desired_bots, 0, maxi(0, config.max_players - members.size()))
	var host_simulates := NetworkManager.is_room_host()
	var count_a := 0
	var count_b := 0
	for m in members:
		if int(m.get("team", 0)) == 0: count_a += 1
		else: count_b += 1

	for i in range(bot_slots):
		var bid := 100 + i
		var bslot := members.size() + i
		var bteam := bslot
		var bdiff := 1
		var bname := "Bot %d" % (i + 1)
		if i < roster.size():
			var entry: Dictionary = roster[i]
			bdiff = clampi(int(entry.get("difficulty", 1)), 0, 2)
			bname = str(entry.get("name", bname))
			if config.team_mode == "2_team":
				bteam = clampi(int(entry.get("team", 1)), 0, 1)
		elif config.team_mode == "2_team":
			if count_a <= count_b:
				bteam = 0
				count_a += 1
			else:
				bteam = 1
				count_b += 1
		var bot = _spawn_player_node(bid, bslot, bteam, bname, false, host_simulates, bdiff, not host_simulates, sensitivity, fov)
		players_by_id[bid] = bot

	_begin_match()

func _reset_match_containers() -> void:
	_clear_players()
	player_stats.clear()
	team_scores = {0: 0, 1: 0}
	team_koth_accum = {0: 0.0, 1: 0.0}
	ot_progress = {0: 0.0, 1: 0.0}
	respawn_timers.clear()
	round_number = 0
	hill_index = 0
	hill_rotate_timer = config.koth_rotate_s
	hill_owner_team = -1

func _spawn_player_node(pid: int, pslot: int, pteam: int, pname: String, is_loc: bool, is_bot: bool, bot_diff: int, is_remote: bool, sens: float, fov: float):
	var p = PlayerControllerScript.new()
	if is_loc:
		p.mouse_sensitivity = sens
		p.base_fov = fov
	p.setup_player(pid, pslot, pteam, pname, is_loc, is_bot, bot_diff, is_remote)
	p.apply_mode_config(config)
	if is_bot:
		p.bot_targets_provider = Callable(self, "_get_all_players")
	p.died.connect(_on_player_died)
	arena.add_child(p)

	player_stats[pid] = {
		"id": pid,
		"name": pname,
		"team": pteam,
		"slot": pslot,
		"kills": 0,
		"deaths": 0,
		"score": 0,
		"gun_tier": 0,
		"is_bot": is_bot
	}
	return p

func _get_all_players() -> Array:
	return players_by_id.values()

func get_local_player():
	return players_by_id.get(local_player_id, null)

func stop_match() -> void:
	phase = Phase.IDLE
	respawn_timers.clear()
	if arena:
		arena.set_overtime_active(false)
		if arena.has_method("reset_all_toys"):
			arena.reset_all_toys()
		if arena.has_method("set_spawn_set"):
			arena.set_spawn_set((round_number - 1) % 3)
	overtime_progress_changed.emit(false, "", 0.0, -1)
	_clear_players()

func _clear_players() -> void:
	for p in players_by_id.values():
		if is_instance_valid(p):
			p.queue_free()
	players_by_id.clear()

func _begin_match() -> void:
	if config.flow_type == "respawn":
		_start_respawn_match()
	else:
		_start_next_round()

# --- Weapon Selection ---

func _pick_weapon_for_player(pid: int) -> String:
	match config.weapon_mode:
		"locked":
			return config.locked_weapon_id
		"gun_game_ladder":
			var tier: int = int(player_stats.get(pid, {}).get("gun_tier", 0))
			var ladder: Array = config.gun_game_order
			return str(ladder[clampi(tier, 0, ladder.size() - 1)])
		"random_respawn":
			var pool: Array = config.allowed_weapons
			if pool.is_empty():
				return "assault_rifle"
			return str(pool[randi() % pool.size()])
		_:
			# "shared_rotation"
			var pool: Array = config.allowed_weapons
			if pool.is_empty():
				return WeaponCatalog.get_weapon_for_round(round_number)
			return str(pool[round_number % pool.size()])

func _get_spawn_for_player(p) -> Transform3D:
	var enemy_positions: Array[Vector3] = []
	for other in players_by_id.values():
		if other == p or not other.alive:
			continue
		if config.team_mode == "ffa" or other.team != p.team:
			enemy_positions.append(other.global_position)
	var tag := "ffa" if config.team_mode == "ffa" else ("team_a" if p.team == 0 else "team_b")
	var space := arena.get_world_3d().direct_space_state if arena and arena.get_world_3d() else null
	return arena.get_best_spawn(tag, enemy_positions, space)

# --- ROUND-BASED LOOP ---

func _start_next_round() -> void:
	current_weapon_id = _pick_weapon_for_player(local_player_id)
	round_number += 1
	ot_progress = {0: 0.0, 1: 0.0}
	last_countdown_sec = int(ceil(config.round_freeze_s)) + 1
	if arena:
		arena.set_overtime_active(false)
		if arena.has_method("reset_all_toys"):
			arena.reset_all_toys()
		if arena.has_method("set_spawn_set"):
			arena.set_spawn_set((round_number - 1) % 3)
	overtime_progress_changed.emit(false, "", 0.0, -1)

	# Deterministic opening spawns for 1v1 Duel; dynamic for 3+ players
	var team_a_idx := 0
	var team_b_idx := 0
	for p in players_by_id.values():
		var xf: Transform3D
		if players_by_id.size() <= 2 and config.team_mode == "2_team":
			var tag := "team_a" if p.team == 0 else "team_b"
			var empty_enemies: Array[Vector3] = []
			xf = arena.get_best_spawn(tag, empty_enemies, null)
			for sp in arena.spawn_points:
				if sp["tag"] == tag:
					xf = sp["transform"]
					break
		else:
			if config.team_mode == "2_team":
				var tag := "team_a" if p.team == 0 else "team_b"
				var idx := team_a_idx if p.team == 0 else team_b_idx
				if p.team == 0: team_a_idx += 1
				else: team_b_idx += 1
				var matching: Array = []
				for sp in arena.spawn_points:
					if sp["tag"] == tag:
						matching.append(sp["transform"])
				xf = matching[idx % matching.size()] if not matching.is_empty() else arena.get_spawn_transform(p.slot)
			else:
				xf = arena.get_spawn_transform(p.slot)
		var w_id := current_weapon_id if config.weapon_mode == "shared_rotation" else _pick_weapon_for_player(p.player_id)
		p.reset_for_round(xf, w_id, 0.0)
		p.frozen = config.round_freeze_s > 0.0

	if config.round_freeze_s > 0.0:
		phase = Phase.PRE_ROUND
		phase_timer = config.round_freeze_s
	else:
		phase = Phase.ACTIVE
		phase_timer = config.time_limit_s

	var w_def := WeaponCatalog.get_weapon(current_weapon_id)
	var w_name := str(w_def["short_name"])
	current_banner = "ROUND %d  |  %s" % [round_number, w_name.to_upper()]
	_update_discord_presence()
	_emit_state()
	_emit_scoreboard()

# --- RESPAWN-BASED LOOP (TDM, FFA, Gun Game, Instagib, KOTH) ---

func _start_respawn_match() -> void:
	round_number = 1
	if arena and arena.has_method("set_spawn_set"):
		arena.set_spawn_set(randi() % 3)
	phase = Phase.ACTIVE
	phase_timer = config.time_limit_s
	current_banner = "%s  |  FIRST TO %d" % [config.preset_name.to_upper(), config.score_limit]
	get_tree().create_timer(2.6).timeout.connect(func():
		if phase == Phase.ACTIVE and current_banner.begins_with(config.preset_name.to_upper()):
			current_banner = ""
			_emit_state()
	)

	for p in players_by_id.values():
		var xf := _get_spawn_for_player(p)
		var w_id := _pick_weapon_for_player(p.player_id)
		p.reset_for_round(xf, w_id, config.spawn_protection_s)
		p.frozen = false

	if config.koth_enabled and arena:
		hill_index = 0
		hill_rotate_timer = config.koth_rotate_s
		arena.set_hill_active(true, hill_index, -1)

	SfxManager.play("round_go", -7.0)
	_update_discord_presence()
	_emit_state()
	_emit_scoreboard()

# --- TICK ---

func _process(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.MATCH_END:
		return

	if config.flow_type == "respawn":
		_process_respawn_loop(delta)
	else:
		_process_round_loop(delta)

func _process_round_loop(delta: float) -> void:
	match phase:
		Phase.PRE_ROUND:
			phase_timer -= delta
			var sec_left := int(ceil(phase_timer))
			if sec_left < last_countdown_sec and sec_left > 0:
				last_countdown_sec = sec_left
				SfxManager.play("countdown", -8.0)
			if phase_timer <= 0.0:
				phase = Phase.ACTIVE
				phase_timer = config.time_limit_s
				current_banner = ""
				SfxManager.play("round_go", -7.0)
				for p in players_by_id.values():
					p.frozen = false
			_emit_state()

		Phase.ACTIVE:
			phase_timer -= delta
			if phase_timer <= 0.0:
				if config.ot_enabled:
					phase = Phase.OVERTIME
					phase_timer = 0.0
					current_banner = "OVERTIME: CAPTURE CENTER BRIDGE!"
					SfxManager.play("round_go", -5.0, 0.8)
					if arena:
						arena.set_overtime_active(true)
				else:
					_award_round_draw()
			_emit_state()

		Phase.OVERTIME:
			_process_overtime(delta)
			_emit_state()

		Phase.ROUND_END:
			phase_timer -= delta
			if phase_timer <= 0.0:
				if _check_round_match_winner():
					return
				_start_next_round()

func _process_respawn_loop(delta: float) -> void:
	phase_timer -= delta
	if phase_timer <= 0.0:
		phase_timer = 0.0
		_finish_respawn_match()
		return

	# Process pending respawns
	var ready_to_spawn: Array[int] = []
	for pid in respawn_timers.keys():
		respawn_timers[pid] -= delta
		if pid == local_player_id:
			current_banner = "RESPAWNING IN %.1f..." % maxf(0.0, respawn_timers[pid])
		if respawn_timers[pid] <= 0.0:
			ready_to_spawn.append(int(pid))

	for pid in ready_to_spawn:
		respawn_timers.erase(pid)
		var p = players_by_id.get(pid, null)
		if p != null and (p.is_local or p.is_bot):
			var xf := _get_spawn_for_player(p)
			var w_id := _pick_weapon_for_player(pid)
			p.reset_for_round(xf, w_id, config.spawn_protection_s)
			if pid == local_player_id:
				current_banner = ""
				if NetworkManager.is_online_match:
					NetworkManager.send_respawn(xf.origin, p.rotation.y, w_id)
			elif p.is_bot and NetworkManager.is_online_match and NetworkManager.is_room_host():
				NetworkManager.send_actor_respawn(pid, xf.origin, p.rotation.y, w_id)

	# Process King of the Hill
	if config.koth_enabled and arena:
		_process_koth(delta)

	_emit_state()

func _process_overtime(delta: float) -> void:
	if not arena:
		return
	var team0_in := false
	var team1_in := false
	for p in players_by_id.values():
		if p.alive and arena.is_in_overtime_zone(p.global_position):
			if p.team == 0:
				team0_in = true
			else:
				team1_in = true

	if team0_in and not team1_in:
		ot_progress[0] = minf(OT_CAPTURE_TIME, ot_progress[0] + delta)
		if ot_progress[0] >= OT_CAPTURE_TIME:
			_award_round_team(0, "OVERTIME CAPTURED" if local_team == 0 else "OPPONENT CAPTURED OVERTIME")
	elif team1_in and not team0_in:
		ot_progress[1] = minf(OT_CAPTURE_TIME, ot_progress[1] + delta)
		if ot_progress[1] >= OT_CAPTURE_TIME:
			_award_round_team(1, "OVERTIME CAPTURED" if local_team == 1 else "OPPONENT CAPTURED OVERTIME")

	var my_frac: float = float(ot_progress[local_team]) / OT_CAPTURE_TIME
	overtime_progress_changed.emit(true, "OVERTIME", my_frac, -1)

func _process_koth(delta: float) -> void:
	hill_rotate_timer -= delta
	if hill_rotate_timer <= 0.0:
		hill_rotate_timer = config.koth_rotate_s
		hill_index += 1
		hill_owner_team = -1
		arena.set_hill_active(true, hill_index, -1)
		event_logged.emit("Hill rotated to new zone!", Color(0.96, 0.72, 0.22))
		SfxManager.play("round_go", -7.0, 1.15)

	var team0_in := 0
	var team1_in := 0
	var ffa_in: Array[int] = []
	for p in players_by_id.values():
		if p.alive and arena.is_in_hill_zone(p.global_position):
			if config.team_mode == "ffa":
				ffa_in.append(p.player_id)
			elif p.team == 0:
				team0_in += 1
			else:
				team1_in += 1

	var label := "HILL (%.0fs)" % hill_rotate_timer
	if config.team_mode == "ffa":
		if ffa_in.size() == 1:
			var holder := ffa_in[0]
			player_stats[holder]["score"] = int(player_stats[holder]["score"])
			team_koth_accum[holder] = float(team_koth_accum.get(holder, 0.0)) + delta
			if team_koth_accum[holder] >= 1.0:
				team_koth_accum[holder] -= 1.0
				player_stats[holder]["score"] += 1
				_emit_scoreboard()
				if int(player_stats[holder]["score"]) >= config.score_limit:
					_finish_respawn_match()
			label = "HILL HELD BY %s (%.0fs)" % [str(player_stats[holder]["name"]).to_upper(), hill_rotate_timer]
		elif ffa_in.size() > 1:
			label = "HILL CONTESTED (%.0fs)" % hill_rotate_timer
		overtime_progress_changed.emit(true, label, hill_rotate_timer / config.koth_rotate_s, -1)
	else:
		if team0_in > 0 and team1_in == 0:
			hill_owner_team = 0
			team_koth_accum[0] = float(team_koth_accum[0]) + delta
			if team_koth_accum[0] >= 1.0:
				team_koth_accum[0] -= 1.0
				team_scores[0] += 1
				if int(team_scores[0]) >= config.score_limit:
					_finish_respawn_match()
		elif team1_in > 0 and team0_in == 0:
			hill_owner_team = 1
			team_koth_accum[1] = float(team_koth_accum[1]) + delta
			if team_koth_accum[1] >= 1.0:
				team_koth_accum[1] -= 1.0
				team_scores[1] += 1
				if int(team_scores[1]) >= config.score_limit:
					_finish_respawn_match()
		elif team0_in > 0 and team1_in > 0:
			hill_owner_team = -1
			label = "HILL CONTESTED (%.0fs)" % hill_rotate_timer
		else:
			hill_owner_team = -1
		arena.set_hill_active(true, hill_index, hill_owner_team)
		overtime_progress_changed.emit(true, label, hill_rotate_timer / config.koth_rotate_s, hill_owner_team)

# --- ELIMINATIONS & SCORING ---

func _on_player_died(victim_id: int, killer_id: int, was_headshot: bool, weapon_id: String) -> void:
	if phase != Phase.ACTIVE and phase != Phase.OVERTIME:
		return
	var victim = players_by_id.get(victim_id, null)
	if NetworkManager.is_online_match:
		if victim_id == local_player_id or (victim and victim.is_bot and NetworkManager.is_room_host()):
			NetworkManager.send_eliminated(victim_id, killer_id, was_headshot, weapon_id)
	_process_elimination(victim_id, killer_id, was_headshot, weapon_id)

func _process_elimination(victim_id: int, killer_id: int, was_headshot: bool, weapon_id: String) -> void:
	var victim_name := str(player_stats.get(victim_id, {}).get("name", "Player"))
	var killer_name := str(player_stats.get(killer_id, {}).get("name", "Player"))
	var w_short := str(WeaponCatalog.get_weapon(weapon_id).get("short_name", weapon_id))

	if player_stats.has(victim_id):
		player_stats[victim_id]["deaths"] += 1
	if player_stats.has(killer_id) and killer_id != victim_id:
		player_stats[killer_id]["kills"] += 1
		if not config.koth_enabled:
			player_stats[killer_id]["score"] += 1

	var hs_tag := " [HS]" if was_headshot else ""
	var feed_col := Color(0.22, 0.78, 1.0) if killer_id == local_player_id else (Color(0.95, 0.32, 0.30) if victim_id == local_player_id else Color(0.88, 0.90, 0.94))
	event_logged.emit("%s  [%s%s]  %s" % [killer_name, w_short, hs_tag, victim_name], feed_col)

	if killer_id == local_player_id:
		SfxManager.play("hit_head" if was_headshot else "round_win", -7.0, 1.15)

	if config.flow_type == "respawn":
		_handle_respawn_elimination(victim_id, killer_id)
	else:
		_handle_round_elimination(victim_id, killer_id, was_headshot)

	_emit_scoreboard()
	_update_discord_presence()

func _handle_respawn_elimination(victim_id: int, killer_id: int) -> void:
	respawn_timers[victim_id] = config.respawn_delay_s

	if config.weapon_mode == "gun_game_ladder" and player_stats.has(killer_id) and killer_id != victim_id:
		var new_tier: int = int(player_stats[killer_id]["gun_tier"]) + 1
		player_stats[killer_id]["gun_tier"] = new_tier
		player_stats[killer_id]["score"] = new_tier
		if new_tier >= config.gun_game_order.size():
			_finish_respawn_match()
			return
		var killer_p = players_by_id.get(killer_id, null)
		if killer_p and killer_p.alive:
			var next_w: String = str(config.gun_game_order[new_tier])
			killer_p.equip_weapon(next_w)
			if killer_id == local_player_id:
				var w_name := str(WeaponCatalog.get_weapon(next_w)["short_name"])
				event_logged.emit("WEAPON UPGRADED: %s" % w_name.to_upper(), Color(0.96, 0.78, 0.18))
	elif not config.koth_enabled and killer_id != victim_id:
		if config.team_mode == "2_team" and player_stats.has(killer_id):
			var kteam: int = int(player_stats[killer_id]["team"])
			team_scores[kteam] = int(team_scores.get(kteam, 0)) + 1
			if int(team_scores[kteam]) >= config.score_limit:
				_finish_respawn_match()
				return
		elif config.team_mode == "ffa" and player_stats.has(killer_id):
			if int(player_stats[killer_id]["score"]) >= config.score_limit:
				_finish_respawn_match()
				return

	_emit_state()

func _handle_round_elimination(_victim_id: int, killer_id: int, was_headshot: bool) -> void:
	if config.team_mode == "2_team":
		var alive_a := 0
		var alive_b := 0
		for p in players_by_id.values():
			if p.alive:
				if p.team == 0: alive_a += 1
				else: alive_b += 1
		if alive_a == 0 or alive_b == 0:
			var winner_team := 0 if alive_a > 0 else 1
			var reason := "HEADSHOT" if (winner_team == local_team and was_headshot) else ("ROUND WON" if winner_team == local_team else "ELIMINATED")
			_award_round_team(winner_team, reason)
	else:
		var alive_list: Array = []
		for p in players_by_id.values():
			if p.alive:
				alive_list.append(p)
		if alive_list.size() <= 1:
			var winner_id: int = alive_list[0].player_id if alive_list.size() == 1 else killer_id
			if player_stats.has(winner_id):
				player_stats[winner_id]["score"] += 1
			var won_local := (winner_id == local_player_id)
			var reason := "ROUND WON" if won_local else "%s WON ROUND" % str(player_stats.get(winner_id, {}).get("name", "Player")).to_upper()
			_enter_round_end(won_local, reason)

func _award_round_team(winner_team: int, reason: String) -> void:
	team_scores[winner_team] = int(team_scores.get(winner_team, 0)) + 1
	_enter_round_end(winner_team == local_team, reason)

func _award_round_draw() -> void:
	_enter_round_end(false, "ROUND DRAW")

func _enter_round_end(local_won: bool, reason: String) -> void:
	phase = Phase.ROUND_END
	phase_timer = ROUND_END_DELAY
	current_banner = reason
	SfxManager.play("round_win" if local_won else "round_loss", -6.0)
	if arena:
		arena.set_overtime_active(false)
		if arena.has_method("reset_all_toys"):
			arena.reset_all_toys()
		if arena.has_method("set_spawn_set"):
			arena.set_spawn_set((round_number - 1) % 3)
	overtime_progress_changed.emit(false, "", 0.0, -1)
	_emit_state()

func _check_round_match_winner() -> bool:
	if config.team_mode == "2_team":
		if int(team_scores[0]) >= config.score_limit or int(team_scores[1]) >= config.score_limit:
			var winner_team := 0 if int(team_scores[0]) >= config.score_limit else 1
			var local_won := (winner_team == local_team)
			phase = Phase.MATCH_END
			current_banner = "VICTORY" if local_won else "DEFEAT"
			_emit_state()
			match_finished.emit({
				"local_won": local_won,
				"headline": current_banner,
				"detail": "%s  (%d - %d)" % [config.preset_name, int(team_scores[local_team]), int(team_scores[1 - local_team])],
				"scoreboard": _build_scoreboard_rows()
			})
			return true
	else:
		for st in player_stats.values():
			if int(st["score"]) >= config.score_limit:
				var winner_id := int(st["id"])
				var local_won := (winner_id == local_player_id)
				phase = Phase.MATCH_END
				current_banner = "VICTORY" if local_won else "%s WINS" % str(st["name"]).to_upper()
				_emit_state()
				match_finished.emit({
					"local_won": local_won,
					"headline": current_banner,
					"detail": "%s  (Winner: %s - %d pts)" % [config.preset_name, str(st["name"]), int(st["score"])],
					"scoreboard": _build_scoreboard_rows()
				})
				return true
	return false

func _finish_respawn_match() -> void:
	phase = Phase.MATCH_END
	respawn_timers.clear()
	if arena:
		arena.set_overtime_active(false)
		if arena.has_method("reset_all_toys"):
			arena.reset_all_toys()
		if arena.has_method("set_spawn_set"):
			arena.set_spawn_set((round_number - 1) % 3)
	overtime_progress_changed.emit(false, "", 0.0, -1)

	var rows := _build_scoreboard_rows()
	var local_won := false
	var detail := ""

	if config.team_mode == "2_team":
		var my_sc := int(team_scores.get(local_team, 0))
		var opp_sc := int(team_scores.get(1 - local_team, 0))
		local_won = my_sc >= opp_sc
		current_banner = "VICTORY" if my_sc > opp_sc else ("DRAW" if my_sc == opp_sc else "DEFEAT")
		detail = "%s  (%d - %d)" % [config.preset_name, my_sc, opp_sc]
	else:
		var top_row: Dictionary = rows[0] if not rows.is_empty() else {"id": -1, "name": "None", "score": 0}
		local_won = int(top_row["id"]) == local_player_id
		current_banner = "VICTORY" if local_won else "%s WINS" % str(top_row["name"]).to_upper()
		detail = "%s  (Winner: %s - %d pts)" % [config.preset_name, str(top_row["name"]), int(top_row["score"])]

	SfxManager.play("round_win" if local_won else "round_loss", -5.0)
	_emit_state()
	match_finished.emit({
		"local_won": local_won,
		"headline": current_banner,
		"detail": detail,
		"scoreboard": rows
	})

# --- REMOTE NETWORK HANDLERS ---

func _on_remote_state(peer_id: int, pos: Vector3, rot_y: float, head_x: float, action_flags: int) -> void:
	var rem = players_by_id.get(peer_id, null)
	if rem and rem.is_remote_networked:
		rem.apply_remote_state(pos, rot_y, head_x, action_flags)

func _on_remote_shot(peer_id: int, from_pos: Vector3, to_pos: Vector3, weapon_id: String) -> void:
	var rem = players_by_id.get(peer_id, null)
	if rem and rem.is_remote_networked:
		rem.play_remote_shot(from_pos, to_pos, weapon_id)

func _on_remote_hit(attacker_peer_id: int, target_id: int, damage: float, was_headshot: bool) -> void:
	var target = players_by_id.get(target_id, null)
	if target and target.alive and (target.is_local or (target.is_bot and NetworkManager.is_room_host())):
		var atk = players_by_id.get(attacker_peer_id, null)
		var w_id: String = atk.weapon_id if atk else current_weapon_id
		target.apply_damage(damage, attacker_peer_id, was_headshot, w_id)

func _on_remote_eliminated(victim_peer_id: int, killer_peer_id: int, was_headshot: bool, weapon_id: String) -> void:
	if phase != Phase.ACTIVE and phase != Phase.OVERTIME:
		return
	var victim = players_by_id.get(victim_peer_id, null)
	if victim and victim.alive:
		victim.set_eliminated_state()
	_process_elimination(victim_peer_id, killer_peer_id, was_headshot, weapon_id)

func _on_remote_respawn(peer_id: int, pos: Vector3, yaw: float, weapon_id: String) -> void:
	var rem = players_by_id.get(peer_id, null)
	if rem and rem.is_remote_networked:
		var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
		rem.reset_for_round(xf, weapon_id, config.spawn_protection_s)

func _on_remote_toy_break(prop_id: String) -> void:
	if arena and arena.has_method("apply_remote_toy_break"):
		arena.apply_remote_toy_break(prop_id)

func _on_remote_prop_state(prop_id: String, pos: Vector3, rot: Vector3) -> void:
	if arena and arena.has_method("apply_remote_prop_state"):
		arena.apply_remote_prop_state(prop_id, pos, rot)

func _on_remote_cart_state(cart_id: String, pos: Vector3, yaw: float, driver_id: int) -> void:
	if arena and arena.has_method("apply_remote_cart_state"):
		arena.apply_remote_cart_state(cart_id, pos, yaw, driver_id)

func _on_room_peer_left(peer_id: int, _room_data: Dictionary) -> void:
	if not players_by_id.has(peer_id):
		return
	var left_name := str(player_stats.get(peer_id, {}).get("name", "Player"))
	var p = players_by_id[peer_id]
	if is_instance_valid(p):
		p.queue_free()
	players_by_id.erase(peer_id)
	player_stats.erase(peer_id)
	respawn_timers.erase(peer_id)
	event_logged.emit("%s left the match." % left_name, Color(0.95, 0.62, 0.25))
	_emit_scoreboard()

# --- STATE & SCOREBOARD EMISSION ---

func _build_scoreboard_rows() -> Array:
	var rows: Array = []
	for st in player_stats.values():
		var pid: int = int(st["id"])
		var p = players_by_id.get(pid, null)
		var row: Dictionary = st.duplicate()
		row["is_local"] = (pid == local_player_id)
		row["alive"] = p.alive if p else false
		row["weapon"] = str(WeaponCatalog.get_weapon(p.weapon_id).get("short_name", "")) if p else ""
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return int(a["deaths"]) < int(b["deaths"])
	)
	return rows

func _emit_scoreboard() -> void:
	scoreboard_updated.emit(_build_scoreboard_rows())

func _emit_state() -> void:
	var rows := _build_scoreboard_rows()
	var leader_name := ""
	var leader_score := 0
	var local_rank := 1
	var local_score := 0
	if not rows.is_empty():
		leader_name = str(rows[0]["name"])
		leader_score = int(rows[0]["score"])
	for i in range(rows.size()):
		if bool(rows[i]["is_local"]):
			local_rank = i + 1
			local_score = int(rows[i]["score"])
			break

	match_state_changed.emit({
		"phase": str(Phase.keys()[phase]),
		"team_mode": config.team_mode,
		"flow_type": config.flow_type,
		"mode_name": config.preset_name,
		"round_num": round_number,
		"score_a": int(team_scores.get(local_team, 0)),
		"score_b": int(team_scores.get(1 - local_team, 0)),
		"score_limit": config.score_limit,
		"timer_left": maxf(0.0, phase_timer),
		"banner": current_banner,
		"leader_name": leader_name,
		"leader_score": leader_score,
		"local_rank": local_rank,
		"local_score": local_score
	})

func _update_discord_presence() -> void:
	var loc = get_local_player()
	var w_id: String = loc.weapon_id if loc else current_weapon_id
	var w_short := str(WeaponCatalog.get_weapon(w_id).get("short_name", "Rifle"))
	var room_code := str(NetworkManager.current_room.get("code", ""))
	if config.team_mode == "2_team":
		var score_str := "%d-%d" % [int(team_scores.get(local_team, 0)), int(team_scores.get(1 - local_team, 0))]
		DiscordRPC.set_custom_match_state(NetworkManager.is_online_match, config.preset_name, score_str, players_by_id.size(), config.max_players, w_id, w_short, room_code)
	else:
		var my_sc := int(player_stats.get(local_player_id, {}).get("score", 0))
		var score_str := "%d/%d pts" % [my_sc, config.score_limit]
		DiscordRPC.set_custom_match_state(NetworkManager.is_online_match, config.preset_name, score_str, players_by_id.size(), config.max_players, w_id, w_short, room_code)
