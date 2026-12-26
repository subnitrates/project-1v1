extends Node

# Shared 5-weapon iconic pool for Project 1v1.
# Both players receive the exact same weapon each round.

const WEAPONS: Dictionary = {
	"assault_rifle": {
		"id": "assault_rifle",
		"name": "AR-15V Assault Rifle",
		"short_name": "Assault Rifle",
		"fire_mode": "auto",
		"rpm": 600.0,
		"burst_count": 1,
		"burst_delay": 0.0,
		"body_damage": 24.0,
		"head_damage": 42.0,
		"mag_size": 30,
		"reload_time": 1.8,
		"ads_fov": 62.0,
		"recoil_pitch": 1.15,
		"recoil_yaw": 0.25,
		"move_speed_mult": 1.0,
		"is_scoped": false,
		"color": Color(0.22, 0.74, 0.97),
		"model_size": Vector3(0.08, 0.12, 0.56)
	},
	"battle_rifle": {
		"id": "battle_rifle",
		"name": "BR-75 Battle Rifle",
		"short_name": "Battle Rifle (Burst)",
		"fire_mode": "burst",
		"rpm": 145.0,
		"burst_count": 3,
		"burst_delay": 0.065,
		"body_damage": 17.0,
		"head_damage": 28.0,
		"mag_size": 36,
		"reload_time": 1.9,
		"ads_fov": 52.0,
		"recoil_pitch": 0.65,
		"recoil_yaw": 0.12,
		"move_speed_mult": 0.98,
		"is_scoped": false,
		"color": Color(0.49, 0.83, 0.13),
		"model_size": Vector3(0.08, 0.14, 0.62)
	},
	"sniper": {
		"id": "sniper",
		"name": "S7-AWP Sniper",
		"short_name": "Sniper Rifle",
		"fire_mode": "semi",
		"rpm": 46.0,
		"burst_count": 1,
		"burst_delay": 0.0,
		"body_damage": 115.0,
		"head_damage": 220.0,
		"mag_size": 5,
		"reload_time": 2.4,
		"ads_fov": 26.0,
		"recoil_pitch": 4.2,
		"recoil_yaw": 0.4,
		"move_speed_mult": 0.9,
		"is_scoped": true,
		"color": Color(0.96, 0.62, 0.04),
		"model_size": Vector3(0.08, 0.13, 0.82)
	},
	"hand_cannon": {
		"id": "hand_cannon",
		"name": "DE-50 Hand Cannon",
		"short_name": "Hand Cannon",
		"fire_mode": "semi",
		"rpm": 210.0,
		"burst_count": 1,
		"burst_delay": 0.0,
		"body_damage": 48.0,
		"head_damage": 95.0,
		"mag_size": 7,
		"reload_time": 1.6,
		"ads_fov": 66.0,
		"recoil_pitch": 2.8,
		"recoil_yaw": 0.35,
		"move_speed_mult": 1.06,
		"is_scoped": false,
		"color": Color(0.94, 0.27, 0.27),
		"model_size": Vector3(0.06, 0.11, 0.30)
	},
	"smg": {
		"id": "smg",
		"name": "MP-9X SMG",
		"short_name": "SMG",
		"fire_mode": "auto",
		"rpm": 850.0,
		"burst_count": 1,
		"burst_delay": 0.0,
		"body_damage": 15.0,
		"head_damage": 24.0,
		"mag_size": 32,
		"reload_time": 1.4,
		"ads_fov": 68.0,
		"recoil_pitch": 0.85,
		"recoil_yaw": 0.32,
		"move_speed_mult": 1.12,
		"is_scoped": false,
		"color": Color(0.66, 0.33, 0.97),
		"model_size": Vector3(0.07, 0.11, 0.40)
	}
}

const ROTATION_ORDER: Array[String] = [
	"assault_rifle",
	"battle_rifle",
	"sniper",
	"hand_cannon",
	"smg"
]

func get_weapon(weapon_id: String) -> Dictionary:
	return WEAPONS.get(weapon_id, WEAPONS["assault_rifle"])

func get_weapon_for_round(round_index: int) -> String:
	return ROTATION_ORDER[round_index % ROTATION_ORDER.size()]
