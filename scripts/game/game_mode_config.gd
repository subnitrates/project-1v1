extends RefCounted
class_name GameModeConfig

# Serializable, data-driven game mode configuration for Project 1v1 Custom Games.
# Owned by the room host (or local player offline) and synced over RPC via to_dict()/from_dict().

const CUSTOM_PRESETS_PATH: String = "user://custom_presets.json"

# Lobby, Teams & Win Condition
var preset_id: String = "duel_1v1"
var preset_name: String = "1v1 Duel"
var map_id: String = "auto" # "auto", "full_depot", "foundry_catwalks", "plaza_tower", "plaza_duel", "tower_duel"
var max_players: int = 2 # 2..12
var team_mode: String = "2_team" # "2_team", "ffa"
var friendly_fire: bool = false
var bot_fill_count: int = 0 # 0..11
var bot_roster: Array = [] # optional [{ "name": String, "team": int, "difficulty": int }]

var flow_type: String = "round" # "round", "respawn"
var score_limit: int = 7 # rounds to win, kills to win, or KOTH seconds
var time_limit_s: float = 60.0 # per-round duration or total match duration
var round_freeze_s: float = 3.0
var respawn_delay_s: float = 2.5
var ot_enabled: bool = true

# Vitals & Combat Modifiers
var max_shield: float = 100.0
var max_health: float = 50.0
var shield_regen_delay: float = 4.0
var shield_regen_rate: float = 36.0
var damage_mult: float = 1.0
var headshot_mult: float = 1.0
var spawn_protection_s: float = 1.5

# Weapons & Loadout Rules
var weapon_mode: String = "shared_rotation" # "shared_rotation", "locked", "gun_game_ladder", "random_respawn"
var locked_weapon_id: String = "assault_rifle"
var allowed_weapons: Array[String] = ["assault_rifle", "battle_rifle", "sniper", "hand_cannon", "smg"]
var gun_game_order: Array[String] = ["assault_rifle", "battle_rifle", "smg", "hand_cannon", "sniper"]
var infinite_ammo: bool = false

# Movement Physics Multipliers
var move_speed_mult: float = 1.0
var gravity_mult: float = 1.0
var jump_mult: float = 1.0
var slide_enabled: bool = true

# King of the Hill
var koth_enabled: bool = false
var koth_rotate_s: float = 45.0

func to_dict() -> Dictionary:
	return {
		"preset_id": preset_id,
		"preset_name": preset_name,
		"map_id": map_id,
		"max_players": max_players,
		"team_mode": team_mode,
		"friendly_fire": friendly_fire,
		"bot_fill_count": bot_fill_count,
		"bot_roster": bot_roster.duplicate(true),
		"flow_type": flow_type,
		"score_limit": score_limit,
		"time_limit_s": time_limit_s,
		"round_freeze_s": round_freeze_s,
		"respawn_delay_s": respawn_delay_s,
		"ot_enabled": ot_enabled,
		"max_shield": max_shield,
		"max_health": max_health,
		"shield_regen_delay": shield_regen_delay,
		"shield_regen_rate": shield_regen_rate,
		"damage_mult": damage_mult,
		"headshot_mult": headshot_mult,
		"spawn_protection_s": spawn_protection_s,
		"weapon_mode": weapon_mode,
		"locked_weapon_id": locked_weapon_id,
		"allowed_weapons": allowed_weapons.duplicate(),
		"gun_game_order": gun_game_order.duplicate(),
		"infinite_ammo": infinite_ammo,
		"move_speed_mult": move_speed_mult,
		"gravity_mult": gravity_mult,
		"jump_mult": jump_mult,
		"slide_enabled": slide_enabled,
		"koth_enabled": koth_enabled,
		"koth_rotate_s": koth_rotate_s
	}

static func from_dict(d: Dictionary):
	var c = new()
	if d.is_empty():
		return c
	c.preset_id = str(d.get("preset_id", c.preset_id))
	c.preset_name = str(d.get("preset_name", c.preset_name))
	c.map_id = str(d.get("map_id", c.map_id))
	c.max_players = clampi(int(d.get("max_players", c.max_players)), 2, 12)
	c.team_mode = str(d.get("team_mode", c.team_mode))
	c.friendly_fire = bool(d.get("friendly_fire", c.friendly_fire))
	c.bot_fill_count = clampi(int(d.get("bot_fill_count", c.bot_fill_count)), 0, 11)
	var br = d.get("bot_roster", [])
	if br is Array:
		c.bot_roster = br.duplicate(true)
	c.flow_type = str(d.get("flow_type", c.flow_type))
	c.score_limit = maxi(1, int(d.get("score_limit", c.score_limit)))
	c.time_limit_s = clampf(float(d.get("time_limit_s", c.time_limit_s)), 15.0, 1800.0)
	c.round_freeze_s = clampf(float(d.get("round_freeze_s", c.round_freeze_s)), 0.0, 10.0)
	c.respawn_delay_s = clampf(float(d.get("respawn_delay_s", c.respawn_delay_s)), 0.5, 15.0)
	c.ot_enabled = bool(d.get("ot_enabled", c.ot_enabled))

	c.max_shield = clampf(float(d.get("max_shield", c.max_shield)), 0.0, 300.0)
	c.max_health = clampf(float(d.get("max_health", c.max_health)), 10.0, 300.0)
	c.shield_regen_delay = clampf(float(d.get("shield_regen_delay", c.shield_regen_delay)), 0.5, 15.0)
	c.shield_regen_rate = clampf(float(d.get("shield_regen_rate", c.shield_regen_rate)), 5.0, 150.0)
	c.damage_mult = clampf(float(d.get("damage_mult", c.damage_mult)), 0.25, 5.0)
	c.headshot_mult = clampf(float(d.get("headshot_mult", c.headshot_mult)), 1.0, 3.0)
	c.spawn_protection_s = clampf(float(d.get("spawn_protection_s", c.spawn_protection_s)), 0.0, 5.0)

	c.weapon_mode = str(d.get("weapon_mode", c.weapon_mode))
	c.locked_weapon_id = str(d.get("locked_weapon_id", c.locked_weapon_id))
	var aw: Array = d.get("allowed_weapons", c.allowed_weapons)
	c.allowed_weapons.clear()
	for w in aw:
		c.allowed_weapons.append(str(w))
	if c.allowed_weapons.is_empty():
		c.allowed_weapons.assign(["assault_rifle", "battle_rifle", "sniper", "hand_cannon", "smg"])
	var ggo: Array = d.get("gun_game_order", c.gun_game_order)
	c.gun_game_order.clear()
	for w in ggo:
		c.gun_game_order.append(str(w))
	if c.gun_game_order.is_empty():
		c.gun_game_order.assign(["assault_rifle", "battle_rifle", "smg", "hand_cannon", "sniper"])
	c.infinite_ammo = bool(d.get("infinite_ammo", c.infinite_ammo))

	c.move_speed_mult = clampf(float(d.get("move_speed_mult", c.move_speed_mult)), 0.5, 2.0)
	c.gravity_mult = clampf(float(d.get("gravity_mult", c.gravity_mult)), 0.3, 2.0)
	c.jump_mult = clampf(float(d.get("jump_mult", c.jump_mult)), 0.5, 2.0)
	c.slide_enabled = bool(d.get("slide_enabled", c.slide_enabled))

	c.koth_enabled = bool(d.get("koth_enabled", c.koth_enabled))
	c.koth_rotate_s = clampf(float(d.get("koth_rotate_s", c.koth_rotate_s)), 15.0, 180.0)
	return c

func duplicate_config():
	return from_dict(to_dict())

# --- Built-in Presets ---

static func duel_1v1():
	var c = new()
	c.preset_id = "duel_1v1"
	c.preset_name = "1v1 Duel"
	c.map_id = "plaza_duel"
	c.max_players = 2
	c.team_mode = "2_team"
	c.flow_type = "round"
	c.score_limit = 7
	c.time_limit_s = 60.0
	c.round_freeze_s = 3.0
	c.ot_enabled = true
	c.weapon_mode = "shared_rotation"
	return c

static func team_deathmatch():
	var c = new()
	c.preset_id = "tdm"
	c.preset_name = "Team Deathmatch"
	c.map_id = "auto"
	c.max_players = 8
	c.team_mode = "2_team"
	c.flow_type = "respawn"
	c.score_limit = 50
	c.time_limit_s = 480.0
	c.respawn_delay_s = 3.0
	c.ot_enabled = false
	c.weapon_mode = "random_respawn"
	return c

static func free_for_all():
	var c = new()
	c.preset_id = "ffa"
	c.preset_name = "Free-For-All"
	c.map_id = "auto"
	c.max_players = 8
	c.team_mode = "ffa"
	c.flow_type = "respawn"
	c.score_limit = 25
	c.time_limit_s = 420.0
	c.respawn_delay_s = 2.5
	c.ot_enabled = false
	c.weapon_mode = "random_respawn"
	return c

static func gun_game():
	var c = new()
	c.preset_id = "gun_game"
	c.preset_name = "Gun Game"
	c.map_id = "auto"
	c.max_players = 8
	c.team_mode = "ffa"
	c.flow_type = "respawn"
	c.score_limit = 5
	c.time_limit_s = 420.0
	c.respawn_delay_s = 2.0
	c.ot_enabled = false
	c.weapon_mode = "gun_game_ladder"
	c.gun_game_order.assign(["assault_rifle", "battle_rifle", "smg", "hand_cannon", "sniper"])
	return c

static func sniper_instagib():
	var c = new()
	c.preset_id = "instagib"
	c.preset_name = "Sniper Instagib"
	c.map_id = "tower_duel"
	c.max_players = 8
	c.team_mode = "ffa"
	c.flow_type = "respawn"
	c.score_limit = 20
	c.time_limit_s = 360.0
	c.respawn_delay_s = 2.0
	c.ot_enabled = false
	c.max_shield = 0.0
	c.max_health = 50.0
	c.weapon_mode = "locked"
	c.locked_weapon_id = "sniper"
	c.gravity_mult = 0.72
	c.jump_mult = 1.15
	c.move_speed_mult = 1.12
	return c

static func king_of_the_hill():
	var c = new()
	c.preset_id = "koth"
	c.preset_name = "King of the Hill"
	c.map_id = "auto"
	c.max_players = 8
	c.team_mode = "2_team"
	c.flow_type = "respawn"
	c.score_limit = 120
	c.time_limit_s = 480.0
	c.respawn_delay_s = 3.0
	c.ot_enabled = false
	c.koth_enabled = true
	c.koth_rotate_s = 45.0
	c.weapon_mode = "random_respawn"
	return c

static func get_preset(id: String):
	match id:
		"duel_1v1": return duel_1v1()
		"tdm": return team_deathmatch()
		"ffa": return free_for_all()
		"gun_game": return gun_game()
		"instagib": return sniper_instagib()
		"koth": return king_of_the_hill()
		_: return duel_1v1()

static func get_all_preset_ids() -> Array[String]:
	return ["duel_1v1", "tdm", "ffa", "gun_game", "instagib", "koth"]

static func get_preset_label(id: String) -> String:
	match id:
		"duel_1v1": return "1v1 Duel"
		"tdm": return "Team Deathmatch"
		"ffa": return "Free-For-All"
		"gun_game": return "Gun Game"
		"instagib": return "Sniper Instagib"
		"koth": return "King of the Hill"
		_: return "Custom"

# --- Local Custom Preset Persistence ---

static func save_custom_preset(slot_name: String, cfg) -> void:
	var all_saved := load_all_custom_presets()
	all_saved[slot_name] = cfg.to_dict()
	var f := FileAccess.open(CUSTOM_PRESETS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(all_saved, "\t"))
		f.close()

static func load_all_custom_presets() -> Dictionary:
	if not FileAccess.file_exists(CUSTOM_PRESETS_PATH):
		return {}
	var f := FileAccess.open(CUSTOM_PRESETS_PATH, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}
