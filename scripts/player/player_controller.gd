extends CharacterBody3D
class_name PlayerController

# Arena-Tactical Hybrid FPS Controller (N-player & Custom Mode ready):
# - Multi-part 3D weapon viewmodels with sway, bob, recoil kickback, muzzle flash, reload dip
# - Sprint, Slide (with camera roll tilt), Jump-peek, ADS FOV zoom
# - Data-driven vitals, shield regen, movement physics & combat multipliers from GameModeConfig
# - Unified team palettes (Cyan Team A / Orange Team B) + FFA color palette
# - Multi-target Bot AI for 1v1, TDM, FFA, Gun Game & KOTH

signal died(victim_id: int, killer_id: int, was_headshot: bool, weapon_id: String)
signal hit_confirmed(was_headshot: bool, shield_broken: bool, damage: float)
signal took_damage(amount: float, shield_broken: bool)
signal stats_changed(shield: float, max_shield: float, health: float, max_health: float, ammo: int, max_ammo: int, reloading: bool, weapon_name: String, is_scoped_ads: bool, crosshair_spread: float)
signal interact_prompt_changed(prompt: String)

const BLASTER_MODELS: Dictionary = {
	"assault_rifle": "res://assets/kenney/blasters/blaster-g.glb",
	"battle_rifle": "res://assets/kenney/blasters/blaster-m.glb",
	"sniper": "res://assets/kenney/blasters/blaster-e.glb",
	"hand_cannon": "res://assets/kenney/blasters/blaster-b.glb",
	"smg": "res://assets/kenney/blasters/blaster-k.glb"
}

const WALK_SPEED: float = 7.4
const CROUCH_SPEED: float = 4.2
const SPRINT_SPEED: float = 9.8
const SLIDE_SPEED: float = 14.0
const SLIDE_DURATION: float = 0.65
const JUMP_VELOCITY: float = 5.7
const GRAVITY: float = 15.8

const ACT_SLIDE: int = 1
const ACT_CROUCH: int = 2
const ACT_ADS: int = 4
const ACT_RELOAD: int = 8
const ACT_SPRINT: int = 16

const STAND_CAM_Y: float = 1.56
const CROUCH_CAM_Y: float = 1.02
const SLIDE_CAM_Y: float = 0.88

const COL_TEAM_A := Color(0.20, 0.66, 0.92)
const COL_TEAM_B := Color(0.92, 0.54, 0.14)
const FFA_PALETTE: Array[Color] = [
	Color(0.20, 0.66, 0.92),
	Color(0.92, 0.54, 0.14),
	Color(0.32, 0.84, 0.44),
	Color(0.86, 0.30, 0.58),
	Color(0.66, 0.40, 0.96),
	Color(0.95, 0.82, 0.18),
	Color(0.22, 0.86, 0.78),
	Color(0.94, 0.34, 0.28)
]

var player_id: int = 0
var slot: int = 0
var team: int = 0
var team_mode: String = "2_team"
var display_name: String = "Player"

var is_local: bool = true
var is_bot: bool = false
var is_remote_networked: bool = false
var frozen: bool = false
var alive: bool = true
var mouse_sensitivity: float = 0.0022
var base_fov: float = 85.0
var bot_difficulty: int = 1

# Mode-driven vitals, combat & movement parameters
var max_shield_val: float = 100.0
var max_health_val: float = 50.0
var shield_regen_delay_val: float = 4.0
var shield_regen_rate_val: float = 36.0
var damage_mult_val: float = 1.0
var headshot_mult_val: float = 1.0
var move_speed_mult_val: float = 1.0
var gravity_mult_val: float = 1.0
var jump_mult_val: float = 1.0
var slide_enabled_val: bool = true
var infinite_ammo_val: bool = false
var friendly_fire_val: bool = false
var spawn_protection_timer: float = 0.0

# Remote interpolation & throttled delta sync (~25Hz)
var remote_target_pos: Vector3 = Vector3.ZERO
var remote_target_yaw: float = 0.0
var remote_target_pitch: float = 0.0
var remote_action_flags: int = 0
var net_send_accum: float = 0.0
var last_sent_pos: Vector3 = Vector3(9999.0, 9999.0, 9999.0)
var last_sent_yaw: float = 999.0
var last_sent_head_x: float = 999.0
var last_sent_flags: int = -1
var stride_phase: float = 0.0
var last_world_pos: Vector3 = Vector3.ZERO
var is_sprinting_now: bool = false

# Health & Shield
var shield: float = 100.0
var health: float = 50.0
var time_since_damage: float = 99.0
var was_recharging: bool = false

# Movement & feel state
var slide_timer: float = 0.0
var slide_dir: Vector3 = Vector3.ZERO
var is_crouching: bool = false
var is_ads: bool = false
var is_wallrunning: bool = false
var wallrun_normal: Vector3 = Vector3.ZERO
var wallrun_tilt: float = 0.0
var is_ziplining: bool = false
var zip_target: Vector3 = Vector3.ZERO
var zip_speed: float = 20.0
var active_cart: Node3D = null
var last_interact_prompt: String = ""
var bob_time: float = 0.0
var step_timer: float = 0.0
var sway_offset: Vector2 = Vector2.ZERO
var recoil_kick_z: float = 0.0
var recoil_kick_rot: float = 0.0
var muzzle_flash_timer: float = 0.0
var crosshair_bloom: float = 0.0
var hud_sync_accum: float = 0.0
var last_emitted_spread: float = -1.0
var last_emitted_scoped: bool = false

# Weapon state
var weapon_id: String = "assault_rifle"
var weapon_def: Dictionary = {}
var ammo: int = 30
var is_reloading: bool = false
var reload_timer: float = 0.0
var fire_cooldown: float = 0.0
var burst_remaining: int = 0
var burst_timer: float = 0.0

# Bot AI state
var bot_target: PlayerController = null
var bot_targets_provider: Callable = Callable()
var bot_strafe_dir: float = 1.0
var bot_decision_timer: float = 0.0
var bot_fire_delay: float = 0.0
var bot_jump_timer: float = 2.0
var bot_slide_cooldown: float = 2.5
var bot_crouch_timer: float = 0.0

# Scene nodes
var head: Node3D
var camera: Camera3D
var weapon_pivot: Node3D
var muzzle_flash_mesh: MeshInstance3D
var muzzle_light: OmniLight3D
var character_visuals: Node3D
var rig_pelvis: Node3D
var rig_torso: Node3D
var rig_head: Node3D
var rig_left_leg: Node3D
var rig_right_leg: Node3D
var rig_weapon_arm: Node3D
var world_weapon_holder: Node3D
var shield_aura_mesh: MeshInstance3D
var body_collision: CollisionShape3D

func _ready() -> void:
	_build_character_nodes()
	equip_weapon(weapon_id)
	_emit_stats()

func apply_mode_config(cfg) -> void:
	if cfg == null:
		return
	team_mode = cfg.team_mode
	max_shield_val = cfg.max_shield
	max_health_val = cfg.max_health
	shield_regen_delay_val = cfg.shield_regen_delay
	shield_regen_rate_val = cfg.shield_regen_rate
	damage_mult_val = cfg.damage_mult
	headshot_mult_val = cfg.headshot_mult
	move_speed_mult_val = cfg.move_speed_mult
	gravity_mult_val = cfg.gravity_mult
	jump_mult_val = cfg.jump_mult
	slide_enabled_val = cfg.slide_enabled
	infinite_ammo_val = cfg.infinite_ammo
	friendly_fire_val = cfg.friendly_fire
	if character_visuals:
		_rebuild_opponent_visuals()

func _get_armor_color() -> Color:
	if team_mode == "ffa":
		return FFA_PALETTE[slot % FFA_PALETTE.size()]
	return COL_TEAM_B if team == 1 else COL_TEAM_A

func _build_character_nodes() -> void:
	body_collision = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.76
	body_collision.shape = cap
	body_collision.position = Vector3(0, 0.88, 0)
	add_child(body_collision)

	character_visuals = Node3D.new()
	character_visuals.visible = true
	add_child(character_visuals)
	_rebuild_opponent_visuals()

	head = Node3D.new()
	head.position = Vector3(0, STAND_CAM_Y, 0)
	add_child(head)

	camera = Camera3D.new()
	camera.fov = base_fov
	camera.current = is_local
	head.add_child(camera)

	weapon_pivot = Node3D.new()
	weapon_pivot.position = Vector3(0.24, -0.21, -0.44)
	weapon_pivot.visible = is_local
	camera.add_child(weapon_pivot)

	muzzle_flash_mesh = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.065
	fm.height = 0.13
	muzzle_flash_mesh.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.92, 0.55)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.78, 0.25)
	fmat.emission_energy_multiplier = 4.0
	muzzle_flash_mesh.material_override = fmat
	muzzle_flash_mesh.position = Vector3(0, 0.03, -0.45)
	muzzle_flash_mesh.visible = false
	weapon_pivot.add_child(muzzle_flash_mesh)

	muzzle_light = null

func _rebuild_opponent_visuals() -> void:
	for c in character_visuals.get_children():
		c.queue_free()

	var armor_col := _get_armor_color()
	var undersuit_mat := StandardMaterial3D.new()
	undersuit_mat.albedo_color = Color(0.11, 0.13, 0.17)
	undersuit_mat.roughness = 0.72
	undersuit_mat.metallic = 0.15

	var armor_mat := StandardMaterial3D.new()
	armor_mat.albedo_color = armor_col
	armor_mat.roughness = 0.30
	armor_mat.metallic = 0.42

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.22, 0.26, 0.32)
	trim_mat.roughness = 0.36
	trim_mat.metallic = 0.65

	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(1.0, 0.84, 0.24)
	visor_mat.emission_enabled = true
	visor_mat.emission = Color(1.0, 0.76, 0.16)
	visor_mat.emission_energy_multiplier = 1.8

	# Articulated Pelvis Pivot (y = 0.90 standing; offset slightly back for local player so legs never clip camera)
	rig_pelvis = Node3D.new()
	rig_pelvis.position = Vector3(0.0, 0.90, 0.14 if is_local else 0.0)
	character_visuals.add_child(rig_pelvis)
	if not is_local:
		_add_part(rig_pelvis, Vector3(0, 0.0, 0), Vector3(0.38, 0.16, 0.24), trim_mat)

	# Left & Right Articulated Legs (visible even for local player when looking down!)
	rig_left_leg = Node3D.new()
	rig_left_leg.position = Vector3(-0.13, -0.05, 0.0)
	rig_pelvis.add_child(rig_left_leg)
	_build_leg_limb(rig_left_leg, undersuit_mat, armor_mat, trim_mat)

	rig_right_leg = Node3D.new()
	rig_right_leg.position = Vector3(0.13, -0.05, 0.0)
	rig_pelvis.add_child(rig_right_leg)
	_build_leg_limb(rig_right_leg, undersuit_mat, armor_mat, trim_mat)

	# Articulated Torso Pivot (hidden for local camera so chest armor never blocks bottom of screen!)
	rig_torso = Node3D.new()
	rig_torso.position = Vector3(0.0, 0.08, 0.0)
	rig_torso.visible = not is_local
	rig_pelvis.add_child(rig_torso)
	# Tactical armored chest + abdominal core + shoulder pauldrons
	_add_part(rig_torso, Vector3(0, 0.16, 0), Vector3(0.36, 0.26, 0.22), undersuit_mat)
	_add_part(rig_torso, Vector3(0, 0.36, -0.01), Vector3(0.46, 0.32, 0.28), armor_mat)
	_add_part(rig_torso, Vector3(0, 0.38, -0.15), Vector3(0.14, 0.10, 0.04), visor_mat)
	_add_part(rig_torso, Vector3(-0.30, 0.44, 0), Vector3(0.16, 0.18, 0.24), armor_mat)
	_add_part(rig_torso, Vector3(0.30, 0.44, 0), Vector3(0.16, 0.18, 0.24), armor_mat)

	# Kenney Astro Backpack on back (hidden for local to keep camera clean)
	var bp_path := "res://assets/kenney/characters/astro-backpack.glb"
	if not is_local and ResourceLoader.exists(bp_path):
		var bp_sc: PackedScene = load(bp_path)
		if bp_sc:
			var bp := bp_sc.instantiate()
			bp.position = Vector3(0.0, 0.32, 0.18)
			bp.scale = Vector3(0.72, 0.72, 0.72)
			rig_torso.add_child(bp)

	# Articulated Head Pivot (hidden for local camera!)
	rig_head = Node3D.new()
	rig_head.position = Vector3(0.0, 0.56, 0.0)
	rig_head.visible = not is_local
	rig_torso.add_child(rig_head)
	var helm_path := "res://assets/kenney/characters/astro-helmet.glb"
	if ResourceLoader.exists(helm_path):
		var h_sc: PackedScene = load(helm_path)
		if h_sc:
			var h_inst := h_sc.instantiate()
			h_inst.position = Vector3(0.0, 0.02, 0.0)
			h_inst.scale = Vector3(0.68, 0.68, 0.68)
			h_inst.rotation_degrees.y = 180.0
			rig_head.add_child(h_inst)
	# Inner helmet dome + glowing tactical visor
	_add_part(rig_head, Vector3(0, 0.14, 0), Vector3(0.28, 0.28, 0.28), armor_mat)
	_add_part(rig_head, Vector3(0, 0.15, -0.13), Vector3(0.24, 0.11, 0.06), visor_mat)

	# Articulated Weapon & Arms Pivot (hidden for local camera, animated for ADS/Reload/Pitch!)
	rig_weapon_arm = Node3D.new()
	rig_weapon_arm.position = Vector3(0.22, 0.34, -0.12)
	rig_weapon_arm.visible = not is_local
	rig_torso.add_child(rig_weapon_arm)
	_add_cyl(rig_weapon_arm, Vector3(0.06, -0.05, 0.08), 0.055, 0.34, undersuit_mat, Vector3(82.0, 12.0, 0.0))
	_add_cyl(rig_weapon_arm, Vector3(-0.24, -0.06, -0.06), 0.052, 0.38, undersuit_mat, Vector3(80.0, -34.0, 0.0))

	world_weapon_holder = Node3D.new()
	world_weapon_holder.position = Vector3(0.0, 0.02, -0.22)
	rig_weapon_arm.add_child(world_weapon_holder)
	_rebuild_world_weapon()

	# Translucent shield energy aura (for non-local players)
	shield_aura_mesh = MeshInstance3D.new()
	var cap_m := CapsuleMesh.new()
	cap_m.radius = 0.44
	cap_m.height = 1.84
	shield_aura_mesh.mesh = cap_m
	shield_aura_mesh.position = Vector3(0, 0.92, 0)
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.22, 0.78, 1.0, 0.14)
	smat.emission_enabled = true
	smat.emission = Color(0.22, 0.78, 1.0)
	smat.emission_energy_multiplier = 0.9
	shield_aura_mesh.material_override = smat
	shield_aura_mesh.visible = (not is_local) and max_shield_val > 0.0 and shield > 1.0
	character_visuals.add_child(shield_aura_mesh)

func _build_leg_limb(parent: Node3D, undersuit: Material, armor: Material, trim: Material) -> void:
	# Thigh, knee guard, armored shin, and tactical boot
	_add_cyl(parent, Vector3(0, -0.22, 0), 0.085, 0.40, undersuit, Vector3.ZERO)
	_add_part(parent, Vector3(0, -0.40, -0.05), Vector3(0.14, 0.13, 0.10), armor)
	_add_cyl(parent, Vector3(0, -0.60, 0), 0.075, 0.38, armor, Vector3.ZERO)
	_add_part(parent, Vector3(0, -0.80, -0.04), Vector3(0.15, 0.12, 0.24), trim)

func _rebuild_world_weapon() -> void:
	if world_weapon_holder == null:
		return
	for c in world_weapon_holder.get_children():
		c.queue_free()
	var glb_path: String = str(BLASTER_MODELS.get(weapon_id, ""))
	if not glb_path.is_empty() and ResourceLoader.exists(glb_path):
		var sc: PackedScene = load(glb_path)
		if sc:
			var inst := sc.instantiate()
			inst.scale = Vector3(0.75, 0.75, 0.75)
			inst.rotation_degrees = Vector3.ZERO # Faces -Z (FORWARD!)
			world_weapon_holder.add_child(inst)
			return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.20, 0.24)
	_add_part(world_weapon_holder, Vector3(0, 0, -0.15), Vector3(0.08, 0.11, 0.56), mat)

func _add_part(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, rot_deg: Vector3 = Vector3(90.0, 0.0, 0.0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 12
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _add_fp_arms(is_pistol: bool) -> void:
	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.14, 0.17, 0.22)
	sleeve_mat.roughness = 0.72

	var armor_cuff := StandardMaterial3D.new()
	armor_cuff.albedo_color = _get_armor_color().darkened(0.22)
	armor_cuff.roughness = 0.42
	armor_cuff.metallic = 0.4

	var glove_mat := StandardMaterial3D.new()
	glove_mat.albedo_color = Color(0.10, 0.11, 0.13)
	glove_mat.roughness = 0.85

	# Right trigger hand + forearm
	_add_part(weapon_pivot, Vector3(0.015, -0.075, 0.06), Vector3(0.068, 0.072, 0.085), glove_mat)
	_add_cyl(weapon_pivot, Vector3(0.09, -0.15, 0.24), 0.044, 0.32, sleeve_mat, Vector3(72.0, -24.0, 0.0))
	_add_cyl(weapon_pivot, Vector3(0.055, -0.11, 0.15), 0.049, 0.06, armor_cuff, Vector3(72.0, -24.0, 0.0))

	# Left support hand + forearm
	if is_pistol:
		_add_part(weapon_pivot, Vector3(-0.025, -0.08, 0.045), Vector3(0.064, 0.068, 0.08), glove_mat)
		_add_cyl(weapon_pivot, Vector3(-0.14, -0.16, 0.21), 0.043, 0.32, sleeve_mat, Vector3(74.0, 32.0, 0.0))
		_add_cyl(weapon_pivot, Vector3(-0.085, -0.115, 0.13), 0.048, 0.055, armor_cuff, Vector3(74.0, 32.0, 0.0))
	else:
		_add_part(weapon_pivot, Vector3(-0.022, -0.045, -0.19), Vector3(0.066, 0.064, 0.095), glove_mat)
		_add_cyl(weapon_pivot, Vector3(-0.17, -0.15, 0.05), 0.045, 0.36, sleeve_mat, Vector3(68.0, 34.0, 0.0))
		_add_cyl(weapon_pivot, Vector3(-0.095, -0.095, -0.07), 0.050, 0.065, armor_cuff, Vector3(68.0, 34.0, 0.0))

func _rebuild_weapon_viewmodel() -> void:
	if weapon_pivot == null:
		return
	for c in weapon_pivot.get_children():
		if c != muzzle_flash_mesh and c != muzzle_light:
			c.queue_free()

	_add_fp_arms(weapon_id == "hand_cannon")

	var glb_path: String = str(BLASTER_MODELS.get(weapon_id, ""))
	if not glb_path.is_empty() and ResourceLoader.exists(glb_path):
		var sc: PackedScene = load(glb_path)
		if sc:
			var inst := sc.instantiate()
			var scl := 0.58
			var offset := Vector3(0.0, -0.01, -0.10)
			var flash_z := -0.52
			match weapon_id:
				"sniper":
					scl = 0.68
					offset = Vector3(0.0, 0.0, -0.14)
					flash_z = -0.74
				"battle_rifle":
					scl = 0.62
					offset = Vector3(0.0, 0.0, -0.12)
					flash_z = -0.58
				"hand_cannon":
					scl = 0.50
					offset = Vector3(0.0, 0.01, -0.06)
					flash_z = -0.32
				"smg":
					scl = 0.54
					offset = Vector3(0.0, 0.0, -0.08)
					flash_z = -0.44
			inst.scale = Vector3(scl, scl, scl)
			inst.position = offset
			inst.rotation_degrees = Vector3.ZERO # Faces -Z (FORWARD away from player!)
			weapon_pivot.add_child(inst)
			muzzle_flash_mesh.position = Vector3(0.0, 0.02, flash_z)
			return

	# Fallback simple receiver if asset missing
	var gun_polymer := StandardMaterial3D.new()
	gun_polymer.albedo_color = Color(0.14, 0.16, 0.20)
	_add_part(weapon_pivot, Vector3(0, 0.0, -0.08), Vector3(0.07, 0.09, 0.42), gun_polymer)
	muzzle_flash_mesh.position = Vector3(0, 0.02, -0.48)

func setup_player(p_id: int, p_slot: int, p_team: int, p_name: String, p_local: bool, p_bot: bool, p_bot_diff: int = 1, p_remote: bool = false) -> void:
	player_id = p_id
	slot = p_slot
	team = p_team
	display_name = p_name
	is_local = p_local
	is_bot = p_bot
	is_remote_networked = p_remote
	bot_difficulty = p_bot_diff
	if character_visuals:
		character_visuals.visible = true
		_rebuild_opponent_visuals()
	if camera:
		camera.current = is_local
	if weapon_pivot:
		weapon_pivot.visible = is_local

func reset_for_round(spawn_xf: Transform3D, new_weapon_id: String, protection_s: float = 0.0) -> void:
	global_transform = spawn_xf
	remote_target_pos = spawn_xf.origin
	remote_target_yaw = rotation.y
	velocity = Vector3.ZERO
	shield = max_shield_val
	health = max_health_val
	time_since_damage = 99.0
	was_recharging = false
	alive = true
	spawn_protection_timer = protection_s
	slide_timer = 0.0
	is_crouching = false
	is_ads = false
	is_wallrunning = false
	is_ziplining = false
	if active_cart and is_instance_valid(active_cart):
		active_cart.exit_cart()
	active_cart = null
	_set_interact_prompt("")
	_set_capsule_height(1.76)
	is_reloading = false
	burst_remaining = 0
	recoil_kick_z = 0.0
	recoil_kick_rot = 0.0
	crosshair_bloom = 0.0
	if body_collision:
		body_collision.disabled = false
	if character_visuals:
		character_visuals.visible = true
	if head:
		head.rotation = Vector3.ZERO
		head.position.y = STAND_CAM_Y
	if shield_aura_mesh:
		shield_aura_mesh.visible = (not is_local) and max_shield_val > 0.0
	equip_weapon(new_weapon_id)
	_emit_stats()

func set_eliminated_state() -> void:
	alive = false
	is_ads = false
	is_reloading = false
	is_ziplining = false
	is_wallrunning = false
	if active_cart and is_instance_valid(active_cart):
		active_cart.exit_cart()
	active_cart = null
	_set_interact_prompt("")
	burst_remaining = 0
	velocity = Vector3.ZERO
	if body_collision:
		body_collision.disabled = true
	if character_visuals:
		character_visuals.visible = false
	if weapon_pivot:
		weapon_pivot.visible = false

func equip_weapon(new_weapon_id: String) -> void:
	weapon_id = new_weapon_id
	weapon_def = WeaponCatalog.get_weapon(weapon_id)
	ammo = int(weapon_def["mag_size"])
	is_reloading = false
	fire_cooldown = 0.0
	burst_remaining = 0
	_rebuild_weapon_viewmodel()
	_rebuild_world_weapon()
	if weapon_pivot:
		weapon_pivot.visible = is_local and alive
	_emit_stats()

func _unhandled_input(event: InputEvent) -> void:
	if not is_local or not alive:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := mouse_sensitivity * (0.52 if is_ads else 1.0)
		rotate_y(-event.relative.x * sens)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * sens, deg_to_rad(-85.0), deg_to_rad(85.0))
		sway_offset.x = clampf(sway_offset.x - event.relative.x * 0.00055, -0.045, 0.045)
		sway_offset.y = clampf(sway_offset.y + event.relative.y * 0.00045, -0.035, 0.035)

func _physics_process(delta: float) -> void:
	if not alive:
		return

	if spawn_protection_timer > 0.0:
		spawn_protection_timer = maxf(0.0, spawn_protection_timer - delta)

	_update_shield_regen(delta)
	_update_weapon_timers(delta)

	if is_local:
		_process_local_movement(delta)
		_process_local_combat(delta)
		_update_camera_and_viewmodel(delta)
		if NetworkManager.is_online_match:
			net_send_accum += delta
			if net_send_accum >= 0.04:
				net_send_accum = 0.0
				var flags := _pack_action_flags()
				var moved := global_position.distance_squared_to(last_sent_pos) > 0.00025
				var turned := absf(rotation.y - last_sent_yaw) > 0.015 or absf(head.rotation.x - last_sent_head_x) > 0.015
				if moved or turned or flags != last_sent_flags:
					last_sent_pos = global_position
					last_sent_yaw = rotation.y
					last_sent_head_x = head.rotation.x
					last_sent_flags = flags
					NetworkManager.send_player_state(global_position, rotation.y, head.rotation.x, flags)
	elif is_bot:
		_process_bot_ai(delta)
		if NetworkManager.is_online_match and NetworkManager.is_room_host():
			net_send_accum += delta
			if net_send_accum >= 0.05:
				net_send_accum = 0.0
				var bflags := _pack_action_flags()
				var moved := global_position.distance_squared_to(last_sent_pos) > 0.0004
				var turned := absf(rotation.y - last_sent_yaw) > 0.02
				if moved or turned or bflags != last_sent_flags:
					last_sent_pos = global_position
					last_sent_yaw = rotation.y
					last_sent_flags = bflags
					NetworkManager.send_actor_state(player_id, global_position, rotation.y, 0.0, bflags)
	elif is_remote_networked:
		global_position = global_position.lerp(remote_target_pos, clampf(delta * 18.0, 0.0, 1.0))
		rotation.y = lerp_angle(rotation.y, remote_target_yaw, clampf(delta * 18.0, 0.0, 1.0))

	_animate_character_rig(delta)

func _pack_action_flags() -> int:
	var f := 0
	if slide_timer > 0.0: f |= ACT_SLIDE
	if is_crouching: f |= ACT_CROUCH
	if is_ads: f |= ACT_ADS
	if is_reloading: f |= ACT_RELOAD
	if is_sprinting_now: f |= ACT_SPRINT
	return f

func apply_remote_state(pos: Vector3, rot_y: float, head_x: float, action_flags: int) -> void:
	remote_target_pos = pos
	remote_target_yaw = rot_y
	remote_target_pitch = head_x
	remote_action_flags = action_flags

func _animate_character_rig(delta: float) -> void:
	if rig_pelvis == null:
		return
	var sliding := (slide_timer > 0.0) if not is_remote_networked else ((remote_action_flags & ACT_SLIDE) != 0)
	var crouching := is_crouching if not is_remote_networked else ((remote_action_flags & ACT_CROUCH) != 0)
	var ads_now := is_ads if not is_remote_networked else ((remote_action_flags & ACT_ADS) != 0)
	var reloading_now := is_reloading if not is_remote_networked else ((remote_action_flags & ACT_RELOAD) != 0)
	var sprinting := is_sprinting_now if not is_remote_networked else ((remote_action_flags & ACT_SPRINT) != 0)
	var pitch := (head.rotation.x if head else 0.0) if not is_remote_networked else remote_target_pitch

	var disp := global_position - last_world_pos
	last_world_pos = global_position
	var flat_spd := Vector2(disp.x, disp.z).length() / maxf(0.001, delta)
	if not is_remote_networked:
		flat_spd = Vector2(velocity.x, velocity.z).length()

	if flat_spd > 0.4 and not sliding:
		stride_phase += delta * clampf(flat_spd * 1.45, 3.0, 14.0)
	else:
		stride_phase = lerpf(stride_phase, 0.0, clampf(delta * 8.0, 0.0, 1.0))

	var t_lerp := clampf(delta * 14.0, 0.0, 1.0)
	# Pelvis height & torso posture
	var target_pelvis_y := 0.36 if sliding else (0.62 if crouching else 0.90)
	var target_torso_x := deg_to_rad(-38.0) if sliding else (deg_to_rad(14.0) if (crouching or sprinting) else 0.0)
	rig_pelvis.position.y = lerpf(rig_pelvis.position.y, target_pelvis_y, t_lerp)
	rig_torso.rotation.x = lerpf(rig_torso.rotation.x, target_torso_x, t_lerp)

	# Leg stride / slide / crouch pose
	var l_rot_x := 0.0
	var r_rot_x := 0.0
	if sliding:
		l_rot_x = deg_to_rad(64.0)
		r_rot_x = deg_to_rad(-42.0)
	elif crouching:
		var amp := 0.35 if flat_spd > 0.4 else 0.0
		l_rot_x = deg_to_rad(28.0) + sin(stride_phase) * amp
		r_rot_x = deg_to_rad(28.0) - sin(stride_phase) * amp
	else:
		var amp := clampf(flat_spd / 9.5, 0.0, 1.0) * 0.68
		l_rot_x = sin(stride_phase) * amp
		r_rot_x = -sin(stride_phase) * amp
	rig_left_leg.rotation.x = lerpf(rig_left_leg.rotation.x, l_rot_x, t_lerp)
	rig_right_leg.rotation.x = lerpf(rig_right_leg.rotation.x, r_rot_x, t_lerp)

	# Head pitch & Weapon Arm ADS / Reload pose (visible to other players!)
	if rig_head:
		rig_head.rotation.x = lerpf(rig_head.rotation.x, clampf(pitch * 0.75, -0.7, 0.7), t_lerp)
	if rig_weapon_arm:
		var target_arm_pos := Vector3(0.08, 0.44, -0.18) if ads_now else Vector3(0.22, 0.34, -0.12)
		var target_arm_rot := Vector3(clampf(pitch, -0.8, 0.8), 0.0, 0.0)
		if reloading_now:
			target_arm_pos = Vector3(0.10, 0.24, -0.16)
			target_arm_rot = Vector3(-0.62, 0.28, 0.55)
		elif sprinting and not ads_now:
			target_arm_rot = Vector3(-0.22, -0.35, 0.15)
		rig_weapon_arm.position = rig_weapon_arm.position.lerp(target_arm_pos, t_lerp)
		rig_weapon_arm.rotation = rig_weapon_arm.rotation.lerp(target_arm_rot, t_lerp)

func play_remote_shot(from_pos: Vector3, to_pos: Vector3, w_id: String) -> void:
	_spawn_tracer(from_pos, to_pos)
	SfxManager.play("shoot_" + w_id, -10.0, randf_range(0.95, 1.05))

func _update_shield_regen(delta: float) -> void:
	if max_shield_val <= 0.0:
		shield = 0.0
		if shield_aura_mesh:
			shield_aura_mesh.visible = false
		return
	time_since_damage += delta
	if time_since_damage >= shield_regen_delay_val and shield < max_shield_val:
		if not was_recharging and is_local:
			SfxManager.play("shield_recharge", -9.0)
		was_recharging = true
		shield = minf(max_shield_val, shield + shield_regen_rate_val * delta)
		if shield_aura_mesh:
			shield_aura_mesh.visible = shield > 1.0
		if is_local:
			_emit_stats()
	else:
		was_recharging = false

func _update_weapon_timers(delta: float) -> void:
	if fire_cooldown > 0.0:
		fire_cooldown = maxf(0.0, fire_cooldown - delta)

	if muzzle_flash_timer > 0.0:
		muzzle_flash_timer -= delta
		if muzzle_flash_timer <= 0.0:
			if muzzle_flash_mesh:
				muzzle_flash_mesh.visible = false
			if muzzle_light:
				muzzle_light.visible = false

	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			is_reloading = false
			ammo = int(weapon_def["mag_size"])
			if is_local:
				SfxManager.play("reload", -8.0, 1.15)
				_emit_stats()

	if burst_remaining > 0:
		burst_timer -= delta
		if burst_timer <= 0.0:
			burst_remaining -= 1
			burst_timer = float(weapon_def["burst_delay"])
			if ammo > 0 or infinite_ammo_val:
				_fire_single_shot()

	recoil_kick_z = lerpf(recoil_kick_z, 0.0, clampf(delta * 16.0, 0.0, 1.0))
	recoil_kick_rot = lerpf(recoil_kick_rot, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	sway_offset = sway_offset.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	crosshair_bloom = lerpf(crosshair_bloom, 0.0, clampf(delta * 8.0, 0.0, 1.0))

func apply_launch_impulse(launch_vel: Vector3) -> void:
	if not alive or active_cart != null:
		return
	is_ziplining = false
	slide_timer = 0.0
	is_crouching = false
	velocity = launch_vel

func _set_capsule_height(h: float) -> void:
	if body_collision and body_collision.shape is CapsuleShape3D:
		var cap: CapsuleShape3D = body_collision.shape
		if absf(cap.height - h) > 0.02:
			cap.height = h
			body_collision.position.y = h * 0.5

func _set_interact_prompt(txt: String) -> void:
	if is_local and txt != last_interact_prompt:
		last_interact_prompt = txt
		interact_prompt_changed.emit(txt)

func _check_interactables() -> void:
	if frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_set_interact_prompt("")
		return

	var pressed_e := InputMap.has_action("interact") and Input.is_action_just_pressed("interact")

	if active_cart != null and is_instance_valid(active_cart):
		_set_interact_prompt("[E] EXIT UTILITY CART")
		if pressed_e:
			var exit_pos: Vector3 = active_cart.exit_cart()
			active_cart = null
			global_position = exit_pos
			if body_collision:
				body_collision.disabled = false
		return

	if is_ziplining:
		_set_interact_prompt("[SPACE / E] DROP FROM ZIPLINE")
		if pressed_e or Input.is_action_just_pressed("jump"):
			is_ziplining = false
			velocity.y = maxf(velocity.y, 5.0)
		return

	# Check nearby Utility Carts
	for c in get_tree().get_nodes_in_group("utility_carts"):
		if c.has_method("can_enter") and c.can_enter(global_position):
			_set_interact_prompt("[E] DRIVE UTILITY CART")
			if pressed_e:
				active_cart = c
				c.enter_cart(self, player_id)
				if body_collision:
					body_collision.disabled = true
				SfxManager.play("round_go", -10.0, 0.85)
			return

	# Check nearby Ziplines
	for z in get_tree().get_nodes_in_group("ziplines"):
		if z.has_method("get_entry_destination"):
			var info: Dictionary = z.get_entry_destination(global_position + Vector3(0, 1.0, 0))
			if bool(info.get("valid", false)):
				_set_interact_prompt("[E] RIDE ZIPLINE")
				if pressed_e:
					is_ziplining = true
					zip_target = info["end"]
					zip_speed = float(info["speed"])
					slide_timer = 0.0
					SfxManager.play("slide", -6.0, 1.3)
				return

	_set_interact_prompt("")

func _process_local_movement(delta: float) -> void:
	_check_interactables()

	# Driving Utility Cart
	if active_cart != null and is_instance_valid(active_cart):
		global_position = active_cart.get_driver_seat_pos()
		velocity = Vector3.ZERO
		return

	# Riding Zipline
	if is_ziplining:
		var to_end := zip_target - (global_position + Vector3(0, 1.2, 0))
		if to_end.length() < 1.2:
			is_ziplining = false
			velocity = to_end.normalized() * 6.0 + Vector3(0, 4.0, 0)
		else:
			velocity = to_end.normalized() * zip_speed
			move_and_slide()
		return

	# Wall-run detection when airborne next to wallrun_surface
	is_wallrunning = false
	wallrun_normal = Vector3.ZERO
	if not is_on_floor() and is_on_wall():
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var obj := col.get_collider()
			if obj and obj.is_in_group("wallrun_surface"):
				is_wallrunning = true
				wallrun_normal = col.get_normal()
				break

	if not is_on_floor():
		var g_scale := 0.25 if is_wallrunning else 1.0
		velocity.y -= GRAVITY * gravity_mult_val * g_scale * delta
		if is_wallrunning and velocity.y < -1.2:
			velocity.y = -1.2

	if frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
		move_and_slide()
		return

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish_dir := (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	var sprinting := Input.is_action_pressed("sprint") and input_vec.y < -0.1 and not is_ads
	is_sprinting_now = sprinting and is_on_floor() and slide_timer <= 0.0 and not is_crouching
	var move_mult := float(weapon_def.get("move_speed_mult", 1.0)) * move_speed_mult_val

	if slide_enabled_val and Input.is_action_just_pressed("crouch_slide") and is_on_floor() and sprinting and slide_timer <= 0.0:
		slide_timer = SLIDE_DURATION
		slide_dir = wish_dir if wish_dir.length() > 0.1 else -transform.basis.z
		is_crouching = false
		SfxManager.play("slide", -7.0)

	if slide_timer > 0.0:
		slide_timer -= delta
		is_crouching = false
		var t := slide_timer / SLIDE_DURATION
		var cur_slide_spd := lerpf(WALK_SPEED * 0.85 * move_speed_mult_val, SLIDE_SPEED * move_mult, t)
		velocity.x = slide_dir.x * cur_slide_spd
		velocity.z = slide_dir.z * cur_slide_spd
	else:
		var wants_crouch := Input.is_action_pressed("crouch_slide") and is_on_floor()
		# Stay crouched if under a low 1.35m vent ceiling
		if not wants_crouch and is_crouching:
			var space := get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.8, 0), global_position + Vector3(0, 1.82, 0))
			q.exclude = [get_rid()]
			if not space.intersect_ray(q).is_empty():
				wants_crouch = true
		is_crouching = wants_crouch
		var base_spd := CROUCH_SPEED if is_crouching else (SPRINT_SPEED if (sprinting or is_wallrunning) else WALK_SPEED)
		var target_speed := base_spd * move_mult
		if is_ads:
			target_speed *= 0.72
		var accel := 18.0 if (is_on_floor() or is_wallrunning) else 6.5
		if wish_dir.length() > 0.01:
			velocity.x = move_toward(velocity.x, wish_dir.x * target_speed, accel * delta * 5.0)
			velocity.z = move_toward(velocity.z, wish_dir.z * target_speed, accel * delta * 5.0)
		else:
			velocity.x = move_toward(velocity.x, 0.0, accel * delta * 5.0)
			velocity.z = move_toward(velocity.z, 0.0, accel * delta * 5.0)

	# Adjust collision capsule height for slide-only low vents
	_set_capsule_height(1.05 if (slide_timer > 0.0 or is_crouching) else 1.76)

	if Input.is_action_just_pressed("jump"):
		if is_on_floor():
			velocity.y = JUMP_VELOCITY * jump_mult_val
			slide_timer = 0.0
			is_crouching = false
			SfxManager.play("jump", -11.0)
		elif is_wallrunning:
			# Crisp Wall-Hop away from the wall-run panel!
			velocity = wallrun_normal * 8.5 + (-transform.basis.z * 4.5) + Vector3(0.0, JUMP_VELOCITY * jump_mult_val * 1.12, 0.0)
			is_wallrunning = false
			SfxManager.play("jump", -9.0, 1.2)

	move_and_slide()

	var flat_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and flat_speed > 2.2 and slide_timer <= 0.0 and not is_crouching:
		bob_time += delta * flat_speed * 1.45
		step_timer -= delta
		if step_timer <= 0.0:
			step_timer = 0.30 if sprinting else 0.40
			SfxManager.play("footstep", -14.0, randf_range(0.92, 1.08))
	else:
		bob_time = lerpf(bob_time, 0.0, delta * 5.0)

func _process_local_combat(_delta: float) -> void:
	if frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		is_ads = false
		return

	is_ads = Input.is_action_pressed("ads")

	if Input.is_action_just_pressed("reload") and not is_reloading and not infinite_ammo_val and ammo < int(weapon_def["mag_size"]):
		_start_reload()
		return

	var mode := str(weapon_def["fire_mode"])
	var wants_fire := Input.is_action_pressed("fire") if mode == "auto" else Input.is_action_just_pressed("fire")
	if wants_fire and fire_cooldown <= 0.0 and not is_reloading and burst_remaining == 0:
		if ammo <= 0 and not infinite_ammo_val:
			_start_reload()
			return
		var rpm := float(weapon_def["rpm"])
		fire_cooldown = 60.0 / rpm
		_fire_single_shot()
		var b_count := int(weapon_def["burst_count"])
		if b_count > 1:
			burst_remaining = b_count - 1
			burst_timer = float(weapon_def["burst_delay"])

func _update_camera_and_viewmodel(delta: float) -> void:
	var target_cam_y := SLIDE_CAM_Y if slide_timer > 0.0 else (CROUCH_CAM_Y if is_crouching else STAND_CAM_Y)
	head.position.y = lerpf(head.position.y, target_cam_y, clampf(delta * 15.0, 0.0, 1.0))

	var target_roll := deg_to_rad(-5.5) if slide_timer > 0.0 else 0.0
	if is_wallrunning:
		var side := transform.basis.x.dot(wallrun_normal)
		target_roll = deg_to_rad(10.0 * (-1.0 if side > 0.0 else 1.0))
	camera.rotation.z = lerpf(camera.rotation.z, target_roll, clampf(delta * 12.0, 0.0, 1.0))

	var ads_fov := float(weapon_def["ads_fov"])
	var target_fov := ads_fov if is_ads else (base_fov + (6.0 if slide_timer > 0.0 else 0.0))
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 15.0, 0.0, 1.0))

	var scoped_ads := is_ads and bool(weapon_def["is_scoped"])
	weapon_pivot.visible = is_local and alive and not scoped_ads

	var bob_x := sin(bob_time) * (0.004 if is_ads else 0.013)
	var bob_y: float = absf(cos(bob_time)) * (0.004 if is_ads else 0.015)
	var reload_dip := -0.16 if is_reloading else 0.0

	var base_vm := Vector3(0.0, -0.145, -0.35) if is_ads else Vector3(0.24, -0.21, -0.44)
	var target_vm := base_vm + Vector3(bob_x + sway_offset.x, -bob_y + sway_offset.y + reload_dip, recoil_kick_z)
	weapon_pivot.position = weapon_pivot.position.lerp(target_vm, clampf(delta * 18.0, 0.0, 1.0))

	var target_vm_rot := Vector3(recoil_kick_rot + (-0.45 if is_reloading else 0.0), 0.0, -0.18 if slide_timer > 0.0 else 0.0)
	weapon_pivot.rotation = weapon_pivot.rotation.lerp(target_vm_rot, clampf(delta * 16.0, 0.0, 1.0))

	hud_sync_accum += delta
	if hud_sync_accum >= 0.033:
		hud_sync_accum = 0.0
		var cur_spread := _compute_crosshair_spread()
		if absf(cur_spread - last_emitted_spread) > 0.35 or scoped_ads != last_emitted_scoped:
			_emit_stats()

func _start_reload() -> void:
	is_reloading = true
	reload_timer = float(weapon_def["reload_time"])
	if is_local:
		SfxManager.play("reload", -9.0, 0.9)
	_emit_stats()

func _can_damage(target: PlayerController) -> bool:
	if target == null or target == self or not target.alive:
		return false
	if team_mode == "2_team" and target.team == team and not friendly_fire_val:
		return false
	return true

func _fire_single_shot() -> void:
	if not infinite_ammo_val:
		if ammo <= 0:
			return
		ammo -= 1
	if is_local:
		SfxManager.play("shoot_" + weapon_id, -5.0, randf_range(0.96, 1.04))

	if muzzle_flash_mesh:
		muzzle_flash_mesh.visible = true
	if muzzle_light:
		muzzle_light.visible = true
	muzzle_flash_timer = 0.045

	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var end_pos := origin + forward * 120.0

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end_pos)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)

	var tracer_end := end_pos
	if not hit.is_empty():
		tracer_end = hit["position"]
		var collider = hit["collider"]
		if collider is PlayerController and _can_damage(collider):
			var target_player: PlayerController = collider
			var hit_height := tracer_end.y - target_player.global_position.y
			var is_headshot := hit_height >= 1.36
			var base_dmg := float(weapon_def["head_damage"] if is_headshot else weapon_def["body_damage"])
			var dmg := base_dmg * damage_mult_val * (headshot_mult_val if is_headshot else 1.0)
			var broke := target_player.apply_damage(dmg, player_id, is_headshot, weapon_id)
			if is_local and target_player.is_remote_networked:
				NetworkManager.send_hit(target_player.player_id, dmg, is_headshot)
			_spawn_impact_spark(tracer_end, Color(0.22, 0.85, 1.0) if (target_player.shield > 0.0 or broke) else Color(1.0, 0.25, 0.25))
			if is_local:
				if broke:
					SfxManager.play("shield_break", -4.0)
				elif is_headshot:
					SfxManager.play("hit_head", -4.0)
				else:
					SfxManager.play("hit_body", -6.0)
				hit_confirmed.emit(is_headshot, broke, dmg)
		else:
			if collider.has_method("apply_prop_damage"):
				collider.apply_prop_damage(float(weapon_def["body_damage"]) * damage_mult_val)
			elif collider.has_method("apply_shot_impulse"):
				collider.apply_shot_impulse(tracer_end, forward, float(weapon_def["body_damage"]) * 4.5)
			_spawn_impact_spark(tracer_end, Color(1.0, 0.85, 0.4))

	var tracer_start := origin + camera.global_transform.basis.x * 0.14 - camera.global_transform.basis.y * 0.08
	_spawn_tracer(tracer_start, tracer_end)
	if is_local and NetworkManager.is_online_match:
		NetworkManager.send_shot(tracer_start, tracer_end, weapon_id)

	var pitch_kick := deg_to_rad(float(weapon_def["recoil_pitch"])) * (0.72 if is_ads else 1.0)
	var yaw_kick := deg_to_rad(randf_range(-1.0, 1.0) * float(weapon_def["recoil_yaw"]))
	head.rotation.x = clampf(head.rotation.x + pitch_kick, deg_to_rad(-85.0), deg_to_rad(85.0))
	rotate_y(yaw_kick)
	recoil_kick_z = clampf(recoil_kick_z + 0.055, 0.0, 0.12)
	recoil_kick_rot = clampf(recoil_kick_rot + 0.12, 0.0, 0.28)
	crosshair_bloom = clampf(crosshair_bloom + 12.0, 0.0, 32.0)

	if is_local:
		_emit_stats()

func _spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.2:
		return
	var tracer := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.022, 0.022, dist)
	tracer.mesh = mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.94, 0.6)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.35)
	mat.emission_energy_multiplier = 2.4
	tracer.material_override = mat

	get_tree().current_scene.add_child(tracer)
	tracer.global_position = from_pos.lerp(to_pos, 0.5)
	tracer.look_at(to_pos, Vector3.UP)
	get_tree().create_timer(0.055).timeout.connect(tracer.queue_free)

func _spawn_impact_spark(pos: Vector3, col: Color) -> void:
	var spark := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	spark.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.2
	spark.material_override = mat
	get_tree().current_scene.add_child(spark)
	spark.global_position = pos
	get_tree().create_timer(0.09).timeout.connect(spark.queue_free)

func apply_damage(amount: float, attacker_id: int, was_headshot: bool, atk_weapon_id: String = "") -> bool:
	if not alive or spawn_protection_timer > 0.0:
		return false
	time_since_damage = 0.0
	var had_shield := shield > 0.0
	var remaining := amount

	if shield > 0.0:
		var absorbed := minf(shield, remaining)
		shield -= absorbed
		remaining -= absorbed

	var shield_broken := had_shield and shield <= 0.0
	if shield_aura_mesh:
		shield_aura_mesh.visible = shield > 1.0

	if remaining > 0.0:
		health = maxf(0.0, health - remaining)

	if is_local:
		if shield_broken:
			SfxManager.play("shield_break", -5.0)
		else:
			SfxManager.play("damage_taken", -6.0)
		took_damage.emit(amount, shield_broken)
		_emit_stats()

	if health <= 0.0:
		set_eliminated_state()
		died.emit(player_id, attacker_id, was_headshot, atk_weapon_id)

	return shield_broken

func _pick_bot_target() -> PlayerController:
	if bot_targets_provider.is_valid():
		var candidates: Array = bot_targets_provider.call()
		var best: PlayerController = null
		var best_dist := 1e9
		for c in candidates:
			if c is PlayerController and _can_damage(c):
				var d := global_position.distance_squared_to(c.global_position)
				if d < best_dist:
					best_dist = d
					best = c
		return best
	if bot_target != null and _can_damage(bot_target):
		return bot_target
	return null

func _process_bot_ai(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * gravity_mult_val * delta

	var target := _pick_bot_target()
	if frozen or target == null:
		is_ads = false
		is_crouching = false
		is_sprinting_now = false
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		move_and_slide()
		return

	bot_decision_timer -= delta
	if bot_decision_timer <= 0.0:
		bot_decision_timer = randf_range(0.55, 1.45) if bot_difficulty >= 1 else randf_range(1.1, 2.0)
		bot_strafe_dir = -1.0 if randf() < 0.5 else 1.0
		# Sweaty bots occasionally crouch-strafe mid-fight
		if bot_difficulty == 2 and slide_timer <= 0.0 and randf() < 0.35:
			bot_crouch_timer = randf_range(0.45, 1.1)

	if bot_crouch_timer > 0.0:
		bot_crouch_timer -= delta
	if bot_slide_cooldown > 0.0:
		bot_slide_cooldown -= delta

	var to_target := target.global_position - global_position
	var flat_dir := Vector3(to_target.x, 0.0, to_target.z)
	var dist := flat_dir.length()
	if dist > 0.1:
		var look_yaw := atan2(-flat_dir.x, -flat_dir.z)
		var turn_spd := 4.5 + float(bot_difficulty) * 3.2
		rotation.y = lerp_angle(rotation.y, look_yaw, clampf(delta * turn_spd, 0.0, 1.0))
		if head:
			var dy := (target.global_position.y + 1.2) - (global_position.y + 1.5)
			var desired_pitch := clampf(atan2(dy, dist), -0.7, 0.7)
			head.rotation.x = lerpf(head.rotation.x, desired_pitch, clampf(delta * 10.0, 0.0, 1.0))

	var move_dir := Vector3.ZERO
	if dist > 15.0:
		move_dir = flat_dir.normalized()
	elif dist < 5.5:
		move_dir = -flat_dir.normalized()
	move_dir += transform.basis.x * bot_strafe_dir * (0.65 + float(bot_difficulty) * 0.2)
	if move_dir.length() > 0.01:
		move_dir = move_dir.normalized()

	# Sweaty bots sprint to close distance and trigger tactical slides!
	var bot_sprinting := bot_difficulty >= 2 and dist > 10.0 and not is_ads and slide_timer <= 0.0 and bot_crouch_timer <= 0.0
	if bot_difficulty >= 2 and slide_enabled_val and is_on_floor() and slide_timer <= 0.0 and bot_slide_cooldown <= 0.0 and dist > 6.5 and dist < 24.0:
		slide_timer = SLIDE_DURATION
		slide_dir = move_dir if move_dir.length() > 0.1 else flat_dir.normalized()
		bot_slide_cooldown = randf_range(2.2, 4.2)
		bot_crouch_timer = 0.0
		is_crouching = false
		SfxManager.play("slide", clampf(-8.0 - dist * 0.35, -24.0, -8.0))

	if slide_timer > 0.0:
		slide_timer -= delta
		is_crouching = false
		is_sprinting_now = false
		var t := slide_timer / SLIDE_DURATION
		var cur_slide_spd := lerpf(WALK_SPEED * 0.85 * move_speed_mult_val, SLIDE_SPEED * move_speed_mult_val, t)
		velocity.x = slide_dir.x * cur_slide_spd
		velocity.z = slide_dir.z * cur_slide_spd
	else:
		is_crouching = bot_crouch_timer > 0.0 and is_on_floor()
		is_sprinting_now = bot_sprinting
		var spd_base := CROUCH_SPEED if is_crouching else (SPRINT_SPEED if bot_sprinting else WALK_SPEED)
		var bot_speed := spd_base * move_speed_mult_val * (0.68 + float(bot_difficulty) * 0.16)
		velocity.x = move_toward(velocity.x, move_dir.x * bot_speed, 16.0 * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * bot_speed, 16.0 * delta)

	_set_capsule_height(1.05 if (slide_timer > 0.0 or is_crouching) else 1.76)

	if bot_difficulty >= 1 and is_on_floor() and slide_timer <= 0.0:
		bot_jump_timer -= delta
		if bot_jump_timer <= 0.0:
			bot_jump_timer = randf_range(1.6, 3.4) if bot_difficulty == 2 else randf_range(3.0, 5.5)
			velocity.y = JUMP_VELOCITY * jump_mult_val * 0.92

	move_and_slide()

	var eye := global_position + Vector3(0, 1.5, 0)
	var target_chest := target.global_position + Vector3(0, 1.22, 0)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(eye, target_chest)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)

	var has_los: bool = (not hit.is_empty() and hit["collider"] == target)
	# Sweaty bots visibly ADS when engaging with LOS (and not reloading/sliding)
	is_ads = has_los and not is_reloading and slide_timer <= 0.0 and (bot_difficulty == 2 or (bot_difficulty == 1 and dist > 12.0))

	if has_los and not is_reloading:
		if ammo <= 0 and not infinite_ammo_val:
			_start_reload()
			return
		bot_fire_delay -= delta
		if bot_fire_delay <= 0.0 and fire_cooldown <= 0.0:
			var rpm := float(weapon_def["rpm"])
			var min_cd := 0.45 - float(bot_difficulty) * 0.12
			fire_cooldown = maxf(60.0 / rpm, min_cd)
			bot_fire_delay = randf_range(0.08, 0.24) if bot_difficulty == 2 else randf_range(0.22, 0.48)
			_bot_fire_at(eye, target_chest, target)
	else:
		bot_fire_delay = 0.22

func _bot_fire_at(eye: Vector3, target_pos: Vector3, target: PlayerController) -> void:
	if not infinite_ammo_val:
		ammo = maxi(0, ammo - 1)
	var dist_to_player := eye.distance_to(target_pos)
	var vol_db := clampf(-5.0 - dist_to_player * 0.45, -24.0, -5.0)
	SfxManager.play("shoot_" + weapon_id, vol_db, randf_range(0.92, 1.04))

	var spread_mag := 0.65 - float(bot_difficulty) * 0.22
	var spread := Vector3(randf_range(-spread_mag, spread_mag), randf_range(-spread_mag * 0.7, spread_mag * 0.7), randf_range(-spread_mag, spread_mag))
	var aim_point := target_pos + spread
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(eye, eye + (aim_point - eye).normalized() * 90.0)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	var end_pos := aim_point
	if not hit.is_empty():
		end_pos = hit["position"]
		if hit["collider"] == target and _can_damage(target):
			var is_hs := (end_pos.y - target.global_position.y) >= 1.36
			var dmg_scale := (0.55 + float(bot_difficulty) * 0.20) * damage_mult_val * (headshot_mult_val if is_hs else 1.0)
			var dmg := float(weapon_def["head_damage"] if is_hs else weapon_def["body_damage"]) * dmg_scale
			target.apply_damage(dmg, player_id, is_hs, weapon_id)
			if NetworkManager.is_online_match and NetworkManager.is_room_host() and target.is_remote_networked:
				NetworkManager.send_actor_hit(player_id, target.player_id, dmg, is_hs)
	_spawn_tracer(eye, end_pos)
	if NetworkManager.is_online_match and NetworkManager.is_room_host():
		NetworkManager.send_actor_shot(player_id, eye, end_pos, weapon_id)

func _compute_crosshair_spread() -> float:
	var speed_spread := Vector2(velocity.x, velocity.z).length() * 1.15
	return (3.0 if is_ads else (8.0 + speed_spread)) + crosshair_bloom

func _emit_stats() -> void:
	if not is_local:
		return
	var w_name := str(weapon_def.get("name", weapon_id))
	var max_mag := int(weapon_def.get("mag_size", 30))
	var scoped_ads := is_ads and bool(weapon_def.get("is_scoped", false))
	var total_spread := _compute_crosshair_spread()
	last_emitted_spread = total_spread
	last_emitted_scoped = scoped_ads
	stats_changed.emit(shield, max_shield_val, health, max_health_val, ammo, max_mag, is_reloading, w_name, scoped_ads, total_spread)
