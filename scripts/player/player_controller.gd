extends CharacterBody3D
class_name PlayerController

# Upgraded Arena-Tactical Hybrid FPS Controller:
# - Multi-part 3D weapon viewmodels with sway, bob, recoil kickback, muzzle flash, reload dip
# - Sprint, Slide (with camera roll tilt), Jump-peek, ADS FOV zoom
# - Halo-style 50 HP + 100 Recharging Shield (4.0s delay) with visual aura & SFX
# - Stylized Spartan/Tactical opponent silhouette + difficulty-scaled Practice Bot AI

signal died(victim_slot: int, killer_slot: int, was_headshot: bool)
signal hit_confirmed(was_headshot: bool, shield_broken: bool, damage: float)
signal took_damage(amount: float, shield_broken: bool)
signal stats_changed(shield: float, health: float, ammo: int, max_ammo: int, reloading: bool, weapon_name: String, is_scoped_ads: bool, crosshair_spread: float)

const WALK_SPEED: float = 7.4
const CROUCH_SPEED: float = 4.2
const SPRINT_SPEED: float = 9.8
const SLIDE_SPEED: float = 14.0
const SLIDE_DURATION: float = 0.65
const JUMP_VELOCITY: float = 5.7
const GRAVITY: float = 15.8

const MAX_SHIELD: float = 100.0
const MAX_HEALTH: float = 50.0
const SHIELD_REGEN_DELAY: float = 4.0
const SHIELD_REGEN_RATE: float = 36.0

const STAND_CAM_Y: float = 1.56
const CROUCH_CAM_Y: float = 1.02
const SLIDE_CAM_Y: float = 0.88

var slot: int = 0
var is_local: bool = true
var is_bot: bool = false
var is_remote_networked: bool = false
var frozen: bool = false
var alive: bool = true
var mouse_sensitivity: float = 0.0022
var base_fov: float = 84.0
var bot_difficulty: int = 1

# Remote interpolation & network send throttle
var remote_target_pos: Vector3 = Vector3.ZERO
var remote_target_yaw: float = 0.0
var net_send_accum: float = 0.0

# Health & Shield
var shield: float = MAX_SHIELD
var health: float = MAX_HEALTH
var time_since_damage: float = 99.0
var was_recharging: bool = false

# Movement & feel state
var slide_timer: float = 0.0
var slide_dir: Vector3 = Vector3.ZERO
var is_crouching: bool = false
var is_ads: bool = false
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
var bot_strafe_dir: float = 1.0
var bot_decision_timer: float = 0.0
var bot_fire_delay: float = 0.0
var bot_jump_timer: float = 2.0

# Scene nodes
var head: Node3D
var camera: Camera3D
var weapon_pivot: Node3D
var muzzle_flash_mesh: MeshInstance3D
var muzzle_light: OmniLight3D
var character_visuals: Node3D
var shield_aura_mesh: MeshInstance3D
var body_collision: CollisionShape3D

func _ready() -> void:
	_build_character_nodes()
	equip_weapon(weapon_id)
	_emit_stats()

func _build_character_nodes() -> void:
	body_collision = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.76
	body_collision.shape = cap
	body_collision.position = Vector3(0, 0.88, 0)
	add_child(body_collision)

	# Stylized tactical armored opponent model (hidden for local player)
	character_visuals = Node3D.new()
	character_visuals.visible = not is_local
	add_child(character_visuals)
	_rebuild_opponent_visuals()

	# First-person head & camera
	head = Node3D.new()
	head.position = Vector3(0, STAND_CAM_Y, 0)
	add_child(head)

	camera = Camera3D.new()
	camera.fov = base_fov
	camera.current = is_local
	head.add_child(camera)

	# Weapon pivot attached to camera
	weapon_pivot = Node3D.new()
	weapon_pivot.position = Vector3(0.24, -0.21, -0.44)
	weapon_pivot.visible = is_local
	camera.add_child(weapon_pivot)

	# Muzzle flash visual + brief light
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

	var armor_col := Color(0.88, 0.24, 0.28) if slot == 1 else Color(0.20, 0.68, 0.95)
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.14, 0.16, 0.20)
	dark_mat.roughness = 0.65

	var armor_mat := StandardMaterial3D.new()
	armor_mat.albedo_color = armor_col
	armor_mat.roughness = 0.35
	armor_mat.metallic = 0.35

	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(1.0, 0.82, 0.22)
	visor_mat.emission_enabled = true
	visor_mat.emission = Color(1.0, 0.75, 0.15)
	visor_mat.emission_energy_multiplier = 1.6

	# Legs
	_add_part(character_visuals, Vector3(-0.14, 0.42, 0), Vector3(0.18, 0.82, 0.2), dark_mat)
	_add_part(character_visuals, Vector3(0.14, 0.42, 0), Vector3(0.18, 0.82, 0.2), dark_mat)
	# Armored torso
	_add_part(character_visuals, Vector3(0, 1.05, 0), Vector3(0.52, 0.58, 0.30), armor_mat)
	# Shoulder pads
	_add_part(character_visuals, Vector3(-0.34, 1.24, 0), Vector3(0.18, 0.22, 0.26), armor_mat)
	_add_part(character_visuals, Vector3(0.34, 1.24, 0), Vector3(0.18, 0.22, 0.26), armor_mat)
	# Helmet & glowing Spartan visor
	_add_part(character_visuals, Vector3(0, 1.56, 0), Vector3(0.32, 0.34, 0.34), armor_mat)
	_add_part(character_visuals, Vector3(0, 1.57, -0.15), Vector3(0.26, 0.13, 0.08), visor_mat)
	# Held rifle silhouette
	_add_part(character_visuals, Vector3(0.24, 1.12, -0.34), Vector3(0.08, 0.11, 0.58), dark_mat)

	# Translucent shield energy aura (disappears when opponent's shield is broken!)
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
	character_visuals.add_child(shield_aura_mesh)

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
	armor_cuff.albedo_color = Color(0.24, 0.29, 0.36)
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

	var gun_polymer := StandardMaterial3D.new()
	gun_polymer.albedo_color = Color(0.13, 0.15, 0.19)
	gun_polymer.roughness = 0.52
	gun_polymer.metallic = 0.25

	var gun_steel := StandardMaterial3D.new()
	gun_steel.albedo_color = Color(0.28, 0.32, 0.38)
	gun_steel.roughness = 0.30
	gun_steel.metallic = 0.78

	var optic_lens := StandardMaterial3D.new()
	optic_lens.albedo_color = Color(0.15, 0.75, 0.95)
	optic_lens.emission_enabled = true
	optic_lens.emission = Color(0.15, 0.75, 0.95)
	optic_lens.emission_energy_multiplier = 1.1

	var accent_col: Color = weapon_def.get("color", Color(0.22, 0.74, 0.97))
	var accent := StandardMaterial3D.new()
	accent.albedo_color = accent_col
	accent.roughness = 0.35
	accent.metallic = 0.4

	match weapon_id:
		"sniper":
			_add_fp_arms(false)
			# Sculpted chassis + fluted cylindrical barrel + muzzle brake + long scope tube
			_add_part(weapon_pivot, Vector3(0, -0.01, -0.06), Vector3(0.068, 0.095, 0.46), gun_polymer)
			_add_part(weapon_pivot, Vector3(0, 0.032, -0.08), Vector3(0.052, 0.028, 0.36), gun_steel)
			_add_cyl(weapon_pivot, Vector3(0, 0.025, -0.50), 0.017, 0.46, gun_steel)
			_add_cyl(weapon_pivot, Vector3(0, 0.025, -0.74), 0.024, 0.06, gun_polymer)
			# Scope tube + bells
			_add_cyl(weapon_pivot, Vector3(0, 0.092, -0.08), 0.020, 0.28, gun_steel)
			_add_cyl(weapon_pivot, Vector3(0, 0.092, -0.23), 0.028, 0.06, gun_polymer)
			_add_cyl(weapon_pivot, Vector3(0, 0.092, 0.05), 0.025, 0.05, gun_polymer)
			_add_part(weapon_pivot, Vector3(0, -0.085, -0.05), Vector3(0.042, 0.11, 0.085), gun_steel)
			_add_part(weapon_pivot, Vector3(0, 0.005, -0.18), Vector3(0.074, 0.014, 0.22), accent)
			muzzle_flash_mesh.position = Vector3(0, 0.025, -0.78)
		"battle_rifle":
			_add_fp_arms(false)
			# Halo BR bullpup silhouette with carry-handle optic & rear magazine
			_add_part(weapon_pivot, Vector3(0, 0.0, -0.04), Vector3(0.072, 0.105, 0.46), gun_polymer)
			_add_cyl(weapon_pivot, Vector3(0, 0.02, -0.38), 0.018, 0.28, gun_steel)
			_add_part(weapon_pivot, Vector3(0, 0.082, -0.04), Vector3(0.038, 0.036, 0.24), gun_steel)
			_add_cyl(weapon_pivot, Vector3(0, 0.095, -0.04), 0.018, 0.14, gun_polymer)
			_add_part(weapon_pivot, Vector3(0, 0.095, 0.032), Vector3(0.022, 0.022, 0.01), optic_lens)
			_add_part(weapon_pivot, Vector3(0, -0.09, 0.11), Vector3(0.044, 0.13, 0.08), gun_steel)
			_add_part(weapon_pivot, Vector3(0, 0.02, -0.15), Vector3(0.078, 0.016, 0.20), accent)
			muzzle_flash_mesh.position = Vector3(0, 0.02, -0.54)
		"hand_cannon":
			_add_fp_arms(true)
			# Heavy slide + cylindrical barrel bore + angled ergonomic grip
			_add_part(weapon_pivot, Vector3(0, 0.025, -0.09), Vector3(0.048, 0.068, 0.27), gun_steel)
			_add_part(weapon_pivot, Vector3(0, -0.012, -0.07), Vector3(0.044, 0.032, 0.22), gun_polymer)
			_add_cyl(weapon_pivot, Vector3(0, 0.028, -0.22), 0.014, 0.06, gun_polymer)
			var grip := _add_part(weapon_pivot, Vector3(0, -0.068, 0.025), Vector3(0.042, 0.125, 0.075), gun_polymer)
			grip.rotation_degrees.x = 16.0
			_add_part(weapon_pivot, Vector3(0, 0.062, -0.20), Vector3(0.012, 0.014, 0.02), accent)
			muzzle_flash_mesh.position = Vector3(0, 0.028, -0.27)
		"smg":
			_add_fp_arms(false)
			# Compact receiver + suppressed cylindrical barrel + angled stick mag + holo sight
			_add_part(weapon_pivot, Vector3(0, 0.0, -0.05), Vector3(0.062, 0.088, 0.30), gun_polymer)
			_add_cyl(weapon_pivot, Vector3(0, 0.012, -0.28), 0.020, 0.18, gun_steel)
			var smg_mag := _add_part(weapon_pivot, Vector3(0, -0.105, -0.10), Vector3(0.032, 0.17, 0.048), gun_steel)
			smg_mag.rotation_degrees.x = -12.0
			_add_part(weapon_pivot, Vector3(0, 0.062, -0.03), Vector3(0.034, 0.032, 0.065), gun_steel)
			_add_part(weapon_pivot, Vector3(0, 0.062, 0.004), Vector3(0.022, 0.020, 0.008), optic_lens)
			_add_part(weapon_pivot, Vector3(0, 0.02, -0.10), Vector3(0.068, 0.014, 0.14), accent)
			muzzle_flash_mesh.position = Vector3(0, 0.012, -0.39)
		_:
			_add_fp_arms(false)
			# Tactical Carbine / Vandal silhouette: upper/lower receiver, tubular barrel, curved mag, red-dot optic
			_add_part(weapon_pivot, Vector3(0, 0.0, -0.05), Vector3(0.066, 0.095, 0.40), gun_polymer)
			_add_part(weapon_pivot, Vector3(0, 0.035, -0.08), Vector3(0.052, 0.026, 0.36), gun_steel)
			_add_cyl(weapon_pivot, Vector3(0, 0.018, -0.36), 0.017, 0.26, gun_steel)
			_add_cyl(weapon_pivot, Vector3(0, 0.018, -0.49), 0.022, 0.05, gun_polymer)
			var ar_mag := _add_part(weapon_pivot, Vector3(0, -0.10, -0.11), Vector3(0.038, 0.15, 0.065), gun_steel)
			ar_mag.rotation_degrees.x = -14.0
			_add_part(weapon_pivot, Vector3(0, 0.068, -0.02), Vector3(0.038, 0.034, 0.08), gun_steel)
			_add_part(weapon_pivot, Vector3(0, 0.068, 0.022), Vector3(0.024, 0.022, 0.008), optic_lens)
			_add_part(weapon_pivot, Vector3(0, 0.018, -0.16), Vector3(0.072, 0.014, 0.18), accent)
			muzzle_flash_mesh.position = Vector3(0, 0.018, -0.53)

func setup_player(p_slot: int, p_local: bool, p_bot: bool, p_bot_diff: int = 1, p_remote: bool = false) -> void:
	slot = p_slot
	is_local = p_local
	is_bot = p_bot
	is_remote_networked = p_remote
	bot_difficulty = p_bot_diff
	if character_visuals:
		character_visuals.visible = not is_local
		_rebuild_opponent_visuals()
	if camera:
		camera.current = is_local
	if weapon_pivot:
		weapon_pivot.visible = is_local

func reset_for_round(spawn_xf: Transform3D, new_weapon_id: String) -> void:
	global_transform = spawn_xf
	remote_target_pos = spawn_xf.origin
	remote_target_yaw = rotation.y
	velocity = Vector3.ZERO
	shield = MAX_SHIELD
	health = MAX_HEALTH
	time_since_damage = 99.0
	was_recharging = false
	alive = true
	slide_timer = 0.0
	is_ads = false
	is_reloading = false
	burst_remaining = 0
	recoil_kick_z = 0.0
	recoil_kick_rot = 0.0
	crosshair_bloom = 0.0
	if head:
		head.rotation = Vector3.ZERO
		head.position.y = STAND_CAM_Y
	if shield_aura_mesh:
		shield_aura_mesh.visible = true
	equip_weapon(new_weapon_id)
	_emit_stats()

func equip_weapon(new_weapon_id: String) -> void:
	weapon_id = new_weapon_id
	weapon_def = WeaponCatalog.get_weapon(weapon_id)
	ammo = int(weapon_def["mag_size"])
	is_reloading = false
	fire_cooldown = 0.0
	burst_remaining = 0
	_rebuild_weapon_viewmodel()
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

	_update_shield_regen(delta)
	_update_weapon_timers(delta)

	if is_local:
		_process_local_movement(delta)
		_process_local_combat(delta)
		_update_camera_and_viewmodel(delta)
		if NetworkManager.is_online_match:
			net_send_accum += delta
			if net_send_accum >= 0.033:
				net_send_accum = 0.0
				NetworkManager.send_player_state(global_position, rotation.y, head.rotation.x, slide_timer > 0.0)
	elif is_bot:
		_process_bot_ai(delta)
	elif is_remote_networked:
		global_position = global_position.lerp(remote_target_pos, clampf(delta * 18.0, 0.0, 1.0))
		rotation.y = lerp_angle(rotation.y, remote_target_yaw, clampf(delta * 18.0, 0.0, 1.0))

func apply_remote_state(pos: Vector3, rot_y: float, _head_x: float, _sliding: bool) -> void:
	remote_target_pos = pos
	remote_target_yaw = rot_y

func play_remote_shot(from_pos: Vector3, to_pos: Vector3, w_id: String) -> void:
	_spawn_tracer(from_pos, to_pos)
	SfxManager.play("shoot_" + w_id, -10.0, randf_range(0.95, 1.05))

func _update_shield_regen(delta: float) -> void:
	time_since_damage += delta
	if time_since_damage >= SHIELD_REGEN_DELAY and shield < MAX_SHIELD:
		if not was_recharging and is_local:
			SfxManager.play("shield_recharge", -9.0)
		was_recharging = true
		shield = minf(MAX_SHIELD, shield + SHIELD_REGEN_RATE * delta)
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
			if ammo > 0:
				_fire_single_shot()

	recoil_kick_z = lerpf(recoil_kick_z, 0.0, clampf(delta * 16.0, 0.0, 1.0))
	recoil_kick_rot = lerpf(recoil_kick_rot, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	sway_offset = sway_offset.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	crosshair_bloom = lerpf(crosshair_bloom, 0.0, clampf(delta * 8.0, 0.0, 1.0))

func _process_local_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
		move_and_slide()
		return

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish_dir := (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	var sprinting := Input.is_action_pressed("sprint") and input_vec.y < -0.1 and not is_ads
	var move_mult := float(weapon_def.get("move_speed_mult", 1.0))

	if Input.is_action_just_pressed("crouch_slide") and is_on_floor() and sprinting and slide_timer <= 0.0:
		slide_timer = SLIDE_DURATION
		slide_dir = wish_dir if wish_dir.length() > 0.1 else -transform.basis.z
		is_crouching = false
		SfxManager.play("slide", -7.0)

	if slide_timer > 0.0:
		slide_timer -= delta
		is_crouching = false
		var t := slide_timer / SLIDE_DURATION
		var cur_slide_spd := lerpf(WALK_SPEED * 0.85, SLIDE_SPEED * move_mult, t)
		velocity.x = slide_dir.x * cur_slide_spd
		velocity.z = slide_dir.z * cur_slide_spd
	else:
		is_crouching = Input.is_action_pressed("crouch_slide") and is_on_floor()
		var base_spd := CROUCH_SPEED if is_crouching else (SPRINT_SPEED if sprinting else WALK_SPEED)
		var target_speed := base_spd * move_mult
		if is_ads:
			target_speed *= 0.72
		var accel := 18.0 if is_on_floor() else 6.5
		if wish_dir.length() > 0.01:
			velocity.x = move_toward(velocity.x, wish_dir.x * target_speed, accel * delta * 5.0)
			velocity.z = move_toward(velocity.z, wish_dir.z * target_speed, accel * delta * 5.0)
		else:
			velocity.x = move_toward(velocity.x, 0.0, accel * delta * 5.0)
			velocity.z = move_toward(velocity.z, 0.0, accel * delta * 5.0)

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		slide_timer = 0.0
		is_crouching = false
		SfxManager.play("jump", -11.0)

	move_and_slide()

	# Footstep cadence (silent while crouching!)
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

	if Input.is_action_just_pressed("reload") and not is_reloading and ammo < int(weapon_def["mag_size"]):
		_start_reload()
		return

	var mode := str(weapon_def["fire_mode"])
	var wants_fire := Input.is_action_pressed("fire") if mode == "auto" else Input.is_action_just_pressed("fire")
	if wants_fire and fire_cooldown <= 0.0 and not is_reloading and burst_remaining == 0:
		if ammo <= 0:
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

	# Slide camera roll for crisp COD/Apex feel
	var target_roll := deg_to_rad(-5.5) if slide_timer > 0.0 else 0.0
	camera.rotation.z = lerpf(camera.rotation.z, target_roll, clampf(delta * 12.0, 0.0, 1.0))

	var ads_fov := float(weapon_def["ads_fov"])
	var target_fov := ads_fov if is_ads else (base_fov + (6.0 if slide_timer > 0.0 else 0.0))
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 15.0, 0.0, 1.0))

	var scoped_ads := is_ads and bool(weapon_def["is_scoped"])
	weapon_pivot.visible = is_local and not scoped_ads

	var bob_x := sin(bob_time) * (0.004 if is_ads else 0.013)
	var bob_y: float = absf(cos(bob_time)) * (0.004 if is_ads else 0.015)
	var reload_dip := -0.16 if is_reloading else 0.0

	var base_vm := Vector3(0.0, -0.145, -0.35) if is_ads else Vector3(0.24, -0.21, -0.44)
	var target_vm := base_vm + Vector3(bob_x + sway_offset.x, -bob_y + sway_offset.y + reload_dip, recoil_kick_z)
	weapon_pivot.position = weapon_pivot.position.lerp(target_vm, clampf(delta * 18.0, 0.0, 1.0))

	var target_vm_rot := Vector3(recoil_kick_rot + (-0.45 if is_reloading else 0.0), 0.0, -0.18 if slide_timer > 0.0 else 0.0)
	weapon_pivot.rotation = weapon_pivot.rotation.lerp(target_vm_rot, clampf(delta * 16.0, 0.0, 1.0))

	# Only push HUD updates at ~30Hz or when spread/scope changes noticeably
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

func _fire_single_shot() -> void:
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
		if collider is PlayerController and collider != self:
			var target_player: PlayerController = collider
			var hit_height := tracer_end.y - target_player.global_position.y
			var is_headshot := hit_height >= 1.36
			var dmg := float(weapon_def["head_damage"] if is_headshot else weapon_def["body_damage"])
			var broke := target_player.apply_damage(dmg, slot, is_headshot)
			if is_local and target_player.is_remote_networked:
				NetworkManager.send_hit(dmg, is_headshot)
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
			_spawn_impact_spark(tracer_end, Color(1.0, 0.85, 0.4))

	var tracer_start := origin + camera.global_transform.basis.x * 0.14 - camera.global_transform.basis.y * 0.08
	_spawn_tracer(tracer_start, tracer_end)
	if is_local and NetworkManager.is_online_match:
		NetworkManager.send_shot(tracer_start, tracer_end, weapon_id)

	# Predictable vertical recoil + viewmodel kickback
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

func apply_damage(amount: float, attacker_slot: int, was_headshot: bool) -> bool:
	if not alive:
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
		alive = false
		died.emit(slot, attacker_slot, was_headshot)

	return shield_broken

func _process_bot_ai(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if frozen or bot_target == null or not bot_target.alive:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		move_and_slide()
		return

	bot_decision_timer -= delta
	if bot_decision_timer <= 0.0:
		bot_decision_timer = randf_range(0.55, 1.45) if bot_difficulty >= 1 else randf_range(1.1, 2.0)
		bot_strafe_dir = -1.0 if randf() < 0.5 else 1.0

	var to_target := bot_target.global_position - global_position
	var flat_dir := Vector3(to_target.x, 0.0, to_target.z)
	var dist := flat_dir.length()
	if dist > 0.1:
		var look_yaw := atan2(-flat_dir.x, -flat_dir.z)
		var turn_spd := 4.5 + float(bot_difficulty) * 3.0
		rotation.y = lerp_angle(rotation.y, look_yaw, clampf(delta * turn_spd, 0.0, 1.0))

	var move_dir := Vector3.ZERO
	if dist > 15.0:
		move_dir = flat_dir.normalized()
	elif dist < 5.5:
		move_dir = -flat_dir.normalized()
	move_dir += transform.basis.x * bot_strafe_dir * (0.65 + float(bot_difficulty) * 0.2)
	move_dir = move_dir.normalized()

	var bot_speed := WALK_SPEED * (0.68 + float(bot_difficulty) * 0.16)
	velocity.x = move_toward(velocity.x, move_dir.x * bot_speed, 16.0 * delta)
	velocity.z = move_toward(velocity.z, move_dir.z * bot_speed, 16.0 * delta)

	# Jump-peek on Medium/Sweaty
	if bot_difficulty >= 1 and is_on_floor():
		bot_jump_timer -= delta
		if bot_jump_timer <= 0.0:
			bot_jump_timer = randf_range(1.6, 3.4) if bot_difficulty == 2 else randf_range(3.0, 5.5)
			velocity.y = JUMP_VELOCITY * 0.92

	move_and_slide()

	var eye := global_position + Vector3(0, 1.5, 0)
	var target_chest := bot_target.global_position + Vector3(0, 1.22, 0)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(eye, target_chest)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)

	if not hit.is_empty() and hit["collider"] == bot_target:
		bot_fire_delay -= delta
		if bot_fire_delay <= 0.0 and fire_cooldown <= 0.0:
			var rpm := float(weapon_def["rpm"])
			var min_cd := 0.45 - float(bot_difficulty) * 0.12
			fire_cooldown = maxf(60.0 / rpm, min_cd)
			bot_fire_delay = randf_range(0.08, 0.25) if bot_difficulty == 2 else randf_range(0.22, 0.48)
			_bot_fire_at(eye, target_chest)
	else:
		bot_fire_delay = 0.22

func _bot_fire_at(eye: Vector3, target_pos: Vector3) -> void:
	# Play distance-attenuated bot gunshot SFX
	var dist_to_player := eye.distance_to(target_pos)
	var vol_db := clampf(-5.0 - dist_to_player * 0.45, -24.0, -5.0)
	SfxManager.play("shoot_" + weapon_id, vol_db, randf_range(0.92, 1.04))

	var spread_mag := 0.65 - float(bot_difficulty) * 0.22 # 0.65 Easy, 0.43 Med, 0.21 Sweaty
	var spread := Vector3(randf_range(-spread_mag, spread_mag), randf_range(-spread_mag * 0.7, spread_mag * 0.7), randf_range(-spread_mag, spread_mag))
	var aim_point := target_pos + spread
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(eye, eye + (aim_point - eye).normalized() * 90.0)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	var end_pos := aim_point
	if not hit.is_empty():
		end_pos = hit["position"]
		if hit["collider"] == bot_target:
			var is_hs := (end_pos.y - bot_target.global_position.y) >= 1.36
			var dmg_scale := 0.55 + float(bot_difficulty) * 0.20
			var dmg := float(weapon_def["head_damage"] if is_hs else weapon_def["body_damage"]) * dmg_scale
			bot_target.apply_damage(dmg, slot, is_hs)
	_spawn_tracer(eye, end_pos)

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
	stats_changed.emit(shield, health, ammo, max_mag, is_reloading, w_name, scoped_ads, total_spread)
